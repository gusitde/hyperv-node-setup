# The lines of the requirements that step 7 reads. A requirement is one line with one of three results: OK (it was
# read and it is there), MISSING (it was read and it is not there), NOT CHECKED (it could not be read). NOT CHECKED is
# never taken for an OK. A line that is not OK says what gives it, and who can.

# One line. $Found: what was read, in a few words. $Do: what gives it, when the result is not OK.
function New-ChapterTwoLine {
    param([string]$Id, [string]$Text, [string]$Result, [string]$Found, [string]$Do = '')
    return [pscustomobject]@{ Id = $Id; Requirement = $Text; Result = $Result; Found = $Found; Do = $Do }
}

# A line that could not be read, from what stopped the read: the first line of its message.
function New-ChapterTwoLineUnread {
    param([string]$Id, [string]$Text, $Problem)
    $why = (("$($Problem.Exception.Message)" -split "`r?`n")[0]).Trim()
    return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'NOT CHECKED' -Found "it could not be read: $why" -Do 'Read it again; if it stays so, send the log.')
}

# How many characters such a line takes: $Width, or less in a window that is narrower than the 100 characters that the texts are made for.
# The window would break a longer line once more. Without a window (a file, another program) it is $Width.
function Get-ChapterTwoRoom {
    param([int]$Width)
    $window = Get-ConsoleWidth
    if ($window -lt 1 -or $window -ge 100) { return $Width }
    return ($Width - 100 + $window)
}

# A text as lines of at most $Width characters, broken at its spaces: no line of the console breaks in a word.
function Split-ChapterTwoText {
    param([string]$Text, [int]$Width = 92)
    $room = Get-ChapterTwoRoom -Width $Width
    $lines = @()
    $line = ''
    foreach ($word in @("$Text" -split ' ' | Where-Object { $_ -ne '' })) {
        if ($line -and ($line.Length + 1 + $word.Length) -gt $room) { $lines += $line; $line = '' }
        if ($line) { $line += ' ' }
        $line += $word
    }
    if ($line) { $lines += $line }
    return $lines
}

# The time now in UTC, as the lines of a watch show it: 20:31Z.
function Get-ChapterTwoClock {
    return ([DateTime]::UtcNow.ToString('HH:mm') + 'Z')
}

# One text on the console as lines of at most 92 characters, broken at its spaces: the first with its status word,
# the others below it. A word longer than a line is cut into pieces of a line: no line of the console is longer than
# 104 characters, whatever another program wrote.
function Write-ChapterTwoWrapped {
    param([string]$Status, [string]$Text)
    $room = Get-ChapterTwoRoom -Width 92
    $cut = { param($p) for ($i = 0; $i -lt $p.Length; $i += $room) { $p.Substring($i, [math]::Min($room, $p.Length - $i)) } }
    $parts = @(Split-ChapterTwoText -Text $Text -Width 92 | ForEach-Object { & $cut "$_" })
    if ($parts.Count -eq 0) { return }
    Write-Line $Status $parts[0]
    foreach ($more in @($parts | Select-Object -Skip 1)) { Write-Line '' $more }
}

# Shows the lines: a short table (the line, its result), then every line with what was read, and for a line that is
# not OK what gives it. Long texts are broken at their spaces. What was read is shown as it is: a name of the
# customer may stand at its start, so no letter of it is changed. $Warn: the lines whose MISSING stops nothing, by
# their ids: they are shown as a warning.
function Write-ChapterTwoLines {
    param([object[]]$Lines, [string[]]$Warn = @())
    Write-Table @($Lines | Select-Object Id, Requirement, Result)
    foreach ($line in @($Lines)) {
        $level = 'OK'
        if ($line.Result -eq 'MISSING') { $level = 'FAIL' }
        if ($line.Result -eq 'NOT CHECKED' -or ($level -eq 'FAIL' -and $Warn -contains $line.Id)) { $level = 'WARN' }
        $found = "$($line.Found)".TrimEnd('.') + '.'
        $text = "$($line.Id) $found"
        if ($line.Result -ne 'OK') { $text = "$($line.Id) $($line.Result): $found $($line.Do)".TrimEnd() }
        $parts = @(Split-ChapterTwoText -Text $text)
        Write-Line $level $parts[0]
        foreach ($more in @($parts | Select-Object -Skip 1)) { Write-Line '' $more }
    }
}

# The count of the lines as one sentence: how many are OK, and which are not, by their ids.
function Get-ChapterTwoLinesText {
    param([object[]]$Lines)
    $ok = @($Lines | Where-Object { $_.Result -eq 'OK' }).Count
    $text = "$ok of $($Lines.Count) lines are OK"
    foreach ($kind in 'MISSING', 'NOT CHECKED') {
        $ids = @($Lines | Where-Object { $_.Result -eq $kind } | ForEach-Object { $_.Id })
        if ($ids.Count -gt 0) { $text += "; ${kind}: $($ids -join ', ')" }
    }
    return $text
}
