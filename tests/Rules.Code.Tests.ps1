# The owner's code rule (files < 300 lines, functions < 30 lines, depth <= 3, lines <= 160) holds for the whole project,
# and the two checkers (tools/Test-CodeRules.ps1 for PowerShell, tools/Test-SourceRules.py for the sources) find what they should.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Pwsh = [Environment]::ProcessPath
    $script:Work = Join-Path ([System.IO.Path]::GetTempPath()) ('hvrules-' + [guid]::NewGuid().ToString('N'))
    $null = [System.IO.Directory]::CreateDirectory($script:Work)
    # Runs a checker with its paths; returns the output lines and the exit code.
    function Invoke-Checker {
        param([string]$Kind, [string[]]$Paths, [string]$In = $global:HVRoot)
        Push-Location -LiteralPath $In
        try {
            if ($Kind -eq 'ps') { $out = @(& $script:Pwsh -NoProfile -File (Join-Path $global:HVRoot 'tools/Test-CodeRules.ps1') @Paths 2>&1) }
            else { $out = @(& python3 (Join-Path $global:HVRoot 'tools/Test-SourceRules.py') @Paths 2>&1) }
            return @{ Lines = @($out | ForEach-Object { "$_" }); Code = $LASTEXITCODE }
        }
        finally { Pop-Location }
    }
    # A folder in the work folder with the given files: @{ 'a.ps1' = 'text' }.
    function New-CheckDir {
        param([string]$Name, [hashtable]$Files)
        $dir = Join-Path $script:Work $Name
        $null = [System.IO.Directory]::CreateDirectory($dir)
        foreach ($f in $Files.Keys) { [System.IO.File]::WriteAllText((Join-Path $dir $f), $Files[$f]) }
        return $dir
    }
    function Get-Lines { param([int]$Count, [string]$Line = '# line') return ((1..$Count | ForEach-Object { $Line }) -join "`n") + "`n" }
}
AfterAll {
    Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The code rule holds for the project' {
    It 'PowerShell: the two modules, the two launchers, the update script, the tools and the tests have no break of the rule' {
        $paths = @('./HyperVNode', './AzureLocalCluster', './Setup-HyperVNode.ps1', './Setup-AzureLocalCluster.ps1', './Update-HyperVNode.ps1')
        $run = Invoke-Checker -Kind 'ps' -Paths ($paths + @('./tools', './tests'))
        $last = $run.Lines[-1]
        $breaks = @($run.Lines | Where-Object { $_ -match '^(FILE|FUNCTION|DEPTH|LINE|PARSE) ' })
        $files = [regex]::Match($last, '(\d+) files').Groups[1].Value
        [Console]::WriteLine("MEASURE code rule: breaks of the code rule = $($breaks.Count) (target 0) in $files files")
        $last | Should -Match '^CODE RULES: clean'
        $run.Code | Should -Be 0
    }
    It 'the sources of the pages and the build scripts have no break of the rule' {
        $run = Invoke-Checker -Kind 'py' -Paths @('source', 'tools')
        $run.Lines[-1] | Should -Match '^SOURCE RULES: clean'
        $run.Code | Should -Be 0
    }
    # The parts of both modules, and the helpers of the tests, are all loaded into one session: of two functions with one name the
    # later one stays, and whoever meant the other one gets the wrong function without a word. The helpers of the moves replace
    # two stand-ins of Windows on purpose: theirs take one parameter more.
    It 'no two functions of <Folder> have the same name' -ForEach @(@{ Folder = 'HyperVNode', 'AzureLocalCluster'; Known = @() },
        @{ Folder = @('tests/Helpers'); Known = @('Get-VM', 'Get-VMDvdDrive') }) {
        $files = @(Get-ChildItem -LiteralPath @($Folder | ForEach-Object { Join-Path $global:HVRoot $_ }) -Recurse -Filter '*.ps1')
        $names = @($files | Select-String -Pattern '^function (global:)?([\w-]+)' | ForEach-Object { $_.Matches[0].Groups[2].Value })
        $names.Count | Should -BeGreaterThan 50
        @($names | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name } | Sort-Object) | Should -Be $Known
    }
    # A call of a function that was renamed or taken away is noticed only when a person comes to that line. So every command that the
    # wizard calls by its name must be a function of its own or stand in the list of the commands from outside: those of PowerShell, of
    # Windows and of Microsoft's modules. A new one is written into that list on purpose, and one that nobody calls any more leaves it.
    It 'every command that the wizard calls is a function of its own or stands in Helpers/OutsideCommands.txt' {
        $files = @(Get-ChildItem -LiteralPath $global:HVRoot -File) +
            @('HyperVNode', 'AzureLocalCluster' | ForEach-Object { Get-ChildItem -LiteralPath (Join-Path $global:HVRoot $_) -Recurse -File })
        $own = @{}; $calls = @{}
        foreach ($file in @($files | Where-Object { $_.Extension -in '.ps1', '.psm1' })) {
            $code = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $code.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $own[$_.Name] = 1 }
            $said = @($code.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
            foreach ($name in $said) { if ($name) { $calls[$name] = "$name in $($file.Name)" } }
        }
        $own.Count | Should -BeGreaterThan 3000
        $outside = @(Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Helpers/OutsideCommands.txt') | Where-Object { $_ })
        @($calls.Keys | Where-Object { -not $own.ContainsKey($_) -and $outside -notcontains $_ } | ForEach-Object { $calls[$_] }) | Should -BeNullOrEmpty
        @($outside | Where-Object { -not $calls.ContainsKey($_) }) | Should -BeNullOrEmpty -Because 'nobody calls them any more'
    }
}

