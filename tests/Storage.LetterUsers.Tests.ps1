# Who uses a drive letter (Get-LetterUsers): shares, services, VMs, DFS Replication. A volume that something uses
# by its letter never gets a new letter, so this must find every user. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-LetterUsers: the sources besides the registry' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $W = $global:HVWorld
        Add-HVReadyVM -W $W
        $W.VM | Add-Member -NotePropertyName HardDrives -NotePropertyValue @() -Force
        $W.VM.ConfigurationLocation = 'V:\x'; $W.VM.SnapshotFileLocation = 'V:\x'; $W.VM.Name = 'VMX'
    }

    It 'nothing uses E: -> empty' {
        @(Get-LetterUsers -Letter 'E').Count | Should -Be 0
    }
    It 'a share (Type 0) on E: is a user, an admin share (Type 2147483648) is not' {
        $data = [pscustomobject]@{ Name = 'Data'; Type = 0; Path = 'E:\Data' }
        $admin = [pscustomobject]@{ Name = 'E$'; Type = 2147483648; Path = 'E:\' }
        $global:HVWorld.Shares = @($data, $admin)
        @(Get-LetterUsers -Letter 'E') | Should -Be @('share Data')
    }
    It 'a service with PathName on E:, quoted or not' {
        $one = [pscustomobject]@{ Name = 'Svc1'; PathName = '"E:\app\a.exe" -k x' }
        $two = [pscustomobject]@{ Name = 'Svc2'; PathName = 'E:\app\b.exe' }
        $other = [pscustomobject]@{ Name = 'Other'; PathName = 'C:\x.exe' }
        $global:HVWorld.Services = @($one, $two, $other)
        @(Get-LetterUsers -Letter 'E') | Should -Be @('service Svc1', 'service Svc2')
    }
    It 'a VM: <Prop> on E: makes it a user' -ForEach @(
        @{ Prop = 'Path' }, @{ Prop = 'ConfigurationLocation' }, @{ Prop = 'SnapshotFileLocation' }, @{ Prop = 'Drive' }
    ) {
        $vm = $global:HVWorld.VM
        $vm | Add-Member -NotePropertyName Path -NotePropertyValue 'V:\x' -Force
        if ($Prop -eq 'Drive') { $vm.HardDrives = @([pscustomobject]@{ Path = 'E:\disks\a.vhdx' }) } else { $vm.$Prop = 'E:\vm' }
        @(Get-LetterUsers -Letter 'E') | Should -Be @('the VM VMX')
    }
    It 'a VM that keeps everything on V: is no user of E:' {
        @(Get-LetterUsers -Letter 'V') | Should -Be @('the VM VMX')
        @(Get-LetterUsers -Letter 'E').Count | Should -Be 0
    }
    It 'the same user twice is listed once' {
        $a = [pscustomobject]@{ Name = 'A'; Type = 0; Path = 'E:\A' }
        $b = [pscustomobject]@{ Name = 'A'; Type = 0; Path = 'E:\A2' }
        $global:HVWorld.Shares = @($a, $b)
        @(Get-LetterUsers -Letter 'E').Count | Should -Be 1
    }
    It 'DFS Replication: a replicated folder root on E:' {
        $global:HVWorld.Dfsr = @([pscustomobject]@{ RootPath = 'E:\Rep' }, [pscustomobject]@{ RootPath = 'F:\Rep2' })
        @(Get-LetterUsers -Letter 'E') | Should -Be @('DFS Replication')
        @(Get-LetterUsers -Letter 'G').Count | Should -Be 0
    }
    It 'a failing DFS-R query (no such namespace) is ignored' {
        Mock Get-CimInstance { if ($Namespace) { throw 'Invalid namespace' } }
        { Get-LetterUsers -Letter 'E' } | Should -Not -Throw
    }
}

Describe 'Get-LetterUsers: a user keeps the volume under its letter' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'a source user turns the volume into an asis row (here the WSUS content)' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        $wsus = [pscustomobject]@{ ContentDir = 'E:\WSUS' }
        $global:HVWorld.Reg = @{ 'HKLM:\SOFTWARE\Microsoft\Update Services\Server\Setup' = $wsus }
        $r = @(Get-HVCands | Where-Object Key -eq 'keep E:')[0]
        $r.Kind | Should -Be 'asis'
        $r.Users | Should -Be 'the WSUS content'
    }
    It 'a volume whose letter a share uses is not offered a new letter: only its keep row is listed' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        $global:HVWorld.Shares = @([pscustomobject]@{ Name = 'Data'; Type = 0; Path = 'E:\\Data' })
        @(Get-HVCands | ForEach-Object Key) | Should -Not -Contain 'E:' -Because 'a letter in use cannot move'
        @(Get-HVCands | ForEach-Object Key) | Should -Contain 'keep E:'
    }
    It 'the same volume without a user is offered both rows' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        @(Get-HVCands | ForEach-Object Key) | Should -Contain 'E:'
        @(Get-HVCands | ForEach-Object Key) | Should -Contain 'keep E:'
    }
}
