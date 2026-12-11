# The console check list (no desktop): marking with the keyboard.

function Test-CanReadKey {
    try { $null = [Console]::KeyAvailable; return $true } catch { return $false }
}

function Read-Key {
    return [Console]::ReadKey($true)
}

# The key that marks port number N: 1-9, then a-z.
function Get-PortKey {
    param([int]$Number)
    if ($Number -le 9) { return "$Number" }
    return [string][char](96 + $Number - 9)
}

# Writes the list with a box per line (marked or not) and the line that says what the keys do. A
# line holds names that Windows gave (a disk, a port): it is shown cleaned (ConvertTo-ShownText).
function Write-MarkList {
    param([string[]]$Lines, [string[]]$Keys, $Marked, [int]$Max)
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $box = '[ ]'
        if ($Marked -contains $i) { $box = '[x]' }
        Write-Host ('  {0} {1}  {2}' -f $box, $Keys[$i], (ConvertTo-ShownText "$($Lines[$i])"))
    }
    Write-Host "  Press a line's key to mark or unmark it (at most $Max), Enter to take the marked lines, Esc to cancel."
}

# The same list in the console: each line has a key (1-9, then a-z); the key marks or unmarks it,
# Enter takes the marked lines, Esc cancels. Returns @{ Indexes; Cancelled; Shown }.
function Show-MarkList {
    param([string[]]$Lines, [string[]]$Keys, [int]$Max)
    if (@($Lines).Count -gt 35 -or @($Keys).Count -ne @($Lines).Count -or -not (Test-CanReadKey)) {
        return @{ Indexes = @(); Cancelled = $false; Shown = $false }
    }
    $marked = New-Object System.Collections.ArrayList
    Write-DetailLog -Kind 'ASK' -Text ("Mark at most $Max of these lines (console list):`n" + (@($Lines) -join "`n"))
    while ($true) {
        Write-MarkList -Lines $Lines -Keys $Keys -Marked $marked -Max $Max
        $k = Read-Key
        if ("$($k.Key)" -eq 'Escape') { return (Write-DetailMarked -Lines $Lines -Answer @{ Indexes = @(); Cancelled = $true; Shown = $true }) }
        if ("$($k.Key)" -eq 'Enter') {
            $taken = @{ Indexes = @($marked | Sort-Object); Cancelled = $false; Shown = $true }
            if ($marked.Count -ge 1) { return (Write-DetailMarked -Lines $Lines -Answer $taken) }
            Write-Line 'WARN' 'Mark at least one line.'
            continue
        }
        $i = [array]::IndexOf([string[]]$Keys, "$($k.KeyChar)".ToLowerInvariant())
        if ($i -ge 0) {
            if ($marked -contains $i) { $marked.Remove($i) }
            elseif ($Max -eq 1) { $marked.Clear(); $null = $marked.Add($i) }
            elseif ($marked.Count -ge $Max) { Write-Line 'WARN' "At most $Max can be marked: unmark one first." }
            else { $null = $marked.Add($i) }
        }
    }
}
