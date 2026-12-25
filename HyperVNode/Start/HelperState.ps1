# What the first page knows about its helpers: when each one was last used, and how that ended. It is kept next to the script in a file of
# its own (HyperV-Node.helpers.json). A helper that was used says so in its line of the page, in the column of the steps and with their
# marks; one that was never used says what it is for. Like the notes of the steps it is a note for the operator, not a proof.

# How a helper ended, by its exit code. 11: the folder holds the new version (U), or the files of the earlier install (I).
$script:HelperResultWords = @{ 0 = 'done'; 1 = 'not complete'; 2 = 'stopped by you'; 3 = 'a task failed'; 10 = 'waits for the restart of Windows'
    11 = 'done' }

# Whether the helper that runs has done nothing yet that is a use of it: its page was opened and left again (D, F), or no zip or folder
# was named, or the answer was no (U, I). The note of its last use then stays. These helpers say it themselves, first of all, and D and
# F take it back when a task of theirs begins (Set-HelperTask). A run that failed is noted in every case.
$script:HelperIdle = $false

# How many tasks the pages of the helpers D and F have begun in this run of the wizard (Get-HelperPageCode).
$script:HelperTasks = 0

function Set-HelperIdle {
    param([bool]$Idle = $true)
    $script:HelperIdle = $Idle
}

# A task of a helper's page begins: this run of the helper is a use of it, and how the task ends counts.
function Set-HelperTask {
    $script:HelperIdle = $false
    $script:HelperTasks++
}

# The exit code of a page with several entries (D, F) after one more of them ended with $Now. $Was: the code so far; $Had: how many tasks
# had begun before that entry. An entry that was only looked at (no task began, and nothing failed) changes nothing of what was done.
function Get-HelperPageCode {
    param([int]$Was, [int]$Had, [int]$Now)
    if ($script:HelperTasks -gt $Had -or @(0, 2) -notcontains $Now) { return $Now }
    return $Was
}

function Get-HelperStatePath {
    return (Get-OutputPath -Name 'HyperV-Node.helpers.json')
}

# True when the pages of this folder are of the version that runs. An update replaces them last: one that broke off leaves the old ones.
function Test-HelperPagesNew {
    param([string]$Root)
    $reader = [System.IO.StreamReader]::new([System.IO.Path]::Combine($Root, 'GUIDE.html'))
    try { $head = [char[]]::new(16384); $count = $reader.ReadBlock($head, 0, $head.Length) } finally { $reader.Dispose() }
    return ([string]::new($head, 0, $count)).Contains("$($script:ScriptVersion)")
}

# When this folder was updated to the version that runs, as a note for helper U, or $null. A version before 2.8.0 did that update and kept
# no notes of helpers; the copy that every update leaves next to the folder says it by its name: <folder>.before-<version>-<date-time>.
# The copy is made first of all, so the pages of the folder have to be new too.
function Get-HelperUpdateNote {
    $root = "$(Get-ScriptFolder)".TrimEnd('\')
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    try {
        $like = "$([System.IO.Path]::GetFileName($root)).before-$($script:ScriptVersion)-*"
        $copy = "$(@([System.IO.Directory]::GetDirectories([System.IO.Path]::GetDirectoryName($root), $like) | Sort-Object) | Select-Object -Last 1)"
        if (-not $copy -or -not (Test-HelperPagesNew -Root $root)) { return $null }
        $when = [datetime]::ParseExact($copy.Substring($copy.Length - 15), 'yyyyMMdd-HHmmss', $culture)
        return [pscustomobject]@{ code = 11; at = $when.ToString('yyyy-MM-dd HH:mm \U\T\Czzz', $culture) }
    }
    catch { return $null }
}

# Reads the notes, as a table by the letter of the helper. It is empty when there is no file, when it cannot be read, or when another
# server wrote it. Helper U has a note without the file too, when the folder was updated to this version (Get-HelperUpdateNote).
function Read-HelperState {
    $state = @{}
    $saved = $null
    $path = Get-HelperStatePath
    if ([System.IO.File]::Exists($path)) {
        try { $saved = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop } catch { $saved = $null }
    }
    if ("$($saved._computer)" -eq "$env:COMPUTERNAME") {
        foreach ($p in @($saved.PSObject.Properties | Where-Object { $_.Name -match '\A[A-Z]\z' -and "$($_.Value.code)" -match '\A\d{1,4}\z' })) {
            $state[$p.Name] = $p.Value
        }
    }
    if (-not $state['U']) { $update = Get-HelperUpdateNote; if ($update) { $state['U'] = $update } }
    return $state
}

# Notes how a helper ended ($Key: its letter). A note that cannot be written is left out: the page then says what it said before.
function Save-HelperResult {
    param([string]$Key, [int]$Code)
    if (-not $Key) { return }
    $state = Read-HelperState
    $state[$Key] = [pscustomobject][ordered]@{ code = $Code; at = (Get-TimeStamp) }
    $out = [ordered]@{ _note = 'When each helper was last used and how that ended, as the first page of Setup-HyperVNode shows it.' }
    $out['_computer'] = "$env:COMPUTERNAME"
    foreach ($one in @($state.Keys | Sort-Object)) { $out[$one] = $state[$one] }
    try { ConvertTo-Json -InputObject $out -Depth 3 | Set-Content -LiteralPath (Get-HelperStatePath) -Encoding UTF8 -ErrorAction Stop }
    catch { $null = $_ }
}

# The line of a helper that was used: its short name, how that ended and when, in the column of the steps. A helper that only checks
# ($Helper.Checks: R and T) did its work also when it found something: its line then says that not all is OK.
function Get-HelperUsedLine {
    param($Helper, $Note)
    $word = $script:HelperResultWords[[int]$Note.code]
    if ($Helper.Checks -and [int]$Note.code -eq 1) { $word = 'not all OK' }
    if (-not $word) { $word = "ended with code $($Note.code)" }
    return ('{0,-36} {1}' -f $Helper.Short, "$word (last run $($Note.at))")
}

# The mark of a helper on the first page: done (it did its work, and found nothing that is not OK), stopped (it ended any other way), or
# '' when it was never used.
function Get-HelperMark {
    param($Note)
    if (-not $Note) { return '' }
    if (@(0, 11) -contains [int]$Note.code) { return 'done' }
    return 'stopped'
}

# Runs a helper of the first page and notes how it ended, before anything else: after an update or an import the wizard ends. No note is
# written for a run that did nothing (Set-HelperIdle), nor for one that nobody could answer to its end. Returns its exit code.
function Invoke-FirstPageHelper {
    param($Entry, $Cfg)
    $couldAsk = (Test-CanAsk)
    $script:HelperIdle = $false
    try { $code = [int]@(Invoke-HelperAction -Action "$($Entry.Action)" -Cfg $Cfg)[-1] }
    catch { Save-HelperResult -Key "$($Entry.Key)" -Code 3; throw }
    if ($script:HelperIdle -and @(0, 2) -contains $code) { return $code }
    if ($couldAsk -and (Test-CanAsk)) { Save-HelperResult -Key "$($Entry.Key)" -Code $code }
    return $code
}
