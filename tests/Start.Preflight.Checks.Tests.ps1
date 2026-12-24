# The start checks of version 2.0.1: PowerShell 7 is refused, an old Windows Server gets a WARN, an open folder gets a WARN that
# names the findings and says what to do (no command is printed). Test-TrustedWriter and Test-WriteRule are tried directly with
# real values. The findings themselves and the refusals of an open folder: Start.OpenFolder*.Tests.ps1.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Preflight: PowerShell 7 is refused' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'in PowerShell 7: exit code 1, the FAIL line, nothing else read, nothing asked, nothing changed' {
        $global:HVWorld.Edition = 'Core'
        Get-HVExit (Invoke-HyperVNode -Bound @{}) | Should -Be 1
        $fail = '^FAIL This is PowerShell \S+ \(pwsh\)\. The wizard is made for Windows PowerShell 5\.1: start "Windows PowerShell" ' +
            'as administrator \(powershell\.exe\) and run it there\. Nothing was changed\.$'
        (Get-HVLineMatch $fail).Count | Should -Be 1
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0 -Because 'nothing else is read'
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^INFO Settings from').Count | Should -Be 0
    }
    It 'in Windows PowerShell (Desktop) there is no such line and the check goes on' {
        Get-Preflight | Should -BeFalse
        (Get-HVLineMatch 'pwsh').Count | Should -Be 0
        (Get-HVLineMatch '^OK PowerShell modules present').Count | Should -Be 1
    }
    It 'Test-PreflightWrongEdition: Core is refused, Desktop and anything else is not' -ForEach @(
        @{ Edition = 'Core'; Refused = $true }, @{ Edition = 'Desktop'; Refused = $false }, @{ Edition = ''; Refused = $false }
    ) {
        $global:HVWorld.Edition = $Edition
        Test-PreflightWrongEdition | Should -Be $Refused
    }
    It 'a run that is not an administrator is told so first: the edition is not looked at' {
        Mock Test-IsAdmin { $false }
        $global:HVWorld.Edition = 'Core'
        Get-Preflight | Should -BeTrue
        (Get-HVLineMatch '^FAIL Run PowerShell as Administrator\.$').Count | Should -Be 1
        (Get-HVLineMatch 'pwsh').Count | Should -Be 0
    }
    It 'Get-PowerShellEdition says what this PowerShell is' {
        $real = (Get-Command -Name Get-PowerShellEdition -CommandType Function).ScriptBlock
        (& $real) | Should -Be "$($PSVersionTable.PSEdition)"
    }
}

Describe 'Preflight: a Windows Server older than Windows Server 2022' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'build <Build>: <Says>' -ForEach @(
        @{ Build = '17763'; Says = 'a WARN with the build'; Warn = 1 }, @{ Build = '20347'; Says = 'a WARN, the last build before 2022'; Warn = 1 }
        @{ Build = '20348'; Says = 'no WARN (Windows Server 2022)'; Warn = 0 }, @{ Build = '26100'; Says = 'no WARN (2025)'; Warn = 0 }
        @{ Build = 'unknown'; Says = 'no WARN, a build that is no number is not compared'; Warn = 0 }
    ) {
        $global:HVWorld.Build = $Build
        Get-Preflight | Should -BeFalse -Because 'a WARN does not stop the run'
        $says = "^WARN This Windows Server \(build $Build\) is older than Windows Server 2022\. The wizard is made for 2022 and 2025, " +
            'not for an older one: read every task with care\.$'
        (Get-HVLineMatch $says).Count | Should -Be $Warn
        (Get-HVLineMatch '^WARN This Windows Server').Count | Should -Be $Warn
    }
    It 'a client Windows is a FAIL and gets no WARN about its age' {
        $global:HVWorld.Build = '17763'
        $global:HVWorld.ProductType = 1
        Get-Preflight | Should -BeTrue
        (Get-HVLineMatch '^FAIL This is not Windows Server').Count | Should -Be 1
        (Get-HVLineMatch '^WARN This Windows Server').Count | Should -Be 0
    }
}

