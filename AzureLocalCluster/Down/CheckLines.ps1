# The twelve lines of task 17.1: what must hold before the old cluster is given up. T-1 to T-9 end the step when they are not OK: something is
# still needed there, or nobody can say that it is not. T-10 holds back the release alone, T-11 and T-12 every task that takes the old
# cluster apart. A line says MISSING when something was read and is not as it must be, and NOT CHECKED when a part of it was not read.

$script:DownCheckTexts = [ordered]@{ 'T-1' = 'The kind of the old cluster is known'
    'T-2' = 'Every server of it was read, or its silence is explained'
    'T-3' = 'No VM of yours is on an old server'
    'T-4' = 'No role is left that is no part of the cluster itself'
    'T-5' = 'Every VM that any list names was found'
    'T-6' = 'No move of a VM is open'
    'T-7' = 'No VM uses a file of the old cluster'
    'T-8' = 'No other computer has a file or a session open there'
    'T-9' = 'The scan is older than the first move, and holds every server'
    'T-10' = 'No VM of the system itself is left there'
    'T-11' = 'The new cluster can take a server now'
    'T-12' = 'The image file of the version that the new cluster runs is known here' }

# The lines that do not end the step when they are open.
$script:DownCheckGaps = @('T-10', 'T-11', 'T-12')

# One line. $Wrong: what was read and is not as it must be. $Open: what could not be read. Both are sentences, and none of them makes the
# line OK with what it says then ($Good). Both are shown, so that nobody mends the one and misses the other.
function Get-DownCheckLine {
    param([string]$Id, [string[]]$Wrong = @(), [string[]]$Open = @(), [string]$Good = '', [string]$Do = '')
    $bad = @($Wrong | Where-Object { $_ })
    $dark = @($Open | Where-Object { $_ })
    if ($bad.Count + $dark.Count -eq 0) { return (New-ChapterTwoLine -Id $Id -Text $script:DownCheckTexts[$Id] -Result 'OK' -Found $Good) }
    $result = 'NOT CHECKED'
    if ($bad.Count -gt 0) { $result = 'MISSING' }
    return (New-ChapterTwoLine -Id $Id -Text $script:DownCheckTexts[$Id] -Result $result -Found (($bad + $dark) -join '; ') -Do $Do)
}

# All twelve lines as not checked, for one reason.
function Get-DownCheckUnread {
    param([string]$Why)
    foreach ($id in @($script:DownCheckTexts.Keys)) { Get-DownCheckLine -Id $id -Open $Why -Do 'Choose step 17 again: task 17.1 reads all of it.' }
}

# Shows the lines: the table of their results, then what was read for each, and for a line that is not OK what to do. A path can be longer
# than a line of the console: it is cut there, and never left out.
function Write-DownCheckLines {
    param([object[]]$Lines)
    Write-Table @($Lines | Select-Object Id, Requirement, Result)
    $words = @{ OK = 'OK'; MISSING = 'FAIL'; 'NOT CHECKED' = 'WARN' }
    foreach ($line in @($Lines)) {
        $text = "$($line.Id) $("$($line.Found)".TrimEnd('.'))."
        if ($line.Result -ne 'OK') { $text = "$($line.Id) $($line.Result): $("$($line.Found)".TrimEnd('.')). $($line.Do)".TrimEnd() }
        Write-ChapterTwoWrapped -Status $words["$($line.Result)"] -Text $text
    }
}
