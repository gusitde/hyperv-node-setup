# The three works of the RAID page (helper D) count as work for the first page (S-HELPERRUN-13; Start/HelperState.ps1): each says so right before
# its tasks begin, and not before. The iDRAC, the disks and the task engine are stand-ins. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The RAID page: what counts as work' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # Given the RAID page with a free disk, a RAID drive and an empty one that Windows holds offline; When a drive is made, deleted or brought
    # online; Then each counts as one task, before its tasks run; and When the person leaves the list or gives no answer; Then none counts; So
    # that the first page says of helper D what was done, and nothing of a look; As measured by the count of the tasks.
    It 'S-HELPERRUN-13: making, deleting and bringing online each count as work, and leaving a list does not' {
        $row = [pscustomobject]@{ Free = $true; No = 1; Name = 'OLD'; Level = 'RAID 1'; Size = '1 GB'
            Volume = @{ Number = 1; Name = 'OLD'; Drives = @(); Windows = @{ Number = 3 } } }
        Mock Get-RaidPageRecord { @{ Error = ''; LeftOut = @{} } }
        foreach ($name in 'Get-RaidDiskRows', 'Get-RaidDeleteRows', 'Get-RaidOnlineRows') { Mock $name { @($global:HVRaidRow) } }
        $global:HVRaidRow = $row
        Mock Get-RaidRowText { 'RAID drive 1' }
        Mock Get-RaidControllerOf { @{ Id = 'one'; Disks = @() } }
        Mock Get-RaidControllerWhyNot { '' }
        Mock Read-RaidDiskMarks { if ($global:HVRaidMark) { @{ Bay = 1; Bytes = 1GB } } }
        Mock Read-RaidLevel { @{ Level = 'RAID 1'; Bytes = 1GB; Survives = 'one disk' } }
        Mock Read-RaidName { 'VMS' }
        foreach ($name in 'Get-RaidMakeSteps', 'Get-RaidDeleteSteps', 'New-RaidOnlineStep', 'Get-RaidOnlineWhat') { Mock $name { 'a stand-in' } }
        Mock Invoke-FlowSteps { $global:HVRaidCount = $script:HelperTasks; @{ Exit = 0; Rows = @() } }
        $works = { Invoke-RaidMake -Cfg $null -Session $null -State $null }, { Invoke-RaidDelete -Cfg $null -Session $null -State $null },
            { Invoke-RaidOnline -Cfg $null -State $null }
        foreach ($work in $works) {
            $had = $script:HelperTasks
            $global:HVRaidMark = $true
            Set-HVAnswers @('1')
            & $work | Should -Be 0 -Because "$work"
            $global:HVRaidCount | Should -Be ($had + 1) -Because "it counts before its tasks run: $work"
            $global:HVRaidMark = $false
            Set-HVAnswers @('2')
            & $work | Should -Be 2 -Because "$work"
            $script:HelperTasks | Should -Be ($had + 1) -Because "a list that was left is no work: $work"
        }
        foreach ($name in 'HVRaidRow', 'HVRaidMark', 'HVRaidCount') { Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue }
    }
}
