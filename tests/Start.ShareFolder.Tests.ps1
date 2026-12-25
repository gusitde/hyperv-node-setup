# A folder of the wizard that is not on the server's own disk. On a file share (\\server\share,
# or a drive that leads to one) the permissions are those of the file server, whose administrators and system count as this
# server's by their numbers. Such a folder counts as open for step 1, step 2, step 5 and "Prepare the test VM for a move": exit code 1,
# a FAIL line that says why, no change. A drive whose type cannot be read counts as not fixed. The entries that only read go
# on with a WARN. The type of the drive comes from the world (key DriveType); a share whose permissions look trusted comes from stand-in lists. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Share = '\\fs01\tools\HyperV-Node-Setup'
    $script:Copy = 'Copy the folder from the zip again to C:\Program Files\HyperV-Node-Setup and start the wizard there'
    # The FAIL line of an entry that changes something, for a folder that is not on the server's own disk.
    function script:Get-PlaceFail {
        param([string]$What, [string]$Folder, [string]$Place)
        return ("FAIL $What is not started: the folder of the wizard ($Folder) $Place, and the wizard changes a server only when it " +
            "is started from a folder on the server's own disk. $script:Copy; take a saved file along only after you have read it. " +
            'Nothing was changed.')
    }
    # The WARN line at the start, for the same folder.
    function script:Get-PlaceWarn {
        param([string]$Folder, [string]$Place)
        return ("WARN The folder of the wizard ($Folder) $Place. The wizard changes a server only when it is started from a folder on " +
            "the server's own disk, so step 1, step 2, step 5, the RAID page, `"Prepare the test VM for a move`" and the steps of " +
            "chapter 2 that change something (7, 8, 11, 13 to 16, 18) do not start from it. $script:Copy. " +
            'Take a saved file along only after you have read it.')
    }
    function script:Get-ExactLines { param([string]$Line) return @($global:HVLines | Where-Object { $_ -ceq $Line }) }
    # The host for one run, as in Start.OpenFolderRuns: every question is answered yes. Returns the settings of the run.
    function script:Initialize-PlaceRun {
        param([string]$Run)
        $kind = 'ended'
        if ($Run -eq 'setup') { $kind = 'running' }
        Reset-HV -Kind $kind
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        if ($Run -eq 'link') { Add-HVCluster -W $global:HVWorld }
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\WS2022.iso'; ControllerNumber = 0; ControllerLocation = 1 })
        $iso = New-HVIso -Dir (Get-HVFolder)
        return (New-HVCfg -Extra @{ IsoPath = $iso; ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24' })
    }
    function script:Invoke-PlaceRun {
        param([string]$Run, $Cfg)
        if ($Run -eq 'setup') { return (Get-HVExit (Invoke-PhaseSetup -Cfg $Cfg)) }
        if ($Run -eq 'link') { return (Get-HVExit (Invoke-PhaseLink -Cfg $Cfg)) }
        return (Get-HVExit (Invoke-PrepareMove -Cfg $Cfg))
    }
}
AfterAll {
    foreach ($n in 'Get-PathDriveTypeReal', 'Get-OpenFolderWritersReal', 'Get-ItemTrustFindingsReal') {
        Remove-Item "function:global:$n" -ErrorAction SilentlyContinue
    }
    Restore-HVEnvironment
}

Describe 'Get-FolderPlaceProblem: where the folder of the wizard lies' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It '<Path> (drive type "<Type>"): "<Says>"' -ForEach @(
        @{ Path = '\\fs01\tools\HyperV-Node-Setup'; Type = 'Fixed'; Says = 'is on a file share' }
        @{ Path = '//fs01/tools/HyperV-Node-Setup'; Type = 'Fixed'; Says = 'is on a file share' }
        @{ Path = '\\?\C:\HyperV-Node-Setup'; Type = 'Fixed'; Says = 'is on a file share' }
        @{ Path = 'Z:\HyperV-Node-Setup'; Type = 'Network'; Says = 'is on a drive of the type Network, not on a fixed drive of this server' }
        @{ Path = 'E:\HyperV-Node-Setup'; Type = 'Removable'; Says = 'is on a drive of the type Removable, not on a fixed drive of this server' }
        @{ Path = 'D:\HyperV-Node-Setup'; Type = 'CDRom'; Says = 'is on a drive of the type CDRom, not on a fixed drive of this server' }
        @{ Path = 'Q:\HyperV-Node-Setup'; Type = 'NoRootDirectory'; Says = 'is on a drive of the type NoRootDirectory, not on a fixed drive of this server' }
        @{ Path = 'C:\HyperV-Node-Setup'; Type = ''; Says = 'is on a drive whose type could not be read' }
        @{ Path = 'C:\Program Files\HyperV-Node-Setup'; Type = 'Fixed'; Says = '' }
    ) {
        $global:HVWorld.DriveType = $Type
        Get-FolderPlaceProblem -Path $Path | Should -BeExactly $Says
    }
    It 'a path that starts with two backslashes is not asked for the type of its drive' {
        $null = Get-FolderPlaceProblem -Path $script:Share
        Should -Invoke Get-PathDriveType -Times 0 -Exactly
    }
}

Describe 'Get-PathDriveType: the real one' {
    BeforeEach { Import-HVRealFunction -Name 'Get-PathDriveType' }

    It 'a path without a root: nothing, and no error' {
        { Get-PathDriveTypeReal -Path '' } | Should -Not -Throw
        Get-PathDriveTypeReal -Path '' | Should -BeExactly ''
        Get-PathDriveTypeReal -Path 'HyperV-Node-Setup' | Should -BeExactly ''
    }
}

Describe 'Stop-AtOpenFolder: the folder of the wizard on a file share whose permissions look trusted' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-OpenFolderWriters'
        Import-HVRealFunction -Name 'Get-ItemTrustFindings'
        Mock Get-OpenFolderWriters { Get-OpenFolderWritersReal -Path $Path }
        Mock Get-ItemTrustFindings { Get-ItemTrustFindingsReal -Path $Path -Self $Self }
        Mock Get-ScriptFolder { $script:Share }
        Mock Get-SelfSid { 'S-1-5-21-1-2-3-1106' }
        Mock Get-ChildItem { [pscustomobject]@{ FullName = "$script:Share\Setup-HyperVNode.ps1"; Attributes = 32; PSIsContainer = $false } } `
            -ParameterFilter { "$LiteralPath" -eq $script:Share }
        Mock Get-ChildItem { }
        # What the file server holds: owner its Administrators, its Administrators, its SYSTEM and its Administrator (-500) full
        # control, Users read. By their numbers alone all of them pass as trusted.
        Mock Get-Acl {
            $rules = @((New-SecAce -Sid 'S-1-5-32-544' -Rights 0x1F01FF), (New-SecAce -Sid 'S-1-5-18' -Rights 0x1F01FF),
                (New-SecAce -Sid 'S-1-5-21-77-88-99-500' -Rights 0x1F01FF), (New-SecAce -Sid 'S-1-5-32-545' -Rights 0x1200A9))
            return (New-SecAcl -Owner 'S-1-5-32-544' -Rules $rules)
        }
    }

    It 'the permissions find nothing, and still step 2 is not started: the FAIL line says the folder is on a file share' {
        @(Get-OpenFolderWritersReal -Path $script:Share).Count | Should -Be 0 -Because 'the numbers of the file server look trusted'
        Stop-AtOpenFolder -What 'Step 2' | Should -BeTrue
        @(Get-ExactLines (Get-PlaceFail -What 'Step 2' -Folder $script:Share -Place 'is on a file share')).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
    }
    It 'the same permissions in a folder on a fixed drive of this server: step 2 starts' {
        Mock Get-ScriptFolder { 'C:\Program Files\HyperV-Node-Setup' }
        Stop-AtOpenFolder -What 'Step 2' | Should -BeFalse
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 0
    }
    It 'a drive letter that leads to the share (type Network): not started, the FAIL line names the type' {
        Mock Get-ScriptFolder { 'Z:\HyperV-Node-Setup' }
        $global:HVWorld.DriveType = 'Network'
        Stop-AtOpenFolder -What 'Step 2' | Should -BeTrue
        $place = 'is on a drive of the type Network, not on a fixed drive of this server'
        @(Get-ExactLines (Get-PlaceFail -What 'Step 2' -Folder 'Z:\HyperV-Node-Setup' -Place $place)).Count | Should -Be 1
    }
    It 'a drive whose type cannot be read: not started, the FAIL line says that it could not be read' {
        Mock Get-ScriptFolder { 'C:\HyperV-Node-Setup' }
        $global:HVWorld.DriveType = ''
        Stop-AtOpenFolder -What 'Step 1' | Should -BeTrue
        $place = 'is on a drive whose type could not be read'
        @(Get-ExactLines (Get-PlaceFail -What 'Step 1' -Folder 'C:\HyperV-Node-Setup' -Place $place)).Count | Should -Be 1
    }
}

