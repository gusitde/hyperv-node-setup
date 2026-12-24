# How a text fits the window that is open: words stay whole, and a table that is wider than the window gets narrower
# columns. Only the window is meant: the detail log gets every text as one line and every table at its full width
# (Core/Console.ps1), and nothing is broken when the output goes into a file or to another program.

# How many characters a line of this window takes: one less than the window is wide, so that a full line is not
# followed by an empty one. 0 when no window shows the text, when its width is not known, and when it is narrower
# than 60: nothing is then broken or made narrower.
function Get-ConsoleWidth {
    try {
        if ([Console]::IsOutputRedirected) { return 0 }
        $width = [int]$Host.UI.RawUI.WindowSize.Width
        if ($width -ge 60) { return ($width - 1) }
    }
    catch { $null = $_ }
    return 0
}

# A text for the window with its words whole: a line that is too long is broken at a space, and what follows starts
# $Indent characters from the left, under the text of the first line. A word that is longer than a line (a path, a
# hash) stays whole: the window itself breaks it, as it does with every text without this function.
# A command is never broken here: it is one line, so that it can be copied from the window as it stands.
function Format-ScreenText {
    param([string]$Text, [int]$Indent = 2)
    $width = Get-ConsoleWidth
    $rest = $Text.TrimEnd()
    if ($width -eq 0 -or $rest.Length -le $width) { return $Text }
    $lines = @()
    while ($rest.Length -gt $width) {
        $cut = $rest.LastIndexOf(' ', $width)
        if ($cut -le $Indent) { $cut = $rest.IndexOf(' ', $width) }
        if ($cut -lt 0) { break }
        $lines += $rest.Substring(0, $cut).TrimEnd()
        $rest = (' ' * $Indent) + $rest.Substring($cut).TrimStart()
    }
    return ((@($lines) + $rest) -join "`n")
}

# Whether a line goes on with the sentence of the line before it: that one ends no sentence, and this one begins with a
# small letter or a bracket. A name or a number at its beginning says nothing: then the line before must be a full one
# (the code breaks its lines near 88 characters), and neither may be an item of a list or the path of a file.
function Test-SentenceGoesOn {
    param([string]$Before, [string]$Line)
    $item = '\A(- |\d+[.)] |[A-Za-z]:\\|\\\\)'
    if (-not $Before -or $Before -match '[.:;?!]\z' -or $Line -match $item) { return $false }
    return ($Line -cmatch '\A[a-z(\[]' -or ($Before.Length -ge 70 -and $Before -notmatch $item))
}

# The lines of an explanation when one of them is longer than the window: a sentence that the code keeps on several
# lines becomes one line again, so that it is broken where the window ends, and not there and where the code broke it
# too. Else the lines stay as they are.
function Join-SentenceLines {
    param([string[]]$Lines, [int]$Indent = 2)
    $room = (Get-ConsoleWidth) - $Indent
    if ($room -lt 1 -or @($Lines | Where-Object { "$_".Length -gt $room }).Count -eq 0) { return @($Lines) }
    $out = @()
    $before = ''
    foreach ($line in @($Lines)) {
        if (Test-SentenceGoesOn -Before $before -Line $line) { $out[-1] = "$($out[-1]) $line" } else { $out += "$line" }
        $before = "$line"
    }
    return @($out)
}

# How many characters a cell of a table takes, as Format-Table shows it: a list stands in braces.
function Get-CellLength {
    param($Value)
    if ($null -eq $Value) { return 0 }
    if ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]) { return ("{$(@($Value) -join ', ')}".Length) }
    return ('{0}' -f $Value).Length
}

# The columns of a table that is wider than the window, for Format-Table: every column with a width of its own, the
# widest ones made narrower until a row fits, so that a cell is broken at its words and inside its column. Nothing
# when the table fits as it is, when no window shows it, and when the columns would get narrower than 12 characters:
# the table is then shown as it is. A table is never made wider than 220 characters (Write-Table).
function Get-TableColumns {
    param([object[]]$Rows)
    $room = [math]::Min((Get-ConsoleWidth), 220)
    if ($room -eq 0) { return @() }
    $wide = [ordered]@{}
    foreach ($p in $Rows[0].PSObject.Properties) {
        $longest = ($Rows | ForEach-Object { Get-CellLength $_."$($p.Name)" } | Measure-Object -Maximum).Maximum
        $wide["$($p.Name)"] = [math]::Max([int]$longest, "$($p.Name)".Length)
    }
    $most = $room + 1
    do {
        $most--
        $row = $wide.Count - 1
        foreach ($width in $wide.Values) { $row += [math]::Min($width, $most) }
    } while ($row -gt $room -and $most -gt 11)
    if ($most -eq 11 -or ($wide.Values | Measure-Object -Sum).Sum + $wide.Count - 1 -le $room) { return @() }
    return @($wide.Keys | ForEach-Object { @{ Name = "$_"; Expression = "$_"; Width = [int][math]::Min($wide["$_"], $most) } })
}
