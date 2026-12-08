# The console pictures of the README (docs/img/*.svg): tools/build_readme_pictures.py --check finds each picture as the
# stored runs give it now, and each file is there and ASCII only. python3 -B is run from the test. ASCII only.

BeforeAll {
    $script:Project = Split-Path -Parent $PSScriptRoot
    $script:Python = (Get-Command -Name python3 -ErrorAction SilentlyContinue)
    $script:Pictures = @('first-page', 'step', 'moves')
    function script:Invoke-PictureCheck {
        $tool = Join-Path $script:Project 'tools/build_readme_pictures.py'
        $out = @(& $script:Python.Source -B $tool --check 2>&1 | ForEach-Object { "$_" })
        return @{ Lines = $out; Code = $LASTEXITCODE; Text = ($out -join "`n") }
    }
}

Describe 'the README pictures' {
    It 'python3 is there' { $script:Python | Should -Not -BeNullOrEmpty }

    It 'build_readme_pictures.py --check ends with exit code 0: every picture is as the stored runs give it' {
        $r = Invoke-PictureCheck
        $r.Code | Should -Be 0 -Because $r.Text
        foreach ($name in $script:Pictures) {
            @($r.Lines | Where-Object { $_ -match ('^' + [regex]::Escape($name) + ': run\d+\.txt lines \d+-\d+, .*, same$') }).Count |
                Should -Be 1 -Because "the check prints one line for $name"
        }
    }

    It 'the file <_>.svg is there' -ForEach @('first-page', 'step', 'moves') {
        Join-Path $script:Project "docs/img/$_.svg" | Should -Exist
    }

    It 'the file <_>.svg holds no character above 127' -ForEach @('first-page', 'step', 'moves') {
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path $script:Project "docs/img/$_.svg"))
        $bytes.Count | Should -BeGreaterThan 0
        @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
    }
}