Describe 'The checker of PowerShell files' {
    BeforeAll {
        $deep = "function Get-Deep {`n    if (`$a) {`n        if (`$b) {`n            if (`$c) {`n                `$x = 1`n            }`n        }`n    }`n}`n"
        $three = "function Get-Three {`n    if (`$a) {`n        if (`$b) {`n            `$x = 1`n        }`n    }`n}`n"
        $body29 = Get-Lines -Count 27 -Line '    $x = 1'
        $body30 = Get-Lines -Count 28 -Line '    $x = 1'
        $here = "function Get-Text {`n    `$t = @'`n                    deep text`n                            deeper text`n'@`n    return `$t`n}`n"
        $comment = "function Get-Note {`n    <#`n                            deep comment`n    #>`n    return 1`n}`n"
        $files = @{
            'ok-29-lines.ps1' = "function Get-Ok {`n$body29}`n"; 'bad-30-lines.ps1' = "function Get-Big {`n$body30}`n"
            'bad-file-300.ps1' = (Get-Lines -Count 300); 'ok-file-299.ps1' = (Get-Lines -Count 299)
            'bad-depth-4.ps1' = $deep; 'ok-depth-3.ps1' = $three
            'bad-line-161.ps1' = "`$x = '" + ('a' * 154) + "'`n"; 'ok-line-160.ps1' = "`$x = '" + ('a' * 153) + "'`n"
            'ok-here-string.ps1' = $here; 'ok-comment.ps1' = $comment; 'bad-parse.ps1' = "function Get-X {`n    if (`n"
        }
        $script:Dir = New-CheckDir -Name 'ps' -Files $files
        $script:Run = Invoke-Checker -Kind 'ps' -Paths @($script:Dir) -In $script:Dir
    }

    It 'a file of 300 lines is reported as FILE, one of 299 is not' {
        @($script:Run.Lines | Where-Object { $_ -match '^FILE +.*bad-file-300\.ps1  300 lines' }).Count | Should -Be 1
        @($script:Run.Lines | Where-Object { $_ -match 'ok-file-299' }).Count | Should -Be 0
    }
    It 'a function of 30 lines is reported as FUNCTION, one of 29 is not' {
        @($script:Run.Lines | Where-Object { $_ -match '^FUNCTION +.*bad-30-lines\.ps1:1  Get-Big has 30 lines' }).Count | Should -Be 1
        @($script:Run.Lines | Where-Object { $_ -match 'ok-29-lines' }).Count | Should -Be 0
    }
    It 'code 4 levels deep is reported as DEPTH, 3 levels is not' {
        @($script:Run.Lines | Where-Object { $_ -match '^DEPTH +.*bad-depth-4\.ps1:5  4 levels' }).Count | Should -Be 1
        @($script:Run.Lines | Where-Object { $_ -match 'ok-depth-3' }).Count | Should -Be 0
    }
    It 'a line of 161 characters is reported as LINE, one of 160 is not' {
        @($script:Run.Lines | Where-Object { $_ -match '^LINE +.*bad-line-161\.ps1:1  161 characters' }).Count | Should -Be 1
        @($script:Run.Lines | Where-Object { $_ -match 'ok-line-160' }).Count | Should -Be 0
    }
    It 'a deep here-string and a deep comment block are text, not code: they are not reported' {
        @($script:Run.Lines | Where-Object { $_ -match 'ok-here-string|ok-comment' }).Count | Should -Be 0
    }
    It 'a file that does not parse is reported as PARSE' {
        @($script:Run.Lines | Where-Object { $_ -match '^PARSE +.*bad-parse\.ps1' }).Count | Should -Be 1
    }
    It 'the summary counts the breaks and the files, and the exit code is 1' {
        $script:Run.Code | Should -Be 1
        $script:Run.Lines[-1] | Should -Match '^CODE RULES: 5 break\(s\) in 11 files \(DEPTH 1, FILE 1, FUNCTION 1, LINE 1, PARSE 1\)$'
    }
    It 'a folder of clean files only says clean and exits with 0' {
        $dir = New-CheckDir -Name 'psclean' -Files @{ 'a.ps1' = "function Get-A {`n    return 1`n}`n"; 'b.ps1' = (Get-Lines -Count 299) }
        $run = Invoke-Checker -Kind 'ps' -Paths @($dir) -In $dir
        $run.Lines[-1] | Should -Match '^CODE RULES: clean \(2 files; '
        $run.Code | Should -Be 0
    }
}

