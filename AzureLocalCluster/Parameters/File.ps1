# The parameters of the new cluster: one file next to the script, HyperV-Node.newcluster.json. Every step of chapter 2
# that asks something writes its answers into it, and every later step reads them from it. No password and no token
# is ever in it. The file names the server that wrote it: a file of another server is not taken. A file that cannot be
# read, or that another server wrote, is never taken for an empty one and never written over.

function Get-ChapterTwoParametersPath {
    return (Get-OutputPath -Name 'HyperV-Node.newcluster.json')
}

# What a file that chapter 2 writes is now: @{ State; Sections; Why }. State: none (no file), ok, broken (it is there
# and cannot be read as what this wizard writes; Why says so), other (another server wrote it; Why names that server).
# The parameters file and the record of the rights (Give/Record.ps1) are such files.
function Get-ChapterTwoFileState {
    param([string]$Path)
    $sections = [ordered]@{}
    $none = @{ State = 'none'; Sections = $sections; Why = '' }
    # another window that writes the file takes the old text away right before it puts the new one ("$Path.new") in its place:
    # look again while the one or the other is there. With neither there is no file, and nothing to wait for.
    $text = $null
    for ($look = 1; $look -le 5 -and $null -eq $text; $look++) {
        if ($look -gt 1) { Start-Sleep -Milliseconds 20 }
        try { $text = [System.IO.File]::ReadAllText($Path) } catch { $why = "$("$($_.Exception.Message)".Trim())" }
        $there = $null -ne $text -or [System.IO.File]::Exists("$Path.new") -or [System.IO.File]::Exists($Path)
        if (-not $there) { return $none }
    }
    if ($null -eq $text -and -not [System.IO.File]::Exists($Path)) { return $none }
    if ($null -eq $text) { return @{ State = 'broken'; Sections = $sections; Why = $why } }
    try { $saved = $text | ConvertFrom-Json -ErrorAction Stop }
    catch { return @{ State = 'broken'; Sections = $sections; Why = "$("$($_.Exception.Message)".Trim())" } }
    $empty = ($null -eq $saved -or $saved -isnot [pscustomobject])
    if ($empty) { return @{ State = 'broken'; Sections = $sections; Why = 'it holds nothing that the wizard wrote' } }
    if ("$($saved._computer)" -ne "$env:COMPUTERNAME") { return @{ State = 'other'; Sections = $sections; Why = "$($saved._computer)" } }
    foreach ($p in @($saved.PSObject.Properties | Where-Object { $_.Name -notlike '_*' })) { $sections[$p.Name] = $p.Value }
    return @{ State = 'ok'; Sections = $sections; Why = '' }
}

# What the parameters file is now.
function Get-ChapterTwoParametersState {
    return (Get-ChapterTwoFileState -Path (Get-ChapterTwoParametersPath))
}

# Reads the file. Returns its sections as a table (who, azure, directory ...): empty when there is no file, when it
# cannot be read, or when another server wrote it.
function Read-ChapterTwoParameters {
    return (Get-ChapterTwoParametersState).Sections
}

# Throws, with what to do, when a file of chapter 2 is there and may not be written over: it cannot be read, or
# another server wrote it. $What names the file in the sentence ('the parameters file').
function Assert-ChapterTwoFileWritable {
    param([string]$Path, [string]$What)
    $now = Get-ChapterTwoFileState -Path $Path
    $do = "It is never written over: move it away, or put a good copy in its place, then choose the step again."
    if ($now.State -eq 'broken') { throw "$What $Path cannot be read ($($now.Why)). $do" }
    if ($now.State -eq 'other') { throw "$What $Path was written by another server ($($now.Why)). $do" }
}

# The same for the parameters file. A task that will write the file asks this before its first question.
function Assert-ChapterTwoParametersWritable {
    Assert-ChapterTwoFileWritable -Path (Get-ChapterTwoParametersPath) -What 'the parameters file'
}

# Writes sections into a file of chapter 2: a section that is given replaces the one of that name, every other section
# stays. The new text is written next to the file first and then put in its place, so that a write that breaks off
# leaves the file as it was. Throws when the file may not be written over, or cannot be written. $Note: the first
# line of the file, which says what it is.
function Save-ChapterTwoFile {
    param([string]$Path, [string]$What, [string]$Note, [System.Collections.IDictionary]$Sections)
    Assert-ChapterTwoFileWritable -Path $Path -What $What
    $all = (Get-ChapterTwoFileState -Path $Path).Sections
    foreach ($name in @($Sections.Keys)) { $all[$name] = $Sections[$name] }
    $out = [ordered]@{ _note = $Note }
    $out['_computer'] = "$env:COMPUTERNAME"
    $out['_written'] = (Get-TimeStamp)
    foreach ($name in @($all.Keys)) { $out[$name] = $all[$name] }
    [System.IO.File]::WriteAllText("$Path.new", (ConvertTo-Json -InputObject $out -Depth 6), (New-Object System.Text.UTF8Encoding($true)))
    Move-Item -LiteralPath "$Path.new" -Destination $Path -Force -ErrorAction Stop
}

# Writes sections into the parameters file: an answer that is not kept is not taken as given.
function Save-ChapterTwoParameters {
    param([System.Collections.IDictionary]$Sections)
    $note = 'The parameters of the new cluster, as chapter 2 of Setup-HyperVNode asked them. No password is in this file.'
    Save-ChapterTwoFile -Path (Get-ChapterTwoParametersPath) -What 'the parameters file' -Note $note -Sections $Sections
}
