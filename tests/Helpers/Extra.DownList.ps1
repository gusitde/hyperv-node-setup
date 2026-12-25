# The stand-ins for the list of step 17 (AzureLocalCluster/Down/List*.ps1, task 17.3) and for its last read (Down/Verify*.ps1, task 17.9),
# and for the end of the pause of step 11. Fictional names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8 in Chapter2.DryRun.Tests.ps1), which names every command with a changing verb that a part of
# chapter 2 may call. Own: the one function that changes an entry of the list, a file on this server.
$global:HVDownOwn += @('Set-DownEntry')
# The witness objects are read with the sign-in of the window: the command makes the address for that read, and changes nothing.
$global:HVDownMay['Down/ListContent.ps1'] = @('New-AzStorageContext')

# An entry of the list as task 17.3 writes it. $With: the fields that a test wants to say of it.
function global:New-HVDownEntry {
    param([string]$Key, [hashtable]$With = @{})
    $entry = [ordered]@{ key = $Key; kind = ($Key -split ':')[0]; name = (($Key -split ':', 2)[1] -split '@')[0]; where = ''; id = ''; sid = ''
        address = ''; node = ''; task = ''; says = 'left to you'; why = ''; others = @(); looked = 0; readAt = '2026-12-22T09:00:00Z'; goneAt = ''
        goneBy = '' }
    foreach ($field in $With.Keys) { $entry[$field] = $With[$field] }
    return $entry
}

# Writes the list of step 17 as its tasks write it. $Cluster: what the section cluster says on top of the name. $Nodes: 'name tag' of each
# server. $More: further sections (list, released, files ...).
function global:Set-HVDownFile {
    param([hashtable]$Cluster = @{}, [string[]]$Nodes = @('OLD-N1 ABC1231', 'OLD-N2 ABC1232', 'OLD-N3 ABC1233'), [hashtable]$More = @{})
    $head = [ordered]@{ name = 'AZL-OLD'; domain = 'corp.example'; kind = '22H2'; readAt = '2026-12-22T09:00:00Z'; by = 'CORP\admin'; node = 'OLD-N2' }
    foreach ($field in $Cluster.Keys) { $head[$field] = $Cluster[$field] }
    $rows = @($Nodes | ForEach-Object { $part = $_ -split ' '; [ordered]@{ name = $part[0]; tag = "$($part[1])"; state = 'Up'; readAt = $head.readAt } })
    $sections = [ordered]@{ cluster = $head; nodes = $rows }
    foreach ($name in $More.Keys) { $sections[$name] = $More[$name] }
    Save-ChapterTwoFile -Path (Get-GuardFilePath -Kind 'takedown') -What 'the list of the test' -Note 'written by a test' -Sections $sections
}

# The releases as task 17.6 writes them, for that file: @{ service tag = state }.
function global:New-HVDownReleases {
    param([System.Collections.IDictionary]$States)
    $all = [ordered]@{}
    $at = '2026-12-22T10:00:00Z'
    foreach ($tag in @($States.Keys | Sort-Object)) { $all[$tag] = [ordered]@{ name = "OLD-N$($tag[-1])"; state = $States[$tag]; readAt = $at } }
    return $all
}

# The bytes of the files of step 17 and of the pause, by their names: '' for one that is not there.
function global:Get-HVDownFiles {
    $all = [ordered]@{}
    foreach ($name in 'takedown.json', 'drain.json', 'newcluster.json', 'takedown.html') {
        $path = Join-Path (Get-HVFolder) "HyperV-Node.$name"
        $all[$name] = ''
        if ([System.IO.File]::Exists($path)) { $all[$name] = [System.IO.File]::ReadAllText($path) }
    }
    return $all
}