Describe 'The checker of the sources (.js and .py)' {
    BeforeAll {
        $jsBody = Get-Lines -Count 28 -Line '    x = 1;'
        $jsDeep = "function deep() {`n    if (a) {`n        if (b) {`n            if (c) {`n                x = 1;`n            }`n        }`n    }`n}`n"
        $pyBody = Get-Lines -Count 29 -Line '    x = 1'
        $pyDeep = "def deep():`n    if a:`n        if b:`n            if c:`n                x = 1`n"
        $files = @{
            'big.js' = "function big() {`n$jsBody}`n"; 'deep.js' = $jsDeep; 'long.js' = ('// ' + ('a' * 158) + "`n")
            'file.js' = (Get-Lines -Count 300 -Line '// line'); 'fine.js' = "function fine() {`n    return 1;`n}`n"
            'big.py' = "def big():`n$pyBody"; 'deep.py' = $pyDeep; 'long.py' = ('# ' + ('a' * 159) + "`n")
            'file.py' = (Get-Lines -Count 300 -Line '# line'); 'fine.py' = "def fine():`n    return 1`n"
        }
        $script:Dir = New-CheckDir -Name 'src' -Files $files
        $script:Run = Invoke-Checker -Kind 'py' -Paths @($script:Dir)
    }

    It 'a function of 30 lines is reported in <Ext> files' -ForEach @(@{ Ext = 'js' }, @{ Ext = 'py' }) {
        @($script:Run.Lines | Where-Object { $_ -match "^FUNCTION +.*big\.$Ext`:1  big has 30 lines" }).Count | Should -Be 1
    }
    It 'a function nested 4 levels is reported in <Ext> files' -ForEach @(@{ Ext = 'js' }, @{ Ext = 'py' }) {
        @($script:Run.Lines | Where-Object { $_ -match "^DEPTH +.*deep\.$Ext`:1  deep is nested 4 levels" }).Count | Should -Be 1
    }
    It 'a line of 161 characters is reported in <Ext> files' -ForEach @(@{ Ext = 'js' }, @{ Ext = 'py' }) {
        @($script:Run.Lines | Where-Object { $_ -match "^LINE +.*long\.$Ext`:1  161 characters" }).Count | Should -Be 1
    }
    It 'a file of 300 lines is reported in <Ext> files' -ForEach @(@{ Ext = 'js' }, @{ Ext = 'py' }) {
        @($script:Run.Lines | Where-Object { $_ -match "^FILE +.*file\.$Ext  300 lines" }).Count | Should -Be 1
    }
    It 'a clean file is not reported, and the summary has the exit code 1' {
        @($script:Run.Lines | Where-Object { $_ -match 'fine\.' }).Count | Should -Be 0
        $script:Run.Code | Should -Be 1
        $script:Run.Lines[-1] | Should -Match '^SOURCE RULES: 8 break\(s\) in 10 files$'
    }
    It 'a folder of clean files says clean and exits with 0' {
        $dir = New-CheckDir -Name 'srcclean' -Files @{ 'fine.js' = "function fine() {`n    return 1;`n}`n"; 'fine.py' = "def fine():`n    return 1`n" }
        $run = Invoke-Checker -Kind 'py' -Paths @($dir)
        $run.Lines[-1] | Should -Match '^SOURCE RULES: clean \(2 files; '
        $run.Code | Should -Be 0
    }
}