Describe 'Preflight: the folder of the wizard is open for others' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Folder = Get-ScriptFolder
    }

    It 'findings: one WARN names the folder and the findings, says what it means and what to do, and gives no command; the run goes on' {
        $global:HVWorld.OpenWriters = @('BUILTIN\Users may write to the folder itself', 'CORP\bob owns HyperV-Node.answers.json')
        Get-Preflight | Should -BeFalse
        $warn = '^WARN Accounts other than the administrators group, the system and the account that runs the wizard can change ' +
            'the folder of the wizard \(' + [regex]::Escape($script:Folder) + '\): ' +
            'BUILTIN\\Users may write to the folder itself; CORP\\bob owns HyperV-Node\.answers\.json\. ' +
            'What is saved in this folder steers the next run, so step 1, step 2, step 5, the RAID page, "Prepare the test VM for a move" ' +
            'and the steps of chapter 2 that change something \(7, 8, 11, 13 to 16, 18\) do not start from it\. ' +
            'Copy the folder from the zip again to C:\\Program Files\\HyperV-Node-Setup and start the wizard there\. ' +
            'Take a saved file along only after you have read it\.$'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        (Get-HVLineMatch 'Accounts other than the administrators group').Count | Should -Be 1 -Because 'one WARN, no second line'
        (Get-HVLineMatch 'icacls').Count | Should -Be 0 -Because 'the command did not work in PowerShell, and closing comes too late'
        (Get-HVConsoleMatch 'icacls|inheritance').Count | Should -Be 0
    }
    It 'no account besides the trusted ones: no WARN and no icacls line' {
        Get-Preflight | Should -BeFalse
        (Get-HVLineMatch 'Accounts other than the administrators group').Count | Should -Be 0
        (Get-HVLineMatch 'icacls').Count | Should -Be 0
    }
    It 'the open folder is said after the module check and before the server facts, and never stops a run that goes on to a step' {
        $global:HVWorld.OpenWriters = @('CORP\bob may write to the folder itself')
        Set-HVCanAsk $false
        $null = Invoke-HyperVNode -Bound @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1') }
        $text = @($global:HVLines)
        $modules = [array]::FindIndex($text, [Predicate[string]] { param($l) $l -match '^OK PowerShell modules present' })
        $open = [array]::FindIndex($text, [Predicate[string]] { param($l) $l -match '^WARN Accounts other than the administrators group' })
        $facts = [array]::FindIndex($text, [Predicate[string]] { param($l) $l -match '^INFO Dell Inc\.' })
        $modules | Should -BeGreaterOrEqual 0
        $open | Should -BeGreaterThan $modules
        $facts | Should -BeGreaterThan $open
    }
    It 'Write-OpenFolderWarning says nothing when the folder of the script is not known' {
        Mock Get-ScriptFolder { '' }
        $global:HVWorld.OpenWriters = @('CORP\bob may write to the folder itself')
        Write-OpenFolderWarning
        (Get-HVLineMatch 'Accounts other than the administrators group').Count | Should -Be 0
    }
}

