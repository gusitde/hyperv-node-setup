# Task CU.3, when the answer is that there is no old cluster any more. That answer frees the servers of the old cluster for the steps
# after it. So every cluster that the files of this wizard name as an old one is asked first, through each server of it that is known,
# and then under its own name. One that still answers is not gone. A file that cannot be read could name one more: then nobody knows
# that there is none. Everything here reads.

# The answers under a cluster's own name that mean that it is not there: no such name, no answer, or a computer without a cluster.
$script:CatchUpNoAnswer = 'was not found|is not a failover cluster|does not answer'

# Where a cluster still answers, in words, or '' when nothing answers for it.
function Get-CatchUpDoor {
    param([string]$Name, [string[]]$Guesses)
    $node = Find-ChapterTwoClusterNode -Cluster $Name -Guesses @($Guesses | Where-Object { $_ } | Select-Object -Unique)
    if ($node) { return "through its server $node" }
    if (-not (Test-ChapterTwoRemotePort -Server $Name)) { return '' }
    $answer = Find-Cluster -Name $Name
    $self = 'under its own name'
    if ($answer.Error -and "$($answer.Error)" -notmatch $script:CatchUpNoAnswer) { return $self }
    if (-not $answer.Error -and (Get-CatchUpShort "$($answer.Name)") -eq $Name) { return $self }
    return ''
}

# What to do about an old cluster that still answers. $One: its entry in the list of Get-CatchUpOldNames.
function Get-CatchUpStillText {
    param($One, [string]$Door, [string]$New)
    $said = "$($One.Name) still answers, ${Door}: it is not gone. Name it here, or take it down first (step 17)"
    if ($Door -notlike 'through*') { $said += '. If only an old entry in DNS leads to another computer there, delete that entry first' }
    if ($One.From -eq 'the settings') { $said += ". If it is no cluster of this work, start the wizard with .\Setup-HyperVNode.ps1 -ClusterName $New" }
    return $said
}

# The clusters of the directory, to find the servers of the old ones. A directory that cannot be asked cannot say that one is gone.
function Get-CatchUpKnownClusters {
    param([object[]]$Olds)
    $names = @($Olds | ForEach-Object { $_.Name }) -join ', '
    try { return @(Get-ChapterTwoClusterNames) }
    catch {
        throw ("the directory could not be asked for the servers of $names ($(Get-CatchUpWhy -Problem $_)), so nobody knows that there is no " +
            'old cluster any more. Set right what the reason says, or name the old cluster here')
    }
}

# The servers of an old cluster that the files name: next to its name, in the record of step 11, and in the list of step 17.
function Get-CatchUpNoted {
    param($Own, $One)
    "$($One.Node)"
    foreach ($record in @($Own.Drains.All.Values | Where-Object { $_ })) {
        if ((Get-CatchUpDrainCluster -Record $record) -eq $One.Name) { "$($record.Node)" }
    }
    if ($Own.Listed.Name -eq $One.Name) { $Own.Listed.Nodes }
}

# Refuses the answer while an old cluster can still be there. $New: the name of the new cluster, which is never asked. Own.Gone gets the
# names of the clusters that were asked, each through every server that is known, and that did not answer: task CU.5 can note their end.
function Assert-CatchUpOldGone {
    param($Own, [string]$New)
    $Own.Gone = @()
    foreach ($file in 'drain', 'step17', 'parameters', 'step16') {
        $doubt = Get-CatchUpDoubt -Own $Own -File $file
        $so = 'It can name an old cluster, so nobody knows that there is none. Put a good copy of it in its place, or name the old cluster here'
        if ($doubt) { throw "$doubt. $so" }
    }
    $olds = @($Own.Olds | Where-Object { $_ -and $_.Name -ne $New })
    if ($olds.Count -eq 0) { return }
    $known = @(Get-CatchUpKnownClusters -Olds $olds)
    foreach ($one in $olds) {
        $place = "$(@($known | Where-Object { "$($_.Name)" -eq $one.Name })[0].Place)"
        $guesses = @(Get-CatchUpNoted -Own $Own -One $one)
        if ($place) { $guesses += @(Get-ChapterTwoClusterNodeGuesses -Place $place) }
        $door = Get-CatchUpDoor -Name $one.Name -Guesses $guesses
        if ($door) { throw (Get-CatchUpStillText -One $one -Door $door -New $New) }
    }
    $Own.Gone = @($olds | ForEach-Object { $_.Name })
}
