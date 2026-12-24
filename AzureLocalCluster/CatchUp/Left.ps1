# Task CU.6: what is left, in the order of the work: the VMs of the old cluster (step 16), the VMs that wait on this server (step 5), the
# old cluster itself (step 17), and each of its servers on its way into the new cluster (steps 13, 14 and 18). Each piece is done, left,
# or NOT KNOWN: what could not be read is never done. The list, the room for the VMs and every line of the run become one page.

# The name of the page.
$script:CatchUpPageName = 'HyperV-Node.catchup.html'

# One piece of the work, as a row of the list.
function Get-CatchUpPiece {
    param([string]$Work, [string]$Much, [string]$State, [string]$Step)
    return [pscustomobject][ordered]@{ Work = $Work; 'How much' = $Much; State = $State; Step = $Step }
}

# The piece of the VMs that are still on the old cluster.
function Get-CatchUpOldPiece {
    param($Seen)
    $old = $Seen.Old
    $piece = @{ Work = "The VMs of $($old.Name) move to $($Seen.New.Name)"; Step = '16' }
    if ($old.None) { return (Get-CatchUpPiece -Work 'The VMs of the old cluster' -Much 'there is no old cluster any more' -State 'done' -Step '16') }
    if ($old.Why) { return (Get-CatchUpPiece @piece -Much "it could not be read: $($old.Why)" -State 'NOT KNOWN') }
    $rows = @($old.Rows | Where-Object { $_ })
    $unread = @($old.Problems.Keys | Sort-Object)
    $more = ''
    if ($unread.Count -gt 0) { $more = "; not read: $($unread -join ', ')" }
    if (@($old.Hidden).Count -gt 0) { $more += "; hidden by a stopped role: $(@($old.Hidden) -join ', ')" }
    if ($rows.Count -gt 0) { return (Get-CatchUpPiece @piece -Much "$(Get-CatchUpSumText -Rows $rows)$more" -State 'left') }
    if ($more) { return (Get-CatchUpPiece @piece -Much "no VM was read$more" -State 'NOT KNOWN') }
    return (Get-CatchUpPiece @piece -Much 'no VM is left there' -State 'done')
}

# The piece of the VMs that wait on this server.
function Get-CatchUpHerePiece {
    param($Seen)
    $here = $Seen.Here
    $piece = @{ Work = "The VMs that wait on this server move to $($Seen.New.Name)"; Step = '5' }
    if ($here.Why) { return (Get-CatchUpPiece @piece -Much "they could not be read: $($here.Why)" -State 'NOT KNOWN') }
    if (-not $here.Known -and $here.Others.Count -gt 0) {
        return (Get-CatchUpPiece @piece -Much "$($here.Others.Count) VM(s) are here, and nobody noted where they came from" -State 'NOT KNOWN')
    }
    if ($here.Came.Count -eq 0) { return (Get-CatchUpPiece @piece -Much 'none waits here' -State 'done') }
    return (Get-CatchUpPiece @piece -Much (Get-CatchUpSumText -Rows $here.Came) -State 'left')
}

# The servers of the old cluster that are not in the new one: @{ Name; Tag } each.
function Get-CatchUpOldServers {
    param($Seen)
    $new = @($Seen.New.Base.Nodes)
    foreach ($node in @($Seen.Old.Cluster.Nodes | Where-Object { $_ })) {
        $tag = "$($Seen.Old.Inside.Tags["$($node.Name)"])"
        $there = @($new | Where-Object { ($tag -and "$($_.Serial)" -eq $tag) -or "$($_.Name)" -eq "$($node.Name)" })
        if ($there.Count -eq 0) { @{ Name = "$($node.Name)"; Tag = $tag } }
    }
}

# The planned servers that are not in the new cluster yet.
function Get-CatchUpLaterServers {
    param($Seen, $File)
    $names = @($Seen.New.Base.Nodes | ForEach-Object { "$($_.Name)" })
    $tags = @($Seen.New.Base.Nodes | ForEach-Object { "$($_.Serial)" } | Where-Object { $_ })
    return @($File.servers | Where-Object { $_ -and $names -notcontains "$($_.name)" -and $tags -notcontains "$($_.serviceTag)" })
}

# The pieces of the servers that join: each server of the old cluster with the name that the plan gives it, then every planned server that
# no server of the old cluster is.
function Get-CatchUpJoinPieces {
    param($Seen, $File)
    $later = @(Get-CatchUpLaterServers -Seen $Seen -File $File)
    $used = @()
    foreach ($server in @(Get-CatchUpOldServers -Seen $Seen)) {
        $plan = @($later | Where-Object { $server.Tag -and "$($_.serviceTag)" -eq $server.Tag })[0]
        $much = 'the plan has no name and no address for it: task 9.2 asks them'
        if ($plan) { $used += "$($plan.serviceTag)"; $much = "as $($plan.name), $($plan.address)" }
        $tag = ''
        if ($server.Tag) { $tag = " (service tag $($server.Tag))" }
        Get-CatchUpPiece -Work "$($server.Name)$tag joins $($Seen.New.Name)" -Much $much -State 'left' -Step '13, 14, 18'
    }
    foreach ($plan in @($later | Where-Object { -not "$($_.serviceTag)" -or $used -notcontains "$($_.serviceTag)" })) {
        Get-CatchUpPiece -Work "The planned server $($plan.name) joins $($Seen.New.Name)" -Much "$($plan.address)" -State 'left' -Step '13, 14, 18'
    }
}

