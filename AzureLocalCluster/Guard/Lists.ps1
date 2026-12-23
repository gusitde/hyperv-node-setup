# Two files next to the script that say what became of a server, for the guard (Guard/Guard.ps1). HyperV-Node.takedown.json is the
# list of step 17: the old cluster with its nodes, and which of them are released to be erased. HyperV-Node.join.json is the record of
# step 18: which servers joined the new cluster, or began to. Both name a server by its service tag. A file that is there and cannot
# be read, or that another server wrote, is never taken for an empty one: it throws, and no server is taken then.

$script:GuardFiles = @{
    takedown = @{ What = 'the list of step 17'
        Note = 'The old cluster, as step 17 of Setup-HyperVNode read it, and which of its servers are released to be erased. No password is in it.' }
    join = @{ What = 'the record of step 18'
        Note = 'The servers that joined the new cluster, or began to, as step 18 of Setup-HyperVNode wrote them. No password is in it.' }
}

function Get-GuardFilePath {
    param([string]$Kind)
    return (Get-OutputPath -Name "HyperV-Node.$Kind.json")
}

# The sections of one of the two files; empty when it is not there.
function Read-GuardFile {
    param([string]$Kind)
    $path = Get-GuardFilePath -Kind $Kind
    $state = Get-ChapterTwoFileState -Path $path
    Assert-ChapterTwoFileWritable -Path $path -What $script:GuardFiles[$Kind].What -Now $state
    return $state.Sections
}

# The states of a release, in their order. It works once: a server that is cleared is no old server any more.
$script:GuardStates = @('released', 'install begun', 'cleared')

# The release of the server with that service tag: @{ Name; State; ReadAt }, or $null when step 17 has not released it. Name: its name in
# the old cluster. ReadAt: when it was last read without a VM.
function Get-GuardRelease {
    param([string]$Tag)
    $entry = (Read-GuardFile -Kind 'takedown')['released'].$Tag
    if (-not $entry) { return $null }
    $odd = "the list of step 17 says '$($entry.state)' of $($entry.name), and this wizard never writes that"
    if ($script:GuardStates -notcontains "$($entry.state)") { throw $odd }
    return @{ Name = "$($entry.name)"; State = "$($entry.state)"; ReadAt = (ConvertTo-DrainTime $entry.readAt) }
}

# Writes into the release of a server what happened to it: a later state (never an earlier one), or with -Read that it was read without
# a VM just now. Without a release it writes nothing. Throws when the file does not say it afterwards.
function Set-GuardRelease {
    param([string]$Tag, [string]$State, [switch]$Read)
    $path = Get-GuardFilePath -Kind 'takedown'
    Invoke-ChapterTwoAlone -Path $path {
        $file = Read-GuardFile -Kind 'takedown'
        $entry = $file['released'].$Tag
        if (-not $entry) { return }
        $now = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
        $later = $script:GuardStates.IndexOf($State) -gt $script:GuardStates.IndexOf("$($entry.state)")
        if ($later) { $entry.state = $State; $entry | Add-Member -NotePropertyName ("$State" -replace ' ', '') -NotePropertyValue $now -Force }
        if ($Read) { $entry | Add-Member -NotePropertyName 'readAt' -NotePropertyValue $now -Force }
        if (-not $later -and -not $Read) { return }
        $with = @{ Path = $path; What = $script:GuardFiles.takedown.What; Note = $script:GuardFiles.takedown.Note }
        Save-ChapterTwoFile @with -Sections ([ordered]@{ released = $file['released'] })
        $back = Get-GuardRelease -Tag $Tag
        if ($later -and $back.State -ne $State) { throw "the list of step 17 does not say '$State' of $($back.Name) after it was written" }
    }
}

# Rule 2: a server that the record of step 18 names as joined, or as a join that was begun and has not ended, is refused: it is a node of
# the new cluster, or half of one.
function Get-GuardJoinStop {
    param($Ask)
    $entry = (Read-GuardFile -Kind 'join')['joins']."$($Ask.Tag)"
    if ("$($entry.state)" -notin 'started', 'done') { return '' }
    $said = "the join of $($Ask.Who) to the cluster $($entry.cluster) was begun and has not ended"
    if ("$($entry.state)" -eq 'done') { $said = "$($Ask.Who) has joined the cluster $($entry.cluster)" }
    return "$said (the record of step 18). The repair of a node is work with Microsoft Support"
}
