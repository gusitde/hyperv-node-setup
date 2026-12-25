# The list of what runs on real servers have shown (AzureLocalCluster/Lab), S-LAB-1 to S-LAB-3: which of the tasks that cannot be taken back a
# version offers. The build for the lab itself is in Security.Release.Tests.ps1 (S-LAB-4). ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:New-LabPoint { param([string]$Shown, [string]$Text) return @{ Id = 'L-1'; Tasks = @('18.6'); Shown = $Shown; Run = ''; Text = $Text } }
}
AfterAll { Restore-HVEnvironment }

Describe 'What runs on real servers have shown' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given the list as it is in this version; When it is read; Then it is no build for the lab, its points have ids in their order and a text,
    # every task that it names is a task of the wizard, each of the tasks that cannot be taken back is named by one point at least, and a
    # point has a date and its run or neither; So that a release never offers such a task by a slip in the list; As measured by it.
    It 'S-LAB-1: the list of this version is that of a release, and names every task that cannot be taken back' {
        $list = Get-LabList
        $list.Build | Should -BeExactly ''
        @($list.Points | ForEach-Object { "$($_.Id)" }) | Should -Be @(1..@($list.Points).Count | ForEach-Object { "L-$_" })
        $ids = @(Get-ChapterTwoEntries | ForEach-Object { $_.Tasks } | ForEach-Object { "$($_.Id)" })
        $named = @($list.Points | ForEach-Object { $_.Tasks } | Sort-Object -Unique)
        @($named | Where-Object { $ids -notcontains $_ }) | Should -BeNullOrEmpty
        $named | Should -Be @('17.4', '17.5', '17.6', '18.3', '18.4', '18.5', '18.6')
        foreach ($point in @($list.Points)) {
            "$($point.Text)" | Should -Match '\A[a-z]' -Because "$($point.Id)"
            "$($point.Shown)" | Should -Match '\A(\d{4}-\d{2}-\d{2})?\z' -Because "$($point.Id)"
            [bool]"$($point.Shown)" | Should -Be ([bool]"$($point.Run)") -Because "$($point.Id)"
        }
    }

    # Given points with a date, without one, or with something that is no date; a task that no point names; and a list that cannot be read; When a
    # task asks whether it is offered; Then it is only when every point that names it has a date, and in the last two cases it throws;
    # So that a gap in the list is never taken for a yes; As measured by the reason and the error.
    It 'S-LAB-2: a task is offered when every point that names it has a date, and a gap in the list is no yes' {
        Mock Get-LabList { $global:HVLab }
        $global:HVLab = @{ Build = ''; Points = @((New-LabPoint '2027-01-04' 'the first'), (New-LabPoint '' 'the second')) }
        Get-LabLeftOut -Id '18.6' | Should -Be 'this version does not offer it yet: no run on real servers has shown the second'
        $global:HVLab.Points[1].Shown = 'soon'
        Get-LabLeftOut -Id '18.6' | Should -Be 'this version does not offer it yet: no run on real servers has shown the second'
        $global:HVLab.Points[1].Shown = '2027-01-05'
        Get-LabLeftOut -Id '18.6' | Should -BeExactly ''
        { Get-LabLeftOut -Id '17.6' } | Should -Throw '*does not name task 17.6'
        $global:HVLab.Points = $null
        { Get-LabLeftOut -Id '18.6' } | Should -Throw '*does not name task 18.6'
        Mock Get-LabList { throw 'the file is cut short' }
        { Get-LabLeftOut -Id '18.6' } | Should -Throw 'the file is cut short'
    }

    # Given a build for the lab, a release, and a list that cannot be read; When a step begins; Then the first says at the head of the step that it is
    # a copy for test servers alone, and the others say nothing of it; So that nobody takes the one for the other; As measured by
    # the lines of the head.
    It 'S-LAB-3: a build for the lab says so at the head of every step, and a release does not' {
        Set-HVCanAsk $false
        Install-HVDryMocks
        Mock Get-LabList { @{ Build = 'LAB BUILD'; Points = @() } }
        $null = Invoke-ChapterTwoEntry -Key 17
        @($global:HVLines | Where-Object { $_ -like 'WARN LAB BUILD: a copy for test servers alone, never for a customer.*' }).Count | Should -Be 1
        foreach ($list in { @{ Build = ''; Points = @() } }, { throw 'the file is cut short' }) {
            Mock Get-LabList $list
            $global:HVLines.Clear()
            $null = Invoke-ChapterTwoEntry -Key 17
            @($global:HVLines | Where-Object { $_ -like '*LAB BUILD*' }) | Should -BeNullOrEmpty
        }
    }
}
