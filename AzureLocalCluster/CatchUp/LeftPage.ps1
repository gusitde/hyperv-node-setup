# Task CU.6 (its work and its page): the room for the VMs (CatchUp/Room.ps1), the list of what is left (CatchUp/Left.ps1), what comes
# next, and one page with every line of the run. The list stands on the console before the page is written: a page that cannot be
# written takes nothing away.

# The name of the page.
$script:CatchUpPageName = 'HyperV-Node.catchup.html'

# Which cluster step 5 works with when it is opened next, and how it comes to work with the new one.
function Get-CatchUpFiveText {
    param($Seen, $File, $Cfg)
    $new = "$($Seen.New.Name)"
    if ((Get-CatchUpShort "$($Cfg.ClusterName)") -eq $new) { return "Step 5 works with $new, the cluster of the settings." }
    $start = "Start the wizard with .\Setup-HyperVNode.ps1 -ClusterName $new"
    $before = "Step 5 does not know $new before its values are taken over (task CU.5)"
    if (-not (Test-CatchUpNoted -File $File -New $Seen.New)) { return "$before. $start until then." }
    if (Test-GivenFixed -Cfg $Cfg -Key 'ClusterName') { return "This wizard was started for $($Cfg.ClusterName). $start for the moves to $new." }
    return "Step 5 asks which cluster is meant: take $new."
}

# What comes next, in words. $Piece: the first piece of the list that is not done.
function Get-CatchUpNextText {
    param($Piece, $Seen, $File, $Cfg)
    if (-not "$($Piece.Step)") { return "What comes next: $($Piece.Work): $($Piece.'How much')." }
    $said = "What comes next: $($Piece.Work) (step $($Piece.Step))."
    if ("$($Piece.Step)" -ne '5') { return $said }
    $way = " Step 5 brings them here first, with $($Seen.Old.Name) as its cluster, and then moves them on."
    if ("$($Piece.Work)" -like '*by way of this server') { $said += $way }
    return "$said $(Get-CatchUpFiveText -Seen $Seen -File $File -Cfg $Cfg)"
}

# What the later steps do not know as long as the new cluster is not noted as formed, as a sentence, or ''.
function Get-CatchUpUnnotedText {
    param($Seen, $File)
    if (Test-CatchUpNoted -File $File -New $Seen.New) { return '' }
    $servers = @($Seen.New.Base.Nodes | ForEach-Object { "$($_.Name) (service tag $($_.Serial))" }) -join ', '
    return ("Nothing was taken over: the steps 13 and 14 do not know that $servers carries $($Seen.New.Name), which runs. Never install such a " +
        'server again. Choose C once more, and answer yes at task CU.5.')
}

# The parts of the page: what is left, then what each task read. $Notes: the sentences under the first title.
function Get-CatchUpPageParts {
    param($Seen, [object[]]$Pieces, [object[]]$Room, [string]$Note)
    $of = { param($first) @($Seen.Lines | Where-Object { "$($_.Id)" -in $first }) }
    @{ Title = 'What is left'; Note = $Note; Lines = $Room; Rows = $Pieces }
    @{ Title = "The new cluster $($Seen.New.Name)"; Note = 'As it answered in this run.'; Lines = (& $of 'C-1', 'C-2', 'C-4', 'C-5')
        Rows = @(@(Get-ClusterRows -Cluster $Seen.New) + @(Get-CatchUpExtraRows -Cluster $Seen.New)) }
    if (-not $Seen.Old.None) {
        $table = @()
        if ($Seen.Old.Cluster) { $table = @(Get-CatchUpOldTable -Old $Seen.Old) }
        @{ Title = "The old cluster $($Seen.Old.Name)"; Note = 'As it answered in this run.'; Lines = (& $of 'K-1', 'K-2'); Rows = $table }
    }
    $here = @(@(Get-CatchUpHereRows -Rows $Seen.Here.Came -From 'a cluster (step 5)') + @(Get-CatchUpHereRows -Rows $Seen.Here.Others -From 'not noted'))
    @{ Title = "This server, $env:COMPUTERNAME"; Note = 'Its VMs, without the test VM.'; Lines = (& $of 'K-3'); Rows = $here }
    @{ Title = 'What the parameters file did not have'; Note = 'The values that this run found different; none when the table is empty.'; Lines = @()
        Rows = @($Seen.Changes) }
}

