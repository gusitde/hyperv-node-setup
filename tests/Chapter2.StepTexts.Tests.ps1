# The texts of the tasks of chapter 2 as a person reads them at a server (S-C2TEXT-1 to S-C2TEXT-2). A real task speaks of
# the machines of that person: the names of the examples (AZL-N1, AZN-01, AZL-OLD) belong to the dry run alone.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll { Restore-HVEnvironment }

Describe 'The texts of the tasks of chapter 2' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given the twelve steps of chapter 2; When a real task shows what it does, why, its risk and its command; Then none of these
    # texts names a server or a cluster of the examples; So that nobody reads the name of a machine that is not theirs and takes it
    # for the one that is worked on; As measured by the texts of every task that does real work, and by a dry task that still does.
    It 'S-C2TEXT-1: a real task names no server and no cluster of the examples' {
        $real = 0
        $named = foreach ($task in @(Get-ChapterTwoEntries | ForEach-Object { $_.Tasks })) {
            $text = @(@($task.What) + @($task.Why) + @($task.Risk) + @($task.Marks) + "$($task.Command)") -join ' '
            $isReal = [bool](Get-Command -Name "New-ChapterTwoRealStep$("$($task.Id)" -replace '\.', 'x')" -ErrorAction SilentlyContinue)
            if ($isReal) { $real++ }
            if ($text -match 'AZL-|AZN-|HV-NODE-|azl-new') { [pscustomobject]@{ Id = "$($task.Id)"; Real = $isReal } }
        }
        $real | Should -BeGreaterThan 50
        @($named | Where-Object { $_.Real } | ForEach-Object { $_.Id }) -join ', ' | Should -BeExactly ''
        @($named | Where-Object { -not $_.Real }).Count | Should -BeGreaterThan 0
    }

    # Given a start of chapter 2; When its first lines are written; Then they say that most tasks are real and that a step names its
    # dry-run tasks; So that nobody takes a real task for a rehearsal; As measured by the line.
    It 'S-C2TEXT-2: the start says that most tasks are real' {
        Set-HVCanAsk $false
        $null = Invoke-AzureLocalCluster -Bound @{}
        @($global:HVLines) | Should -Contain 'INFO Most tasks of chapter 2 are real. A step names its dry-run tasks: those change nothing.'
        @($global:HVLines | Where-Object { $_ -like '*in this version is a dry run*' }).Count | Should -Be 0
    }
}
