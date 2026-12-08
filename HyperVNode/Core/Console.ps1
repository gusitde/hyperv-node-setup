# What the wizard writes to the console: the head of a list of facts, one line, a table.

# The head of a list of facts: SERVER, PORTS, STORAGE, CLUSTER <name>, QUESTIONS, RESTART, NEXT.
# The other heading, Write-Title (UI/Prompts.ps1), opens a stage of the run: a phase, its dry run.
function Write-Section {
    param([string]$Title)
    Write-Host ''
    Write-Host ('==== {0} ' -f $Title).PadRight(78, '=') -ForegroundColor Cyan
}

function Write-Line {
    param([string]$Status, [string]$Text)
    $colors = @{ OK = 'Green'; PASS = 'Green'; TODO = 'Cyan'; ASK = 'Yellow'; WARN = 'Yellow'; FAIL = 'Red'; SKIP = 'DarkGray'; INFO = 'Gray' }
    $color = 'Gray'
    if ($colors.ContainsKey($Status)) { $color = $colors[$Status] }
    Write-Host ('  {0,-5} {1}' -f $Status, $Text) -ForegroundColor $color
}

function Write-Table {
    param($Rows)
    # -Property *: without it Format-Table shows only the first ten columns
    if (@($Rows).Count -gt 0) { Write-Host (($Rows | Format-Table -Property * -AutoSize -Wrap | Out-String -Width 220).TrimEnd()) }
}
