# The list of task CU.6: what is left, in the order of the work: the VMs of the old cluster (step 16), the VMs that wait on this server
# (step 5), the old cluster itself (step 17), and each of its servers on its way into the new cluster (steps 13, 14 and 18). When the
# room does not reach for all the VMs, a server joins before the VMs of this server move. Each piece is done, left, or NOT KNOWN: what
# could not be read is never done.

# One piece of the work, as a row of the list.
function Get-CatchUpPiece {
    param([string]$Work, [string]$Much, [string]$State, [string]$Step)
    return [pscustomobject][ordered]@{ Work = $Work; 'How much' = $Much; State = $State; Step = $Step }
}

# The first two pieces: the new cluster stands, and the parameters file has its real values.
function Get-CatchUpNewPieces {
    param($Seen)
    $new = $Seen.New
    $count = "$(@($new.Base.Nodes).Count) server(s)"
    $built = @{ Much = "$count, version $($new.System.Version)"; State = 'done' }
    if ($new.Problems.System) { $built = @{ Much = "${count}; its version could not be read ($($new.Problems.System))"; State = 'NOT KNOWN' } }
    Get-CatchUpPiece -Work "$($new.Name) is built" @built -Step '12 to 15'
    $known = @{ Much = 'it still has the planned ones'; State = 'left' }
    if ($Seen.Taken) { $known = @{ Much = 'it has them'; State = 'done' } }
    if ($Seen.LeftOut) { $known = @{ Much = "not compared: $($Seen.LeftOut)"; State = 'NOT KNOWN' } }
    Get-CatchUpPiece -Work "The real values of $($new.Name) go into the parameters file" @known -Step 'C (task CU.5)'
}

# Whether the VMs of the old cluster come by way of this server: step 16 moves only between two Azure Local systems.
function Test-CatchUpByWay {
    param($Old)
    return ($null -ne $Old.Cluster -and @(Get-AcrossOtherEditions -Cluster $Old.Cluster).Count -gt 0)
}

# The piece of the VMs that are still on the old cluster.
function Get-CatchUpOldPiece {
    param($Seen)
    $old = $Seen.Old
    if ($old.None) { return (Get-CatchUpPiece -Work 'The VMs of the old cluster' -Much 'there is no old cluster any more' -State 'done' -Step '16') }
    $piece = @{ Work = "The VMs of $($old.Name) move to $($Seen.New.Name)"; Step = '16' }
    if (Test-CatchUpByWay -Old $old) { $piece = @{ Work = "$($piece.Work), by way of this server"; Step = '5' } }
    if ($old.Why) { return (Get-CatchUpPiece @piece -Much "it could not be read: $($old.Why)" -State 'NOT KNOWN') }
    $rows = @($old.Rows | Where-Object { $_ })
    $more = @(@(Get-CatchUpHiddenText -Old $old) + @(Get-CatchUpBlind -Old $old) + @(Get-CatchUpUnsized -Rows $rows) | Where-Object { $_ })
    if ($rows.Count -gt 0) { return (Get-CatchUpPiece @piece -Much (@(Get-CatchUpSumText -Rows $rows) + $more -join '; ') -State 'left') }
    if ($more.Count -gt 0) { return (Get-CatchUpPiece @piece -Much (@('no VM was read') + $more -join '; ') -State 'NOT KNOWN') }
    return (Get-CatchUpPiece @piece -Much 'no VM is left there' -State 'done')
}

# The piece of the VMs on this server: those that wait here for the new cluster, and the others, which are a decision of a person.
function Get-CatchUpHerePiece {
    param($Seen)
    $here = $Seen.Here
    $new = "$($Seen.New.Name)"
    $piece = @{ Work = "The VMs that wait on this server move to $new"; Step = '5' }
    if ($here.Why) { return (Get-CatchUpPiece @piece -Much "they could not be read: $($here.Why)" -State 'NOT KNOWN') }
    $count = @($here.Others).Count
    if (-not $here.Known -and $count -gt 0) {
        return (Get-CatchUpPiece @piece -Much "$count VM(s) are here, and nobody noted where they came from" -State 'NOT KNOWN')
    }
    $names = Get-FirewallFew -Items @($here.Others | ForEach-Object { "$($_.name)" }) -Show 6
    if (@($here.Came).Count -gt 0) {
        $much = @(Get-CatchUpSumText -Rows $here.Came) + @(Get-CatchUpUnsized -Rows $here.Came)
        if ($count -gt 0) { $much += "$count other VM(s) here are yours to decide: $names" }
        return (Get-CatchUpPiece @piece -Much ($much -join '; ') -State 'left')
    }
    if ($count -gt 0) { return (Get-CatchUpPiece -Work "Decide which other VMs of this server move to $new" -Much $names -State 'left' -Step '5') }
    return (Get-CatchUpPiece @piece -Much 'none waits here' -State 'done')
}