# The whole list. $File: the parameters file as it is now.
function Get-CatchUpPieces {
    param($Seen, $File)
    $new = $Seen.New
    $built = "$(@($new.Base.Nodes).Count) server(s), version $($new.System.Version)"
    Get-CatchUpPiece -Work "$($new.Name) is built" -Much $built -State 'done' -Step '12 to 15'
    $known = @{ $true = @{ Much = 'the parameters file has its real names and addresses'; State = 'done' }
        $false = @{ Much = 'the parameters file still has the planned ones'; State = 'left' } }[[bool]$Seen.Taken]
    Get-CatchUpPiece -Work "This wizard knows $($new.Name) as it is" @known -Step 'C (task CU.5)'
    Get-CatchUpOldPiece -Seen $Seen
    Get-CatchUpHerePiece -Seen $Seen
    $old = $Seen.Old
    $state = 'left'
    if ($old.None) { $state = 'done' }
    $much = "$(@($old.Cluster.Nodes | Where-Object { $_ }).Count) server(s)"
    if ($old.Why) { $much = 'it could not be read' }
    if ($old.None) { $much = 'there is none any more' }
    Get-CatchUpPiece -Work 'The old cluster is taken down' -Much $much -State $state -Step '17'
    Get-CatchUpJoinPieces -Seen $Seen -File $File
}

# The page: what is left, what was taken over, and what each task read.
function Write-CatchUpPage {
    param($Seen, [object[]]$Pieces, [object[]]$Room)
    $lines = @($Seen.Lines)
    $of = { param($first) @($lines | Where-Object { "$($_.Id)" -in $first }) }
    $note = 'In the order of the work. Step 5 asks which cluster is meant: take the new one there.'
    $parts = @(@{ Title = 'What is left'; Note = $note; Lines = $Room; Rows = $Pieces })
    $parts += @{ Title = "The new cluster $($Seen.New.Name)"; Note = 'As it answered in this run.'; Lines = (& $of 'C-1', 'C-2', 'C-4', 'C-5')
        Rows = @(@(Get-ClusterRows -Cluster $Seen.New) + @(Get-CatchUpExtraRows -Cluster $Seen.New)) }
    if (-not $Seen.Old.None) {
        $table = @(); if ($Seen.Old.Cluster) { $table = @(Get-CatchUpOldTable -Old $Seen.Old) }
        $parts += @{ Title = "The old cluster $($Seen.Old.Name)"; Note = 'As it answered in this run.'; Lines = (& $of 'K-1', 'K-2'); Rows = $table }
    }
    $here = @(@(Get-CatchUpHereRows -Rows $Seen.Here.Came -From 'a cluster (step 5)') + @(Get-CatchUpHereRows -Rows $Seen.Here.Others -From 'not noted'))
    $parts += @{ Title = "This server, $env:COMPUTERNAME"; Note = 'Its VMs, without the test VM.'; Lines = (& $of 'K-3'); Rows = $here }
    $parts += @{ Title = 'What the parameters file did not have'; Note = 'The values that this run found different; none when the table is empty.'; Lines = @()
        Rows = @($Seen.Changes) }
    $open = @($Pieces | Where-Object { "$($_.State)" -ne 'done' }).Count
    $word = 'nothing is left'
    if ($open -gt 0) { $word = "$open piece(s) left" }
    $head = @{ Kind = 'CATCH-UP'; Title = "$($Seen.New.Name): what is there, and what is left"; Good = $word
        Meta = "Read on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion. No server was changed." }
    return (Write-ReportPage -Name $script:CatchUpPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts))
}

# What comes next, in words: the first piece of the list that is not done. Step 5 asks which cluster is meant.
function Get-CatchUpNextText {
    param($Piece, [string]$New)
    $said = "What comes next: $($Piece.Work) (step $($Piece.Step))."
    if ("$($Piece.Step)" -eq '5') { $said += " It asks which cluster is meant: take $New." }
    return $said
}

# The work of the task: the room, the list, the next step, the page.
function Write-CatchUpLeft {
    param($Ctx, $Step)
    $seen = $Ctx.CatchUp
    $room = @(Get-CatchUpRoomLines -Seen $seen)
    $pieces = @(Get-CatchUpPieces -Seen $seen -File (Read-ChapterTwoParameters))
    $page = Write-CatchUpPage -Seen $seen -Pieces $pieces -Room $room
    Write-CatchUpLines -Ctx $Ctx -Step $Step -Lines $room
    Write-Table $pieces
    $open = @($pieces | Where-Object { "$($_.State)" -ne 'done' })
    $Step.Data.Said = 'nothing is left: the work is done'
    if ($open.Count -gt 0) { $Step.Data.Said = "$($open.Count) piece(s) of the work are left; the first is of step $($open[0].Step)" }
    if (@($open | Where-Object { "$($_.State)" -eq 'NOT KNOWN' }).Count -gt 0) { $Step.Data.Gaps = $true }
    if ($open.Count -gt 0) { Write-ChapterTwoWrapped -Status 'INFO' -Text (Get-CatchUpNextText -Piece $open[0] -New "$($seen.New.Name)") }
    Write-Line 'OK' "The page is in $page"
    Show-ReportPages -Paths @($page)
}
