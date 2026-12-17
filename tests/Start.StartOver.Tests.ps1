# Start over, in the settings helper of the first page (Start/StartOver.ps1): every step shows as not run yet and
# the questions are asked again, while every file of the wizard is kept in a folder of its own (S-SET-2 to S-SET-4).
# The files are real files in the temp folder of the test. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-OverFolders { return @([System.IO.Directory]::GetDirectories((Get-HVFolder), 'HyperV-Node.before-start-over-*')) }
    function script:Set-OverFile {
        param([string]$Name, [string]$Text)
        [System.IO.File]::WriteAllText([System.IO.Path]::Combine((Get-HVFolder), $Name), $Text)
    }
    function script:Get-OverFile {
        param([string]$Folder, [string]$Name)
        $path = [System.IO.Path]::Combine($Folder, $Name)
        if (-not [System.IO.File]::Exists($path)) { return $null }
        return [System.IO.File]::ReadAllText($path)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Settings page: start over' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Write-HVAnswersFile @{ SwitchName = 'Saved'; VMName = 'SavedVM' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $script:Cfg = (Resolve-Config -Bound @{ CpuCount = 2 }).Cfg
        Save-PhaseResult -Phase 1 -Code 0
        Save-PhaseResult -Phase 7 -Code 0 -Dry
        Set-OverFile -Name 'HyperV-Node.moves.json' -Text '{"moved":["vm-a to HV-NODE-01"]}'
        Set-OverFile -Name 'HyperV-Node.rights-given.json' -Text '{"given":[{"what":"role","name":"Reader"}]}'
        Set-OverFile -Name 'HyperV-Node.newcluster.json' -Text '{"cluster":{"name":"AZL-NEW"}}'
        Set-OverFile -Name 'notes-of-somebody.txt' -Text 'not a file of the wizard'
        Set-OverFile -Name 'HyperV-Node_20261217-101010.log' -Text 'the log of an earlier run'
        $script:NotesBefore = [System.IO.File]::ReadAllText($global:HVPhaseStatePath)
        Clear-HVRun
    }

    # Given notes that say that steps 1 and 7 ran, saved answers, the parameters of chapter 2 and two records of what
    # the wizard changed, next to the script; When the settings helper is answered n to the first question and y to
    # "Start over"; Then a new folder holds a copy of every file of the wizard with the same content, the notes on the
    # steps are no longer next to the script and every step reads as not run yet, the records and the parameters are
    # still where they were and unchanged, a file that is not the wizard's and the log of a run are neither copied nor
    # touched, and the
    # saved answers are asked again with their values kept; So that a run can be done once more from step 1 without
    # one record being lost; As measured by the files, their content, the notes, the settings and the lines.
    It 'S-SET-2: start over keeps a copy of every file of the wizard, takes the notes on the steps away and asks the questions again' {
        @((Read-PhaseState).Keys | Sort-Object) | Should -Be @('1', '7')
        Set-HVAnswers @('n', 'y')
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        (Get-HVConsoleMatch '^  Start over: show every step as not run yet\?$').Count | Should -Be 1
        $folders = @(Get-OverFolders)
        $folders.Count | Should -Be 1
        @([System.IO.Directory]::GetFiles($folders[0]) | ForEach-Object { [System.IO.Path]::GetFileName($_) } | Sort-Object) | Should -Be @(
            'HyperV-Node.answers.json', 'HyperV-Node.moves.json', 'HyperV-Node.newcluster.json', 'HyperV-Node.phases.json', 'HyperV-Node.rights-given.json')
        (Get-OverFile $folders[0] 'HyperV-Node.phases.json') | Should -Be $script:NotesBefore
        (Get-OverFile $folders[0] 'HyperV-Node.moves.json') | Should -Be '{"moved":["vm-a to HV-NODE-01"]}'
        [System.IO.File]::Exists($global:HVPhaseStatePath) | Should -Be $false
        @((Read-PhaseState).Keys).Count | Should -Be 0
        (Get-OverFile (Get-HVFolder) 'HyperV-Node.moves.json') | Should -Be '{"moved":["vm-a to HV-NODE-01"]}'
        (Get-OverFile (Get-HVFolder) 'HyperV-Node.rights-given.json') | Should -Be '{"given":[{"what":"role","name":"Reader"}]}'
        (Get-OverFile (Get-HVFolder) 'HyperV-Node.newcluster.json') | Should -Be '{"cluster":{"name":"AZL-NEW"}}'
        (Get-OverFile (Get-HVFolder) 'notes-of-somebody.txt') | Should -Be 'not a file of the wizard'
        (Get-OverFile (Get-HVFolder) 'HyperV-Node_20261217-101010.log') | Should -Be 'the log of an earlier run' -Because 'the logs stay'
        [System.IO.File]::Exists($global:HVAnswersPath) | Should -Be $true
        $script:Cfg.FromSaved.Count | Should -Be 0
        $script:Cfg.SwitchName | Should -Be 'Saved' -Because 'the values stay, as the proposals'
        $script:Cfg.Given | Should -Contain 'CpuCount' -Because 'the command line stays fixed'
        $said = '^OK Started over: every step shows as not run yet\. 5 file\(s\) that the wizard kept are copied, as they were, to:$'
        (Get-HVLineMatch $said).Count | Should -Be 1
        (Get-HVLineMatch '^INFO   .+HyperV-Node\.before-start-over-\d{8}-\d{6}$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO Step 1 asks its questions again, and step 2 the cluster, with the values of today in \[brackets\]').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }

    # Given the same files; When "Start over" is answered with n, with Enter, or by a session that cannot answer;
    # Then no folder is made, the notes on the steps are where they were, and the settings are as they were; and
    # when the wizard holds no notes on its steps, the question is not asked at all; So that nothing is forgotten
    # without a yes; As measured by the folders, the notes and the questions.
    It 'S-SET-3: without a yes nothing is forgotten, and without notes on the steps the question is not asked' {
        foreach ($answer in 'n', '') {
            Clear-HVRun
            Set-HVAnswers @('n', $answer)
            Show-Settings -Cfg $script:Cfg | Should -Be 0
            @(Get-OverFolders).Count | Should -Be 0
            [System.IO.File]::ReadAllText($global:HVPhaseStatePath) | Should -Be $script:NotesBefore
            $script:Cfg.FromSaved | Should -Contain 'SwitchName'
        }
        [System.IO.File]::Delete($global:HVPhaseStatePath)
        Clear-HVRun
        Set-HVAnswers @('n')
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        @($global:HVPrompts).Count | Should -Be 1
        (Get-HVConsoleMatch 'Start over').Count | Should -Be 0
    }

    # Given settings that come from a settings file, and notes on the steps; When "Start over" is answered with y;
    # Then the notes are taken away and the files are kept as for the wizard's own answers, and the settings are not
    # touched: they are the file's; and when a copy cannot be proven, nothing is taken away and the line says so;
    # So that the notes are never lost before their copy is whole; As measured by the notes, the settings and the lines.
    It 'S-SET-4: settings from a file keep their values; a copy that is not whole stops the start over before anything is taken away' {
        $script:Cfg.Source = 'file C:\x\my.json'
        $given = @($script:Cfg.Given)
        Set-HVAnswers @('y')
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        [System.IO.File]::Exists($global:HVPhaseStatePath) | Should -Be $false
        @(Get-OverFolders).Count | Should -Be 1
        @($script:Cfg.Given) | Should -Be $given
        (Get-HVLineMatch '^INFO Step 1 asks its questions again').Count | Should -Be 0
        Save-PhaseResult -Phase 2 -Code 0
        $notes = [System.IO.File]::ReadAllText($global:HVPhaseStatePath)
        Mock Get-StartOverPrint { [guid]::NewGuid().ToString() }
        Mock Get-Date { '20990101-000000' } -ParameterFilter { $Format -eq 'yyyyMMdd-HHmmss' }
        Clear-HVRun
        Set-HVAnswers @('y')
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        [System.IO.File]::ReadAllText($global:HVPhaseStatePath) | Should -Be $notes
        $said = '^FAIL Not started over: the copy of HyperV-Node\.\S+ in .+ is not whole\. The notes on the steps are as they were\.$'
        (Get-HVLineMatch $said).Count | Should -Be 1
    }
}
