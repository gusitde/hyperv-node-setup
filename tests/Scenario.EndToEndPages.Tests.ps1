# The screens of phase 5 in the mock-up (WIZARD-MOCKUP.html) are made of lines of the stored end-to-end runs (source/dryrun/runs/):
# nothing on them is typed by hand. This file checks that, and that the runs of phase 5 are stored.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The pages that are built from the end-to-end runs' {
    It 'the four runs of phase 5 are stored' {
        foreach ($n in 10..13) { Test-Path -LiteralPath (Join-Path $global:HVRoot "source/dryrun/runs/run$n.txt") | Should -BeTrue -Because "run$n.txt" }
    }

    It 'every console line of the screens of phase 5 in the mock-up is a line of a stored run' {
        $out = @(& python3 -B (Join-Path $global:HVRoot 'tools/Test-MockupRuns.py') 2>&1)
        $LASTEXITCODE | Should -Be 0 -Because ($out -join "`n")
        "$($out[-1])" | Should -Match '^MOCKUP LINES: all lines'
    }

    It 'no screen of phase 5 in the mock-up still says that it is a preview from the design' {
        $files = @(Get-ChildItem -LiteralPath (Join-Path $global:HVRoot 'source/mockup/html') -Filter '*.html')
        @($files | Where-Object { [System.IO.File]::ReadAllText($_.FullName) -match 'Preview from the design' }).Count | Should -Be 0
    }
}