Describe 'Test-TrustedWriter: who may write in the folder without a word' {
    It '<Sid> (self "<Self>") is <Says>' -ForEach @(
        @{ Sid = 'S-1-5-18'; Self = ''; Trusted = $true; Says = 'trusted (the system)' }
        @{ Sid = 'S-1-5-32-544'; Self = ''; Trusted = $true; Says = 'trusted (administrators)' }
        @{ Sid = 'S-1-3-0'; Self = ''; Trusted = $true; Says = 'trusted (the owner entry of Windows)' }
        @{ Sid = 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'; Self = ''; Trusted = $true; Says = 'trusted (the installer)' }
        @{ Sid = 'S-1-5-21-1-2-3-512'; Self = ''; Trusted = $true; Says = 'trusted (domain admins)' }
        @{ Sid = 'S-1-5-21-1111-2222-3333-519'; Self = ''; Trusted = $true; Says = 'trusted (enterprise admins)' }
        @{ Sid = 'S-1-5-21-1-2-3-1001'; Self = 'S-1-5-21-1-2-3-1001'; Trusted = $true; Says = 'trusted (the account that runs the wizard)' }
        @{ Sid = 'S-1-5-21-1-2-3-1001'; Self = 'S-1-5-21-1-2-3-1002'; Trusted = $false; Says = 'not trusted (another account)' }
        @{ Sid = 'S-1-5-21-1-2-3-513'; Self = ''; Trusted = $false; Says = 'not trusted (domain users)' }
        @{ Sid = 'S-1-5-21-1-2-3-500'; Self = ''; Trusted = $true; Says = 'trusted (the built-in Administrator)' }
        @{ Sid = 'S-1-5-21-1-2-3-5000'; Self = ''; Trusted = $false; Says = 'not trusted (a number that only starts with 500)' }
        @{ Sid = 'S-1-5-21-1-2-3-1500'; Self = ''; Trusted = $false; Says = 'not trusted (a number that only ends with 500)' }
        @{ Sid = 'S-1-5-32-500'; Self = ''; Trusted = $false; Says = 'not trusted (500 outside a domain or server number)' }
        @{ Sid = 'S-1-5-21-1-2-3-5120'; Self = ''; Trusted = $false; Says = 'not trusted (a number that only starts with 512)' }
        @{ Sid = 'S-1-5-21-1-2-3-512x'; Self = ''; Trusted = $false; Says = 'not trusted (text after the number)' }
        @{ Sid = 'S-1-1-0'; Self = ''; Trusted = $false; Says = 'not trusted (everyone)' }
        @{ Sid = 'S-1-5-32-545'; Self = ''; Trusted = $false; Says = 'not trusted (users)' }
        @{ Sid = 'S-1-5-11'; Self = ''; Trusted = $false; Says = 'not trusted (authenticated users)' }
        @{ Sid = 'S-1-5-18-1'; Self = ''; Trusted = $false; Says = 'not trusted (a longer number)' }
        @{ Sid = ''; Self = ''; Trusted = $false; Says = 'not trusted (nothing given, an empty self does not match it)' }
    ) {
        Test-TrustedWriter -Sid $Sid -Self $Self | Should -Be $Trusted
    }
    It 'a line break after a domain admin number does not pass' {
        Test-TrustedWriter -Sid "S-1-5-21-1-2-3-512`n" -Self '' | Should -BeFalse
    }
}

Describe 'Test-WriteRule: an entry that lets its account add or change files' {
    It '<Type> <Name> (<Rights>): writes is <Writes>' -ForEach @(
        @{ Type = 'Allow'; Rights = 0x1F01FF; Name = 'FullControl'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x301BF; Name = 'Modify'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x116; Name = 'Write'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x2; Name = 'CreateFiles'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x4; Name = 'CreateDirectories'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x40; Name = 'DeleteSubdirectoriesAndFiles'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x10000; Name = 'Delete'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x40000; Name = 'ChangePermissions'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x80000; Name = 'TakeOwnership'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x10000000; Name = 'GenericAll'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x40000000; Name = 'GenericWrite'; Writes = $true }
        @{ Type = 'Allow'; Rights = 0x1200A9; Name = 'ReadAndExecute'; Writes = $false }
        @{ Type = 'Allow'; Rights = 0x20089; Name = 'Read'; Writes = $false }
        @{ Type = 'Allow'; Rights = 0x1; Name = 'ListDirectory'; Writes = $false }
        @{ Type = 'Allow'; Rights = 0x100000; Name = 'Synchronize'; Writes = $false }
        @{ Type = 'Allow'; Rights = 0; Name = 'nothing'; Writes = $false }
        @{ Type = 'Deny'; Rights = 0x1F01FF; Name = 'FullControl'; Writes = $false }
        @{ Type = 'Deny'; Rights = 0x2; Name = 'CreateFiles'; Writes = $false }
    ) {
        $rule = [pscustomobject]@{ AccessControlType = $Type; FileSystemRights = $Rights }
        Test-WriteRule -Rule $rule | Should -Be $Writes
    }
    It 'the real enum of .NET is read the same way as the number' {
        $enum = [System.Security.AccessControl.FileSystemRights]
        Test-WriteRule -Rule ([pscustomobject]@{ AccessControlType = 'Allow'; FileSystemRights = $enum::Modify }) | Should -BeTrue
        Test-WriteRule -Rule ([pscustomobject]@{ AccessControlType = 'Allow'; FileSystemRights = $enum::ReadAndExecute }) | Should -BeFalse
        Test-WriteRule -Rule ([pscustomobject]@{ AccessControlType = 'Deny'; FileSystemRights = $enum::FullControl }) | Should -BeFalse
    }
}
