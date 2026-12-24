# A folder of the wizard that others can change, and the steps of chapter 2. What is saved in that folder names the servers that
# step 14 erases and the files that step 16 deletes, so the rule of steps 1, 2 and 5 holds for them too (Start.OpenFolderRuns.Tests.ps1).
#
# S-C2FOLDER-1  Given  accounts other than the administrators can change the folder of the wizard
#               When   a step of chapter 2 that changes something is chosen
#               Then   it does not start: one FAIL line says why and what to do, nothing is asked and no task begins
#               So that a file that somebody put there steers no erase, no move and no deletion
#               As measured by: exit code 1, one FAIL line, 0 questions, 0 tasks, 0 changes; the same step from a closed folder begins
# S-C2FOLDER-2  Given  the same folder
#               When   a step of chapter 2 is chosen that only reads, or writes files of the wizard
#               Then   it begins
#               So that a person can still look at what is there
#               As measured by: its tasks begin, and no line says "is not started"
# S-C2FOLDER-3  Given  the wizard is started from such a folder
#               When   the WARN at the start, the README and the guide name the steps of chapter 2 that do not start from it
#               Then   these are the steps that the code refuses, no more and no fewer
#               So that the words and the code cannot drift apart
#               As measured by: the numbers in the texts, compared with the steps that have a real task which changes something
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $two = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $two 'Parts.psd1')).Parts)) { . (Join-Path $two $part) }
    $script:Finding = 'BUILTIN\Users may write to the folder itself'
    # The numbers in a text such as '7, 8, 11, 13 to 16, 18', each one written out.
    function script:Expand-StepNumbers {
        param([string]$Text)
        foreach ($part in ($Text -split ',')) {
            $ends = @([regex]::Matches($part, '\d+') | ForEach-Object { [int]$_.Value })
            $ends[0]..$ends[-1]
        }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A folder of the wizard that others can change: the steps of chapter 2' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $global:HVBegun = 0
        Mock Invoke-ChapterTwoSteps { $global:HVBegun++; return @{ Exit = 0; Rows = @() } }
        Mock Write-FlowSummary { }
        $global:HVWorld.OpenWriters = @($script:Finding)
    }

    It 'S-C2FOLDER-1: step <_> changes something: it does not start from there, and it begins from a closed folder' -ForEach @(7, 8, 11, 13, 14, 15, 16, 18) {
        @(Invoke-ChapterTwoEntry -Key $_)[-1] | Should -Be 1
        $global:HVBegun | Should -Be 0
        (Get-HVLineMatch "^FAIL Step $_ is not started: accounts other than the administrators group, .* Nothing was changed\.$").Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        $global:HVWorld.OpenWriters = @()
        @(Invoke-ChapterTwoEntry -Key $_)[-1] | Should -Be 0
        $global:HVBegun | Should -Be 1
    }

    It 'S-C2FOLDER-2: step <_> only reads, or writes files of the wizard: it begins from there too' -ForEach @(9, 10, 12, 17) {
        @(Invoke-ChapterTwoEntry -Key $_)[-1] | Should -Be 0
        $global:HVBegun | Should -Be 1
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
    }

    It 'S-C2FOLDER-3: the texts name the steps that the code refuses, no more and no fewer' {
        $refused = @(7..18 | Where-Object {
                Test-ChapterTwoEntryChanges -Steps @((Get-ChapterTwoEntry -Key $_).Tasks | ForEach-Object { New-ChapterTwoFlowStep -Data $_ }) })
        Write-OpenFolderWarning
        $said = "$(Get-HVLineMatch '^WARN Accounts other than the administrators group')"
        $said | Should -Match 'the steps of chapter 2 that change something \((?<n>[^)]+)\) do not start from it'
        $null = $said -match 'the steps of chapter 2 that change something \((?<n>[^)]+)\) do not start from it'
        $numbers = $Matches['n']
        @(Expand-StepNumbers -Text $numbers) -join ' ' | Should -Be ($refused -join ' ')
        foreach ($file in 'README.md', 'source\guide\02-copy-the-folder-to-the-server.md', 'source\guide\03-start-the-wizard-the-first-page.md') {
            $text = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot $file)) -replace '\s+', ' '
            $text | Should -Match "the steps of chapter 2 that change something \($([regex]::Escape($numbers))\)"
        }
    }
}
