# The last look at the list of step 17 (task 17.9): every thing on it is read once more, and the list notes what is gone. A thing that is still
# shown is read up to four times, for Azure and the directory can go on showing what was removed a moment ago. "Gone" needs its proof
# (Down/ListThere.ps1); everything else is still there, or was not checked.

# How often a thing that is still shown is read, and how many seconds lie between two reads.
$script:DownVerifyRounds = 4
$script:DownVerifySeconds = 5

# An entry with how it stands, for the page: the entry with the fields State ('there', 'gone', 'not checked') and Doubt (why it was not checked).
# $Now: the answer of Get-DownEntryState; without it the entry was read just now by task 17.3, and stands as that read left it.
function ConvertTo-DownVerifyEntry {
    param($Entry, $Now)
    $one = ConvertTo-DownEntry -From $Entry
    if (-not $Now) {
        $Now = @{ State = 'there'; Why = '' }
        if ($one.says -eq 'not checked') { $Now = @{ State = 'not checked'; Why = $one.why } }
        if ($one.goneAt) { $Now.State = 'gone' }
    }
    $one.State = "$($Now.State)"
    $one.Doubt = "$($Now.Why)"
    return $one
}

# True when an entry is read in Azure.
function Test-DownVerifyInAzure {
    param($Entry)
    return ($Entry.kind -notin 'account', 'dns' -and "$($Entry.id)" -notlike '\\*')
}

# Why nothing can be read in Azure now, or ''. This window signs in only when the list holds something in Azure.
function Get-DownVerifyAzureWhy {
    param([object[]]$Entries)
    if (@($Entries | Where-Object { Test-DownVerifyInAzure -Entry $_ }).Count -eq 0) { return '' }
    try { $null = Open-FormAzure -Place (Get-FormPlace); return '' }
    catch { return "this window is not signed in to Azure ($(Get-GuardProblem -Problem $_))" }
}

# Every entry as it stands now (ConvertTo-DownVerifyEntry), read up to four times. What nobody is expected to remove is read once.
function Get-DownVerifyRead {
    param([object[]]$Entries)
    if (@($Entries).Count -eq 0) { return }
    $why = Get-DownVerifyAzureWhy -Entries $Entries
    $all = @($Entries | ForEach-Object { ConvertTo-DownVerifyEntry -Entry $_ -Now (Get-DownVerifyState -Entry $_ -AzureWhy $why) })
    foreach ($round in 2..$script:DownVerifyRounds) {
        $open = @(0..($all.Count - 1) | Where-Object { $all[$_].State -eq 'there' -and ($all[$_].goneAt -or $all[$_].says -in 'remove', 'left to you') })
        if ($open.Count -eq 0) { break }
        if ($round -eq 2) { Write-Line 'INFO' "$($open.Count) thing(s) are still shown: they are read up to three times more" }
        Start-Sleep -Seconds $script:DownVerifySeconds
        foreach ($i in $open) { $all[$i] = ConvertTo-DownVerifyEntry -Entry $all[$i] -Now (Get-DownVerifyState -Entry $all[$i] -AzureWhy $why) }
    }
    return $all
}

# How one entry stands now: @{ State; Why }.
function Get-DownVerifyState {
    param($Entry, [string]$AzureWhy)
    if ($AzureWhy -and (Test-DownVerifyInAzure -Entry $Entry)) { return @{ State = 'not checked'; Why = $AzureWhy } }
    return (Get-DownEntryState -Entry $Entry)
}

# Notes in the list what this read changed, and returns the entries as they stand then. A thing that is gone without a note: a person removed it, or
# a task did and it was still shown at that time; the note says when it was found gone. A thing that was noted as gone and is there again
# was made anew, or its delete did not end: no task removes it any more, for it can belong to somebody else by now.
function Save-DownVerifyNotes {
    param([object[]]$Entries)
    $now = Get-ChapterTwoDrainNow
    foreach ($one in @($Entries)) {
        $change = $null
        if ($one.State -eq 'gone' -and -not $one.goneAt) { $change = @{ goneAt = $now; goneBy = 'no task noted it' } }
        if ($one.State -eq 'there' -and $one.goneAt) {
            $was = "it was gone on $(Get-DownVerifyTime -Text $one.goneAt) ($($one.goneBy)), and is there again"
            $change = @{ goneAt = ''; goneBy = ''; task = ''; says = 'do not delete'; why = "${was}: something made it anew, or its delete did not end" }
        }
        if ($change) {
            Set-DownEntry -Key $one.key -Change $change
            foreach ($field in @($change.Keys)) { $one[$field] = $change[$field] }
        }
        $one
    }
}

# A time of the list as a person reads it: 2026-12-23 09:00 UTC.
function Get-DownVerifyTime {
    param([string]$Text)
    if ($Text -notmatch '\A(\d{4}-\d\d-\d\d)T(\d\d:\d\d)') { return $Text }
    return "$($Matches[1]) $($Matches[2]) UTC"
}