# Writes the page. Returns its path.
function Write-CatchUpPage {
    param($Seen, [object[]]$Pieces, [object[]]$Room, [string]$Note)
    $open = @($Pieces | Where-Object { "$($_.State)" -ne 'done' }).Count
    $word = 'nothing is left'
    if ($open -gt 0) { $word = "$open piece(s) left" }
    $head = @{ Kind = 'CATCH-UP'; Title = "$($Seen.New.Name): what is there, and what is left"; Good = $word
        Meta = "Read on $(Get-TimeStamp) by Setup-HyperVNode $script:ScriptVersion. No server was changed." }
    $parts = @(Get-CatchUpPageParts -Seen $Seen -Pieces $Pieces -Room $Room -Note $Note)
    return (Write-ReportPage -Name $script:CatchUpPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts))
}

# Writes the page and opens it. When it cannot be written, a line says so: the list on the console stands.
function Show-CatchUpPage {
    param($Step, $Page)
    try { $path = Write-CatchUpPage @Page }
    catch {
        Write-ChapterTwoWrapped -Status 'WARN' -Text ("The page $script:CatchUpPageName could not be written ($(Get-CatchUpWhy -Problem $_)). The list " +
            'above is what counts: a page of that name is of an earlier run.')
        $Step.Data.Gaps = $true
        return
    }
    Write-Line 'OK' "The page is in $path"
    Show-ReportPages -Paths @($path)
}

# Shows the two lines of the room, and returns them. A sum that is larger than the room is advice for the order of the work: the catch-up did
# what it is for. When a part of what is added up was not read, it is a gap like any other.
function Show-CatchUpRoom {
    param($Ctx, $Step)
    $seen = $Ctx.CatchUp
    $lines = @(Get-CatchUpRoomLines -Seen $seen)
    $advice = @('K-4', 'K-5')
    if (Get-CatchUpUnreadText -Seen $seen -Rows (@($seen.Old.Rows) + @($seen.Here.Came))) { $advice = @() }
    Write-CatchUpLines -Ctx $Ctx -Step $Step -Lines $lines -Advice $advice
    return $lines
}

# The work of the task: the room, the list, the next step, and at last the page.
function Write-CatchUpLeft {
    param($Ctx, $Step)
    $seen = $Ctx.CatchUp
    $file = Read-ChapterTwoParameters
    $room = @(Show-CatchUpRoom -Ctx $Ctx -Step $Step)
    $pieces = @(Get-CatchUpPieces -Seen $seen -File $file)
    Write-Table $pieces
    $open = @($pieces | Where-Object { "$($_.State)" -ne 'done' })
    $Step.Data.Said = 'nothing is left: the work is done'
    $next = 'Nothing is left: the work is done.'
    if ($open.Count -gt 0) {
        $first = "is of step $($open[0].Step)"
        if (-not "$($open[0].Step)") { $first = 'is the room for the VMs' }
        $Step.Data.Said = "$($open.Count) piece(s) of the work are left; the first $first"
        $next = Get-CatchUpNextText -Piece $open[0] -Seen $seen -File $file -Cfg $Ctx.Cfg
    }
    $short = @($room | Where-Object { "$($_.Result)" -eq 'MISSING' } | ForEach-Object { "$($_.Id)" })
    if ($short.Count -gt 0) { $Step.Data.Said += "; not all the VMs fit on $($seen.New.Name) as it is ($($short -join ', '))" }
    if (@($open | Where-Object { "$($_.State)" -eq 'NOT KNOWN' }).Count -gt 0) { $Step.Data.Gaps = $true }
    Write-ChapterTwoWrapped -Status 'INFO' -Text $next
    $warn = Get-CatchUpUnnotedText -Seen $seen -File $file
    if ($warn) { Write-ChapterTwoWrapped -Status 'WARN' -Text $warn }
    Show-CatchUpPage -Step $Step -Page @{ Seen = $seen; Pieces = $pieces; Room = $room; Note = "In the order of the work. $next $warn".Trim() }
}
