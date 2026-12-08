# Who uses a drive letter, by what the registry and the IIS file say: AD DS, SYSVOL, crash dump, page file, DHCP,
# WSUS, the search index, every SQL Server instance, IIS. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-LetterUsers: the registry' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Services = 'HKLM:\SYSTEM\CurrentControlSet\Services'
        $script:Sql = 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server'
    }

    It 'registry: <What> via <Name> (<Path>)' -ForEach @(
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Parameters'; Name = 'DSA Database file'; What = 'the AD DS database' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Parameters'; Name = 'Database log files path'; What = 'the AD DS database' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters'; Name = 'SysVol'; What = 'SYSVOL' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'; Name = 'DumpFile'; What = 'the crash dump' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'; Name = 'DedicatedDumpFile'; What = 'the crash dump' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'; Name = 'MinidumpDir'; What = 'the crash dump' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; Name = 'PagingFiles'; What = 'a page file setting' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\DHCPServer\Parameters'; Name = 'DatabasePath'; What = 'the DHCP database' }
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\DHCPServer\Parameters'; Name = 'BackupDatabasePath'; What = 'the DHCP database' }
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Update Services\Server\Setup'; Name = 'ContentDir'; What = 'the WSUS content' }
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows Search'; Name = 'DataDirectory'; What = 'the search index' }
    ) {
        $o = [pscustomobject]@{}
        $o | Add-Member -NotePropertyName $Name -NotePropertyValue 'E:\some\path'
        $global:HVWorld.Reg = @{ $Path = $o }
        @(Get-LetterUsers -Letter 'E') | Should -Be @($What)
        $o.$Name = 'F:\elsewhere'
        @(Get-LetterUsers -Letter 'E').Count | Should -Be 0
    }
    It 'PagingFiles is REG_MULTI_SZ: every value is checked' {
        $o = [pscustomobject]@{ PagingFiles = @('C:\pagefile.sys 0 0', 'E:\pagefile.sys 1024 2048') }
        $global:HVWorld.Reg = @{ 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' = $o }
        @(Get-LetterUsers -Letter 'E') | Should -Be @('a page file setting')
        @(Get-LetterUsers -Letter 'C') | Should -Be @('a page file setting')
        @(Get-LetterUsers -Letter 'F').Count | Should -Be 0
    }
    It 'every SQL Server instance (child keys MSSQLn.name): <Name> -> SQL Server MSSQL16.DEV' -ForEach @(
        @{ Sub = 'MSSQLServer'; Name = 'DefaultData' }, @{ Sub = 'MSSQLServer'; Name = 'DefaultLog' }
        @{ Sub = 'MSSQLServer'; Name = 'BackupDirectory' }, @{ Sub = 'Setup'; Name = 'SQLDataRoot' }
    ) {
        $base = $script:Sql
        $kids = @(
            [pscustomobject]@{ PSChildName = 'MSSQL15.PROD'; PSPath = "$base\MSSQL15.PROD" },
            [pscustomobject]@{ PSChildName = 'MSSQL16.DEV'; PSPath = "$base\MSSQL16.DEV" },
            [pscustomobject]@{ PSChildName = 'Client SDK'; PSPath = "$base\Client SDK" })
        $global:HVWorld.RegChildren = @{ $base = $kids }
        $o = [pscustomobject]@{}
        $o | Add-Member -NotePropertyName $Name -NotePropertyValue 'E:\sql'
        $global:HVWorld.Reg = @{ "$base\MSSQL16.DEV\$($Sub)" = $o }
        @(Get-LetterUsers -Letter 'E') | Should -Be @('SQL Server MSSQL16.DEV')
        @(Get-LetterUsers -Letter 'F').Count | Should -Be 0
    }
    It 'a SQL key that is not an instance (Client SDK) is not read' {
        $base = $script:Sql
        $global:HVWorld.RegChildren = @{ $base = @([pscustomobject]@{ PSChildName = 'Client SDK'; PSPath = "$base\Client SDK" }) }
        $global:HVWorld.Reg = @{ "$base\Client SDK\MSSQLServer" = [pscustomobject]@{ DefaultData = 'E:\x' } }
        @(Get-LetterUsers -Letter 'E').Count | Should -Be 0
    }
}

Describe 'Get-LetterUsers: IIS' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:WindirBefore = $env:windir
    }
    AfterEach { $env:windir = $script:WindirBefore }

    It 'physicalPath="E:\ in applicationHost.config makes an IIS site a user' {
        $env:windir = Join-Path (Get-HVFolder) 'win'
        $null = [System.IO.Directory]::CreateDirectory($env:windir)
        $cfgPath = Join-Path $env:windir 'System32\inetsrv\config\applicationHost.config'
        $null = [System.IO.Directory]::CreateDirectory((Split-Path $cfgPath -Parent))
        [System.IO.File]::WriteAllText($cfgPath, '<site><virtualDirectory path="/" physicalPath="E:\inetpub\wwwroot" /></site>')
        @(Get-LetterUsers -Letter 'E') | Should -Be @('an IIS site')
        @(Get-LetterUsers -Letter 'F').Count | Should -Be 0
        [System.IO.File]::WriteAllText($cfgPath, '<site><virtualDirectory physicalPath="C:\inetpub" /></site>')
        @(Get-LetterUsers -Letter 'E').Count | Should -Be 0
    }
    It 'no applicationHost.config: no IIS user' {
        $env:windir = Join-Path (Get-HVFolder) 'nowin'
        @(Get-LetterUsers -Letter 'E').Count | Should -Be 0
    }
}
