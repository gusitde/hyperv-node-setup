# The parameters of the new cluster: one file next to the script, HyperV-Node.newcluster.json. Every entry of chapter 2
# that asks something writes its answers into it, and every later entry reads them from it. No password and no token
# is ever in it. The file names the server that wrote it: a file of another server is not taken.

function Get-ChapterTwoParametersPath {
    return (Get-OutputPath -Name 'HyperV-Node.newcluster.json')
}

# Reads the file. Returns its sections as a table (who, azure, directory ...), empty when there is no file, when it
# cannot be read, or when another server wrote it.
function Read-ChapterTwoParameters {
    $sections = [ordered]@{}
    $path = Get-ChapterTwoParametersPath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $sections }
    try { $saved = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { return $sections }
    if ("$($saved._computer)" -ne "$env:COMPUTERNAME") { return $sections }
    foreach ($p in @($saved.PSObject.Properties | Where-Object { $_.Name -notlike '_*' })) { $sections[$p.Name] = $p.Value }
    return $sections
}

# Writes sections into the file: a section that is given replaces the one of that name, every other section stays.
# Throws when the file cannot be written: an answer that is not kept is not taken as given.
function Save-ChapterTwoParameters {
    param([System.Collections.IDictionary]$Sections)
    $all = Read-ChapterTwoParameters
    foreach ($name in @($Sections.Keys)) { $all[$name] = $Sections[$name] }
    $out = [ordered]@{ _note = 'The parameters of the new cluster, as chapter 2 of Setup-HyperVNode asked them. No password is in this file.' }
    $out['_computer'] = "$env:COMPUTERNAME"
    $out['_written'] = (Get-TimeStamp)
    foreach ($name in @($all.Keys)) { $out[$name] = $all[$name] }
    ConvertTo-Json -InputObject $out -Depth 6 | Set-Content -LiteralPath (Get-ChapterTwoParametersPath) -Encoding UTF8 -ErrorAction Stop
}
