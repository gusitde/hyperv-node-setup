# The parameters of the new cluster: one file next to the script, HyperV-Node.newcluster.json. Every entry of chapter 2
# that asks something writes its answers into it, and every later entry reads them from it. No password and no token
# is ever in it. The file names the server that wrote it: a file of another server is not taken. A file that cannot be
# read, or that another server wrote, is never taken for an empty one and never written over.

function Get-ChapterTwoParametersPath {
    return (Get-OutputPath -Name 'HyperV-Node.newcluster.json')
}

# What the file is now: @{ State; Sections; Why }. State: none (no file), ok, broken (it is there and cannot be read
# as what this wizard writes; Why says so), other (another server wrote it; Why names that server).
function Get-ChapterTwoParametersState {
    $path = Get-ChapterTwoParametersPath
    $sections = [ordered]@{}
    if (-not [System.IO.File]::Exists($path)) { return @{ State = 'none'; Sections = $sections; Why = '' } }
    try { $saved = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop }
    catch { return @{ State = 'broken'; Sections = $sections; Why = "$("$($_.Exception.Message)".Trim())" } }
    if ($null -eq $saved -or $saved -isnot [pscustomobject]) { return @{ State = 'broken'; Sections = $sections; Why = 'it holds no parameters' } }
    if ("$($saved._computer)" -ne "$env:COMPUTERNAME") { return @{ State = 'other'; Sections = $sections; Why = "$($saved._computer)" } }
    foreach ($p in @($saved.PSObject.Properties | Where-Object { $_.Name -notlike '_*' })) { $sections[$p.Name] = $p.Value }
    return @{ State = 'ok'; Sections = $sections; Why = '' }
}

# Reads the file. Returns its sections as a table (who, azure, directory ...): empty when there is no file, when it
# cannot be read, or when another server wrote it.
function Read-ChapterTwoParameters {
    return (Get-ChapterTwoParametersState).Sections
}

# Throws, with what to do, when the file is there and may not be written over: it cannot be read, or another server
# wrote it. A step that will write the file asks this before its first question.
function Assert-ChapterTwoParametersWritable {
    $now = Get-ChapterTwoParametersState
    $path = Get-ChapterTwoParametersPath
    $do = "It is never written over: move it away, or put a good copy in its place, then choose the entry again."
    if ($now.State -eq 'broken') { throw "the parameters file $path cannot be read ($($now.Why)). $do" }
    if ($now.State -eq 'other') { throw "the parameters file $path was written by another server ($($now.Why)). $do" }
}

# Writes sections into the file: a section that is given replaces the one of that name, every other section stays.
# The new text is written next to the file first and then put in its place, so that a write that breaks off leaves
# the file as it was. Throws when the file may not be written over, or cannot be written: an answer that is not kept
# is not taken as given.
function Save-ChapterTwoParameters {
    param([System.Collections.IDictionary]$Sections)
    Assert-ChapterTwoParametersWritable
    $all = Read-ChapterTwoParameters
    foreach ($name in @($Sections.Keys)) { $all[$name] = $Sections[$name] }
    $out = [ordered]@{ _note = 'The parameters of the new cluster, as chapter 2 of Setup-HyperVNode asked them. No password is in this file.' }
    $out['_computer'] = "$env:COMPUTERNAME"
    $out['_written'] = (Get-TimeStamp)
    foreach ($name in @($all.Keys)) { $out[$name] = $all[$name] }
    $path = Get-ChapterTwoParametersPath
    [System.IO.File]::WriteAllText("$path.new", (ConvertTo-Json -InputObject $out -Depth 6), (New-Object System.Text.UTF8Encoding($true)))
    Move-Item -LiteralPath "$path.new" -Destination $path -Force -ErrorAction Stop
}
