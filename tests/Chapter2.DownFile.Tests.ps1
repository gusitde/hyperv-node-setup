# What the tasks of step 17 share (AzureLocalCluster/Down/File.ps1): the list of step 17, what was released, and which old servers are
# proven to be gone (S-DOWN-20 to S-DOWN-22). The world: Helpers/Extra.Guard.ps1. No test reaches a real server or a real directory.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What Get-DownServers says, one text for each server.
    function script:Get-ServersSaid { return @(Get-DownServers | ForEach-Object { "$($_.Name) $($_.Gone) $($_.Why)".Trim() }) }
}
AfterAll {
    Remove-Variable -Name 'HVServers', 'HVServerReads', 'HVGuard' -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 17: what its tasks share' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVGuard
        Install-HVServerMocks
        Install-HVGuardWorld
    }

    # Given a list of step 17 with a release; When a task writes another section; Then that section is there and the release is as it was,
    # and a list that another server wrote is not written over; So that no task loses what another one noted; As measured by the
    # sections of the file, and by the throw.
    It 'S-DOWN-20: a task writes its own section, and leaves every other one as it is' {
        Set-HVRelease @{ 'ABC1232' = 'released' }
        Save-DownSections -Sections ([ordered]@{ backup = [ordered]@{ name = 'Friday' } })
        $file = Read-GuardFile -Kind 'takedown'
        "$($file['backup'].name)" | Should -Be 'Friday'
        "$($file['cluster'].name)" | Should -Be 'AZL-OLD'
        @(Get-DownReleases | ForEach-Object { "$($_.Tag) $($_.Name) $($_.State)" }) | Should -Be @('ABC1232 OLD-N2 released')
        $path = Get-GuardFilePath -Kind 'takedown'
        $other = [System.IO.File]::ReadAllText($path) -replace '"_computer":\s*"[^"]*"', '"_computer": "ANOTHER-01"'
        [System.IO.File]::WriteAllText($path, $other)
        { Save-DownSections -Sections ([ordered]@{ backup = [ordered]@{ name = 'Monday' } }) } | Should -Throw
        [System.IO.File]::ReadAllText($path) | Should -Be $other
    }

    # Given no release, and then one that is written; When step 17 is chosen; Then its first six tasks are left out only after the release, with
    # each server and its state; So that what was proven once is not asked again; As measured by the reason.
    It 'S-DOWN-21: once the servers are released the first six tasks are left out, and name each server' {
        Get-DownReleasedWhy | Should -Be ''
        Set-HVRelease @{}
        Get-DownReleasedWhy | Should -Be ''
        Set-HVRelease @{ 'ABC1232' = 'cleared'; 'ABC1233' = 'released' }
        Get-DownReleasedWhy | Should -Be 'the servers are released already: OLD-N2 (cleared), OLD-N3 (released). The step goes on with task 17.7'
    }

    # Given three old servers: one runs the new cluster, one is cleared, one is released; When the clean-up asks which of them are gone; Then the
    # first two are, each by its own proof, and the third is not; and when the new cluster cannot be read, only the cleared one is; So
    # that no record of a server is removed that may still be needed; As measured by the answers.
    It 'S-DOWN-22: an old server is gone when it is cleared or is a node of the new cluster now, and nothing else proves it' {
        Set-HVRelease @{ 'ABC1232' = 'cleared'; 'ABC1233' = 'install begun' }
        Get-ServersSaid | Should -Be @('OLD-N1 True', 'OLD-N2 True', "OLD-N3 False its release says 'install begun', not yet cleared")
        $global:HVGuard.Nodes['AZN-01'].On = $false
        $said = Get-ServersSaid
        $said[0] | Should -Be ('OLD-N1 False the new cluster could not be read (no server of the plan answers as a node of it; ' +
            'letter C of the first page reads its servers into the plan)')
        $said[1] | Should -Be 'OLD-N2 True'
        $said[2] | Should -BeLike 'OLD-N3 False the new cluster could not be read*'
        Set-HVRelease @{ 'ABC1232' = 'cleared'; 'ABC1233' = 'cleared' }
        $global:HVGuard.Nodes['AZN-01'].On = $true
        (Get-ServersSaid)[2] | Should -Be 'OLD-N3 True'
    }
}
