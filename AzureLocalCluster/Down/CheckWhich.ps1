# Task 17.1: which cluster is the old one and which the new one, and through which server each is read. The new one is the one of the
# parameters file. The old one is asked: the cluster that the wizard knows stands first. Neither is ever taken from a name alone: the
# server through which it is read must say that it is a server of that cluster.

# The name of the new cluster, from the parameters file: the one that is noted as formed, else the planned one. Throws when the file cannot
# be used or names none: nothing shows then where the VMs of the old cluster went.
function Get-DownCheckNewName {
    param($Files)
    if ($Files.Why) { throw "$($Files.Why). It names the new cluster, so nothing was read" }
    $name = Get-CatchUpShort "$($Files.Sections.formed.cluster)"
    if (-not $name) { $name = Get-CatchUpShort "$($Files.Sections.cluster.name)" }
    if ($name) { return $name }
    throw 'the parameters file names no new cluster. When it is there already, the letter C on the first page reads it and writes it down'
}

# Which cluster is the old one: asked, with the cluster on top that the files of this wizard know as the old one (Get-CatchUpOldNames): the
# latest record of step 11 whose server was not given back, the parameters file, the list of step 17, an ended pause, the moves of step 16.
# The new cluster is not in the list, and throws when its name is typed.
function Read-DownCheckOldChoice {
    param($Files, [string]$New)
    $own = @{ Pauses = @(Get-CatchUpPauses -Drains $Files.Drains); Drains = $Files.Drains; Sections = $Files.Sections; Across = $Files.Across
        Listed = (Get-CatchUpListed) }
    $known = Select-CatchUpOld -Names @(Get-CatchUpOldNames -Own $own -Cfg $null) -New $New
    $asked = @{ Question = 'Which cluster is the old one, the one that is given up?'; Ask = 'The name of the old cluster'; First = "$($known.Name)" }
    $choice = Read-ClusterChoice @asked -Without @($New)
    if ((Get-CatchUpShort "$($choice.Name)") -eq $New) { throw "$New is the new cluster, and the old one is asked here. Nothing was read of it" }
    return $choice
}

# A server of a cluster that answers and names that cluster, or '': the first of $Names. The names of $Taken are passed over.
function Find-DownCheckDoor {
    param([string]$Cluster, [string[]]$Names, [string[]]$Taken = @())
    $guesses = @($Names | Where-Object { "$_" -and $Taken -notcontains (Get-CatchUpShort "$_") })
    if (-not $Cluster -or $guesses.Count -eq 0) { return '' }
    return (Find-ChapterTwoClusterNode -Cluster $Cluster -Guesses $guesses)
}

# The servers of the old cluster that the scan of step 3 names, when it is a scan of that cluster. Each is only a guess: it is asked.
function Get-DownCheckScanNames {
    param($Files, [string]$Old)
    if ((Get-DownCheckScanOf -Files $Files) -ne $Old) { return }
    @($Files.Scan.Scan.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.name)" })
}

# The server through which the old cluster is read: one that the scan names, else one that lies next to the name of the cluster in the
# directory, else one that is typed. The name in the parameters file is never taken for it: that server may be the one that was installed
# for the new cluster. $Taken: the names of the servers of the new cluster, which are not asked for the old one. Throws when one is typed.
function Read-DownCheckOldDoor {
    param([string]$Cluster, [string]$Place, $Files, [string[]]$Taken)
    $door = Find-DownCheckDoor -Cluster $Cluster -Names @(Get-DownCheckScanNames -Files $Files -Old $Cluster) -Taken $Taken
    if ($door) { return $door }
    $near = @()
    if ($Place) {
        Write-Line 'INFO' "A server of $Cluster is looked for among the computers that lie next to its name in the directory."
        try { $near = @(Get-ChapterTwoClusterNodeGuesses -Place $Place) } catch { $near = @() }
    }
    $door = Find-DownCheckDoor -Cluster $Cluster -Names $near -Taken $Taken
    if ($door) { return $door }
    $typed = Read-ClusterNode -Choice @{ Name = $Cluster; Place = '' }
    if ($Taken -contains (Get-CatchUpShort $typed)) { throw "$typed is the name of a server of the new cluster: $Cluster is read through another one" }
    return $typed
}

# The server through which the new cluster is read, found as the catch-up finds it (it may ask for a name); '' when none is known.
function Read-DownCheckNewDoor {
    param([string]$Name, $Files)
    $choice = @{ Name = $Name; Place = (Get-CatchUpPlace -Choice @{ Name = $Name; Place = '' }) }
    try { return (Read-CatchUpNewNode -Choice $choice -Own @{ Sections = $Files.Sections }) }
    catch {
        Write-ChapterTwoWrapped -Status 'WARN' -Text "No server of $Name is known ($(Get-GuardProblem -Problem $_)): it is not read."
        return ''
    }
}