# The piece of the old cluster itself.
function Get-CatchUpDownPiece {
    param($Seen)
    $piece = @{ Work = 'The old cluster is taken down'; Step = '17' }
    if ($Seen.Old.None) { return (Get-CatchUpPiece @piece -Much 'there is none any more' -State 'done') }
    if ($Seen.Old.Why) { return (Get-CatchUpPiece @piece -Much 'it could not be read' -State 'NOT KNOWN') }
    return (Get-CatchUpPiece @piece -Much "$(@($Seen.Old.Cluster.Nodes | Where-Object { $_ }).Count) server(s)" -State 'left')
}

# The servers of the old cluster that are not in the new one: @{ Name; Tag } each.
function Get-CatchUpOldServers {
    param($Seen)
    foreach ($node in @($Seen.Old.Cluster.Nodes | Where-Object { $_ })) {
        $tag = Get-CatchUpOldTag -Old $Seen.Old -Name "$($node.Name)"
        $there = @($Seen.New.Base.Nodes | Where-Object { Test-CatchUpSame -Tag $tag -Name "$($node.Name)" -Node $_ })
        if ($there.Count -eq 0) { @{ Name = "$($node.Name)"; Tag = $tag } }
    }
}

# The planned servers that are not in the new cluster yet.
function Get-CatchUpLaterServers {
    param($Seen, $File)
    foreach ($plan in @($File.servers | Where-Object { $_ })) {
        $there = @($Seen.New.Base.Nodes | Where-Object { Test-CatchUpSame -Tag "$($plan.serviceTag)" -Name "$($plan.name)" -Node $_ })
        if ($there.Count -eq 0) { $plan }
    }
}

# What the plan has for a server that joins, in words: its name and address, or what task 9.2 still has to ask.
function Get-CatchUpJoinText {
    param($Plan, $Seen)
    if ("$($Seen.Own.File.State)" -in 'broken', 'other') { return 'not known: the parameters file cannot be used (task CU.1 says why)' }
    $name = "$($Plan.name)"
    $address = "$($Plan.address)"
    if (-not $name -and -not $address) { return 'the plan has no name and no address for it: task 9.2 asks them' }
    if (-not $address) { return "as $name; the plan has no address for it: task 9.2 asks it" }
    if (-not $name) { return "at $address; the plan has no name for it: task 9.2 asks it" }
    return "as $name, $address"
}

# The pieces of the servers that join: each server of the old cluster with what the plan has for it, then every planned server that no
# server of the old cluster is. Servers of the old cluster whose service tag nobody knows are one piece: one of them can be a server
# of the new cluster already.
function Get-CatchUpJoinPieces {
    param($Seen, $File)
    $end = @{ State = 'left'; Step = '13, 14, 18' }
    $later = @(Get-CatchUpLaterServers -Seen $Seen -File $File)
    $servers = @(Get-CatchUpOldServers -Seen $Seen)
    foreach ($server in @($servers | Where-Object { $_.Tag })) {
        $plan = @($later | Where-Object { "$($_.serviceTag)" -eq $server.Tag })[0]
        Get-CatchUpPiece -Work "$($server.Name) (service tag $($server.Tag)) joins $($Seen.New.Name)" -Much (Get-CatchUpJoinText -Plan $plan -Seen $Seen) @end
    }
    $dark = @($servers | Where-Object { -not $_.Tag } | ForEach-Object { $_.Name })
    if ($dark.Count -gt 0) {
        $much = "$($dark -join ', '): the service tag is not known"
        if ($Seen.Old.Inside.TagsWhy) { $much += " ($($Seen.Old.Inside.TagsWhy))" }
        Get-CatchUpPiece -Work "Find out which servers of $($Seen.Old.Name) are still to come" -Much $much -State 'NOT KNOWN' -Step $end.Step
    }
    $used = @($servers | ForEach-Object { $_.Tag } | Where-Object { $_ })
    foreach ($plan in @($later | Where-Object { -not "$($_.serviceTag)" -or $used -notcontains "$($_.serviceTag)" })) {
        $who = "The planned server $($plan.name)"
        if (-not "$($plan.name)") { $who = "The planned server with the service tag $($plan.serviceTag)" }
        Get-CatchUpPiece -Work "$who joins $($Seen.New.Name)" -Much (Get-CatchUpJoinText -Plan $plan -Seen $Seen) @end
    }
}

# The whole list. $File: the parameters file as it is now. $Seen.Room says what the lines K-4 and K-5 mean for the order.
function Get-CatchUpPieces {
    param($Seen, $File)
    $room = @($Seen.Room.Values)
    Get-CatchUpNewPieces -Seen $Seen
    $down = Get-CatchUpDownPiece -Seen $Seen
    $join = @(Get-CatchUpJoinPieces -Seen $Seen -File $File)
    if ($room -contains 'short') {
        $much = 'the lines K-4 and K-5 say what is missing, and what to do'
        Get-CatchUpPiece -Work "Make room for the VMs on $($Seen.New.Name)" -Much $much -State 'left' -Step ''
    }
    Get-CatchUpOldPiece -Seen $Seen
    if ($room -contains 'join first' -and $room -notcontains 'short') { return @(@($down) + $join + @(Get-CatchUpHerePiece -Seen $Seen)) }
    Get-CatchUpHerePiece -Seen $Seen
    $down
    $join
}
