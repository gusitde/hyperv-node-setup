# Chapter 2 on the first page. The first page of the wizard has two chapters: chapter 1 is everything it always
# showed, under the numbers and letters it always had; chapter 2 (the new cluster) is the folder AzureLocalCluster
# next to the folder HyperVNode. Its entries have the numbers 20 and up. This file reads their lines for the page
# and starts one of them. A kit without that folder shows the first page as it always was.

$script:ChapterOneHeading = 'Chapter 1 - The loaner: prepare it, scan the workloads, move the first workloads'
$script:ChapterTwoHeading = 'Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over'

# The folder of chapter 2: AzureLocalCluster, next to the folder HyperVNode.
function Get-ChapterTwoFolder {
    return (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'AzureLocalCluster')
}

# The numbers of the entries of chapter 2. The first page and chapter 2's own page both go by this one list, so
# they can never offer different entries.
$script:ChapterTwoKeys = @(20..30)

# The line of one entry of chapter 2, read from its data file. A file that cannot be read, or that is not the file
# of that entry, gives a line that says so: a page is shown whatever the state of one file is, and choosing that
# entry then ends with one sentence (Invoke-ChapterTwoFromPage).
function Get-ChapterTwoPageLine {
    param([string]$File, [int]$Key)
    try {
        $data = Import-PowerShellDataFile -LiteralPath $File
        if ([int]$data.Key -eq $Key -and "$($data.Page)") { return "$($data.Page)" }
    }
    catch { $null = $_ }
    return "Entry $Key of chapter 2: its file cannot be read (copy the folder AzureLocalCluster from the zip again)"
}

# The entries of chapter 2 for a page, in the order of their numbers: each with its line, its number and its
# Mark: how its last run ended, from the notes of the first page (Get-PhaseMark). None when chapter 2 is not in
# the kit. Only the numbers of the list above are looked for.
function Get-ChapterTwoPageEntries {
    $steps = Join-Path (Get-ChapterTwoFolder) 'Steps'
    $state = $null
    $out = @()
    foreach ($key in $script:ChapterTwoKeys) {
        $file = Join-Path $steps "Entry$key.psd1"
        if (-not [System.IO.File]::Exists($file)) { continue }
        if ($null -eq $state) { $state = Read-PhaseState }
        $out += @{ Text = (Get-ChapterTwoPageLine -File $file -Key $key); Phase = 0; Action = 'chapter2'; Key = [int]$key
            Mark = (Get-PhaseMark -Note $state["$key"]) }
    }
    return $out
}

# How far chapter 2 is, for the line under a page: its entries that are done, those that ran and have steps that are
# a dry run in this version (some or all: such an entry is never counted as done, and its real steps did their work),
# and those that ended any other way, when there are any.
function Get-ChapterTwoStatusText {
    param([object[]]$Entries)
    $count = @{ done = 0; dry = 0; stopped = 0 }
    foreach ($e in @($Entries)) { if ($count.ContainsKey("$($e.Mark)")) { $count["$($e.Mark)"]++ } }
    $said = "$($count.done) of $(@($Entries).Count) entries done"
    if ($count.dry -gt 0) { $said += ", $($count.dry) with dry-run steps" }
    if ($count.stopped -gt 0) { $said += ", $($count.stopped) not complete" }
    return $said
}

# The part files of chapter 2, by the list in its folder (Parts.psd1), after the same look as the wizard takes at
# its own folder: a part that is missing, or a script in the folder that is not on the list, stops here with a
# plain sentence, before anything of chapter 2 runs.
function Get-ChapterTwoParts {
    $folder = Get-ChapterTwoFolder
    $list = Join-Path $folder 'Parts.psd1'
    if (-not [System.IO.File]::Exists($list)) {
        throw 'the folder AzureLocalCluster is not next to the folder HyperVNode, or its list of parts is missing. Copy the whole folder from the zip again.'
    }
    $wanted = @((Import-PowerShellDataFile -LiteralPath $list).Parts)
    $found = @([System.IO.Directory]::GetFiles($folder, '*.ps1', [System.IO.SearchOption]::AllDirectories) |
        ForEach-Object { $_.Substring($folder.Length + 1).Replace('\', '/') })
    $missing = @($wanted | Where-Object { $found -notcontains $_ })
    $added = @($found | Where-Object { $wanted -notcontains $_ })
    if ($missing.Count -gt 0 -or $added.Count -gt 0) {
        $what = @()
        if ($missing.Count -gt 0) { $what += "missing: $($missing -join ', ')" }
        if ($added.Count -gt 0) { $what += "not a part of the wizard: $($added -join ', ')" }
        throw "the folder AzureLocalCluster is not as the zip holds it ($($what -join '; ')). Copy the whole folder from the zip again. Nothing was run."
    }
    return @($wanted | ForEach-Object { Join-Path $folder $_ })
}

# Runs one entry of chapter 2 from a page, in this run: the same log, the same questions. The parts of chapter 2
# are loaded here, when an entry of it is chosen, and not at the start of the wizard: chapter 1 starts and works
# whatever the state of that folder is. A folder that is not as the zip holds it, or an entry whose data file
# cannot be read, ends here with one FAIL sentence and the exit code 1. The result of an entry that ran is noted
# for the marks of the first page, as the result of a phase is (Save-PhaseResult), when somebody could answer its
# questions: a run in a session that cannot ask says nothing about the entry. Returns the exit code of the entry.
function Invoke-ChapterTwoFromPage {
    param([int]$Key)
    try { $parts = @(Get-ChapterTwoParts) }
    catch { Write-Line 'FAIL' "Chapter 2 cannot start: $($_.Exception.Message)"; return 1 }
    foreach ($part in $parts) { . $part }
    try { $null = Get-ChapterTwoEntry -Key $Key }
    catch { Write-Line 'FAIL' "Entry $Key of chapter 2 cannot start: $($_.Exception.Message)"; return 1 }
    $couldAsk = (Test-CanAsk)
    $code = [int]@(Invoke-ChapterTwoEntry -Key $Key)[-1]
    # an entry that still has dry steps is noted as such (the page marks it ~: it has dry-run steps, and is never
    # counted as done), unless a real step of it failed (3) or read a line that is missing or was not checked (1):
    # that is noted as it ended, so the page marks the entry as not complete
    $dry = ((Test-ChapterTwoEntryDry -Key $Key) -and $code -notin @(1, 3))
    if ($couldAsk -and (Test-CanAsk)) { Save-PhaseResult -Phase $Key -Code $code -Dry:$dry }
    return $code
}
