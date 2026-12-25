# What the wizard writes to the console: the head of a list of facts, one line, a table. Each of the
# three goes to the detail log of the run too, as a LINE (Log/DetailLog.ps1), when one is open.

# A text as it is shown and logged. Names that another computer gave (a VM, a switch, a node) are
# printed as they came, and such a name may carry a control character that moves the cursor or wipes
# a line of the console: every control character becomes a question mark. So does every character
# that reorders or hides text (the marks of direction U+202A to U+202E and U+2066 to U+2069, the
# characters of no width U+200B to U+200F and U+FEFF, the soft hyphen U+00AD): it can make a line
# read otherwise than it is. With -KeepBreaks a tab and a line break stay (a table is one text of
# many lines).
function ConvertTo-ShownText {
    param([string]$Text, [switch]$KeepBreaks)
    $hidden = '\u00AD\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF'
    if ($KeepBreaks) { return ($Text -replace ('[\x00-\x08\x0B\x0C\x0E-\x1F\x7F-\x9F' + $hidden + ']'), '?') }
    return ($Text -replace ('[\x00-\x1F\x7F-\x9F' + $hidden + ']'), '?')
}

# A cell of a table as it is shown: a text is cleaned as ConvertTo-ShownText cleans it, every text of
# a list too; a number, a yes or no and nothing stay as they are (a table aligns numbers otherwise).
# The texts of a list come back one by one, not as one list behind a comma: Windows PowerShell 5.1
# wraps such a list, and the wrap shows wherever the list is written as JSON. ConvertTo-ShownRow
# puts them into a list again, so that a list of one text stays a list in its table.
function ConvertTo-ShownCell {
    param($Value)
    if ($null -eq $Value -or ($Value -is [ValueType] -and $Value -isnot [char])) { return $Value }
    if ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]) {
        return @($Value | ForEach-Object { ConvertTo-ShownCell -Value $_ })
    }
    return (ConvertTo-ShownText "$Value")
}

# A row of a table with every cell cleaned: the same columns in the same order.
function ConvertTo-ShownRow {
    param($Row)
    $out = [ordered]@{}
    foreach ($p in $Row.PSObject.Properties) {
        $isList = ($p.Value -is [System.Collections.IEnumerable] -and $p.Value -isnot [string])
        if ($isList) { $out["$($p.Name)"] = @($p.Value | ForEach-Object { ConvertTo-ShownCell -Value $_ }) }
        else { $out["$($p.Name)"] = ConvertTo-ShownCell -Value $p.Value }
    }
    return [pscustomobject]$out
}

# The head of a list of facts: SERVER, PORTS, STORAGE, CLUSTER <name>, QUESTIONS, RESTART, NEXT.
# The other heading, Write-Title (UI/Prompts.ps1), opens a stage of the run: a step, its dry run.
function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host ('==== {0} ' -f (ConvertTo-ShownText $Title)).PadRight(78, '=') -ForegroundColor Cyan
    Write-DetailLog -Kind 'LINE' -Text "==== $Title"
}

# One line with its status word, broken between its words when the window is narrower (Core/Window.ps1). The detail
# log (Log/DetailLog.ps1) gets the same text as one line.
function Write-Line {
    param([string]$Status, [string]$Text)
    $colors = @{ OK = 'Green'; PASS = 'Green'; DONE = 'Green'; TODO = 'Cyan'; ASK = 'Yellow'; WARN = 'Yellow'; FAIL = 'Red'; STOP = 'Red'; SKIP = 'DarkGray'
        INFO = 'Gray' }
    $color = 'Gray'
    if ($colors.ContainsKey($Status)) { $color = $colors[$Status] }
    Write-Host (Format-ScreenText -Text ('  {0,-5} {1}' -f $Status, (ConvertTo-ShownText $Text)) -Indent 8) -ForegroundColor $color
    Write-DetailLog -Kind 'LINE' -Text ('{0,-5} {1}' -f $Status, $Text)
}

# A line that ends with a command for the person at the window ('... : Get-VM ...'). When the line does not fit the
# window, the command stands alone below its text, unbroken, so that it can be copied as it stands (Core/Window.ps1).
function Write-LineCommand {
    param([string]$Status, [string]$Text)
    $width = Get-ConsoleWidth
    $at = [regex]::Match($Text, ': (?=(\$s = )?(Add|Get|Start)-[A-Z][A-Za-z]+ -)')
    if ($width -eq 0 -or -not $at.Success -or $Text.Length + 8 -le $width) { Write-Line $Status $Text; return }
    $command = $Text.Substring($at.Index + 2)
    Write-Line $Status $Text.Substring(0, $at.Index + 1)
    Write-Host ('        ' + (ConvertTo-ShownText $command)) -ForegroundColor DarkCyan
    Write-DetailLog -Kind 'LINE' -Text $command
}

# A table. Every cell is cleaned before the table is formatted: a carriage return in a cell must not
# reach the console, where it would write over the start of its row. A table that is wider than the window is shown
# with narrower columns (Get-TableColumns); the detail log always gets it as wide as it is.
function Write-Table {
    param($Rows)
    if (@($Rows).Count -eq 0) { return }
    $shown = @($Rows | ForEach-Object { ConvertTo-ShownRow -Row $_ })
    # -Property *: without it Format-Table shows only the first ten columns
    $text = ($shown | Format-Table -Property * -AutoSize -Wrap | Out-String -Width 220).TrimEnd()
    $screen = $text
    $columns = @(Get-TableColumns -Rows $shown)
    if ($columns.Count -gt 0) { $screen = ($shown | Format-Table -Property $columns -Wrap | Out-String -Width 220).TrimEnd() }
    Write-Host (ConvertTo-ShownText $screen -KeepBreaks)
    Write-DetailLog -Kind 'LINE' -Text $text.TrimStart("`r", "`n")
}
