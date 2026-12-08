<#
.SYNOPSIS
    Checks PowerShell files against the code rule of this project.
.DESCRIPTION
    The rule: a file has fewer than 300 lines, a function fewer than 30 lines, the code is nested
    at most 3 levels deep (4 spaces a level), and no line is longer than 160 characters.
    The depth is counted from the function a line is in; in a test file from the test block
    (It, BeforeAll ...), because Describe, Context and It already take three levels. Text inside
    a comment block or a here-string is not code and is not counted for depth.
    Prints one line per break and ends with exit code 1 when there is any.
.EXAMPLE
    pwsh -File ./tools/Test-CodeRules.ps1 ./HyperVNode ./Setup-HyperVNode.ps1 ./tools ./tests
#>
param(
    [Parameter(Mandatory = $true, Position = 0, ValueFromRemainingArguments = $true)][string[]]$Path,
    [int]$FileMax = 300,
    [int]$FunctionMax = 30,
    [int]$DepthMax = 3,
    [int]$LineMax = 160
)

$script:TestBlocks = @('It', 'BeforeAll', 'BeforeEach', 'AfterAll', 'AfterEach', 'BeforeDiscovery')

function Get-RuleFiles {
    param([string[]]$Path)
    $files = @()
    foreach ($p in $Path) {
        if (Test-Path -LiteralPath $p -PathType Container) {
            $files += @(Get-ChildItem -LiteralPath $p -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1' } | ForEach-Object { $_.FullName })
        }
        else { $files += (Resolve-Path -LiteralPath $p).Path }
    }
    return @($files | Sort-Object -Unique)
}

function Get-Indent {
    param([string]$Line)
    return ($Line.Length - $Line.TrimStart(' ').Length)
}

# The blocks whose own indent is the zero of the depth count: functions, and test blocks.
function Get-DepthContainers {
    param($Ast)
    $functions = @($Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
    $isBlock = { param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $script:TestBlocks -contains $n.GetCommandName() }
    $blocks = @($Ast.FindAll($isBlock, $true))
    return @(@($functions) + @($blocks) | Sort-Object { $_.Extent.EndLineNumber - $_.Extent.StartLineNumber } -Descending)
}

# For every line: the indent of the innermost function or test block it is in (0 outside), or -1
# for a line inside a comment block or a here-string (text, not code).
function Get-DepthBase {
    param($Ast, [string[]]$Lines, $Tokens)
    $base = New-Object int[] ($Lines.Count + 1)
    foreach ($c in (Get-DepthContainers -Ast $Ast)) {
        $indent = Get-Indent $Lines[$c.Extent.StartLineNumber - 1]
        for ($i = $c.Extent.StartLineNumber; $i -le $c.Extent.EndLineNumber; $i++) { $base[$i] = $indent }
    }
    $text = @($Tokens | Where-Object { $_.Kind -in 'Comment', 'HereStringExpandable', 'HereStringLiteral' })
    foreach ($k in $text) {
        for ($i = $k.Extent.StartLineNumber + 1; $i -le $k.Extent.EndLineNumber; $i++) { $base[$i] = -1 }
    }
    return $base
}

function Get-LineBreaks {
    param([string]$File, [string[]]$Lines, [int[]]$Base)
    $found = @()
    for ($i = 1; $i -le $Lines.Count; $i++) {
        $text = $Lines[$i - 1]
        if ($text.Length -gt $LineMax) { $found += "LINE      ${File}:$i  $($text.Length) characters" }
        if (-not $text.Trim()) { continue }
        if ($Base[$i] -lt 0) { continue }
        $depth = [math]::Floor(((Get-Indent $text) - $Base[$i]) / 4)
        if ($depth -gt $DepthMax) { $found += "DEPTH     ${File}:$i  $depth levels" }
    }
    return $found
}

function Get-FileBreaks {
    param([string]$File)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($File, [ref]$tokens, [ref]$errors)
    $lines = @([System.IO.File]::ReadAllLines($File))
    $name = Resolve-Path -LiteralPath $File -Relative
    $found = @()
    if ($errors.Count -gt 0) { $found += "PARSE     ${name}:$($errors[0].Extent.StartLineNumber)  $($errors[0].Message)" }
    if ($lines.Count -ge $FileMax) { $found += "FILE      $name  $($lines.Count) lines" }
    foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
        $span = $f.Extent.EndLineNumber - $f.Extent.StartLineNumber + 1
        if ($span -ge $FunctionMax) { $found += "FUNCTION  ${name}:$($f.Extent.StartLineNumber)  $($f.Name) has $span lines" }
    }
    $found += @(Get-LineBreaks -File $name -Lines $lines -Base (Get-DepthBase -Ast $ast -Lines $lines -Tokens $tokens))
    return $found
}

$files = @(Get-RuleFiles -Path $Path)
$breaks = @()
foreach ($file in $files) { $breaks += @(Get-FileBreaks -File $file) }
$breaks | ForEach-Object { $_ }
$kinds = @($breaks | Group-Object { ($_ -split '\s+')[0] } | ForEach-Object { "$($_.Name) $($_.Count)" })
$rule = "files < $FileMax lines, functions < $FunctionMax lines, depth <= $DepthMax, lines <= $LineMax"
if ($breaks.Count -eq 0) { "CODE RULES: clean ($($files.Count) files; $rule)"; exit 0 }
"CODE RULES: $($breaks.Count) break(s) in $($files.Count) files ($($kinds -join ', '))"
exit 1