Describe 'A folder that is not on the server''s own disk: what changes something does not start' {
    It '<What>, drive type "<Type>": exit code 1, the FAIL line, no change, no question' -ForEach @(
        @{ What = 'Step 1'; Run = 'setup'; Type = 'Network'; Place = 'is on a drive of the type Network, not on a fixed drive of this server' }
        @{ What = 'Step 2'; Run = 'link'; Type = 'Removable'; Place = 'is on a drive of the type Removable, not on a fixed drive of this server' }
        @{ What = 'The preparation of the test VM'; Run = 'prepare'; Type = ''; Place = 'is on a drive whose type could not be read' }
    ) {
        $cfg = Initialize-PlaceRun -Run $Run
        $global:HVWorld.DriveType = $Type
        Invoke-PlaceRun -Run $Run -Cfg $cfg | Should -Be 1
        @(Get-ExactLines (Get-PlaceFail -What $What -Folder (Get-ScriptFolder) -Place $Place)).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'step 2 started from \\fs01\tools\HyperV-Node-Setup: exit code 1, nothing written to Active Directory, no commands file' {
        $cfg = Initialize-PlaceRun -Run 'link'
        Mock Get-ScriptFolder { $script:Share }
        Invoke-PlaceRun -Run 'link' -Cfg $cfg | Should -Be 1
        @(Get-ExactLines (Get-PlaceFail -What 'Step 2' -Folder $script:Share -Place 'is on a file share')).Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
        Get-HVCallCount 'Find-Cluster' | Should -Be 0 -Because 'the cluster is not even looked up'
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
    }
    It 'the same run with the drive of type Fixed goes on and changes something (the refusal is the place''s)' {
        $cfg = Initialize-PlaceRun -Run 'setup'
        $global:HVWorld.DriveType = 'Fixed'
        Invoke-PlaceRun -Run 'setup' -Cfg $cfg | Should -Be 0
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -BeGreaterThan 0
    }
}

Describe 'A folder that is not on the server''s own disk: what only reads goes on with the WARN' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $global:HVWorld.DriveType = 'Network'
        $script:Place = 'is on a drive of the type Network, not on a fixed drive of this server'
        $script:Bound = @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V'; SwitchName = 'ExtSwitch'
            NetAdapterName = @('Port1') }
    }

    It 'step 3: complete, with the WARN once and without a refusal' {
        Get-HVExit (Invoke-HyperVNode -Bound (@{ Phase = 3 } + $script:Bound)) | Should -Be 0
        (Get-HVLineMatch '^OK Step 3 is complete').Count | Should -Be 1
        @(Get-ExactLines (Get-PlaceWarn -Folder (Get-ScriptFolder) -Place $script:Place)).Count | Should -Be 1
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
    }
    It '-CheckReady: the readiness list, exit code 0, with the WARN and without a refusal' {
        Get-HVExit @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true; SwitchName = 'ExtSwitch'; MigrationNetwork = '10.10.50.0/24' }) |
            Should -Be 0
        @(Get-ExactLines (Get-PlaceWarn -Folder (Get-ScriptFolder) -Place $script:Place)).Count | Should -Be 1
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Write-OpenFolderWarning: the place and the permissions, each in its own WARN' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'a share with an entry that lets users write: the place first, then who may write' {
        Mock Get-ScriptFolder { $script:Share }
        $global:HVWorld.OpenWriters = @('BUILTIN\Users may write to the folder itself')
        Write-OpenFolderWarning
        $warn = @(Get-HVLineMatch '^WARN ')
        $warn.Count | Should -Be 2
        $warn[0] | Should -BeExactly (Get-PlaceWarn -Folder $script:Share -Place 'is on a file share')
        $warn[1] | Should -Match '^WARN Accounts other than the administrators group, the system and the account that runs the wizard can change '
    }
    It 'a fixed drive and nothing found: no WARN' {
        Write-OpenFolderWarning
        (Get-HVLineMatch '^WARN ').Count | Should -Be 0
    }
}
