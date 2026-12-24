# The page of step 17 as text, and its file (Down/VerifyPage.ps1 says what stands on it). Every text of the list is written as text of the page: a
# name from another system is never taken for a part of the page itself.

# The whole page. $List: the sections of the list; $Entries: the entries as they stand (ConvertTo-DownVerifyEntry); $Servers: Get-DownServers;
# $Doubts: what else is not known, each a sentence; $Closed: the record of the pause and the list were closed.
function Get-DownVerifyHtml {
    param($List, [object[]]$Entries, [object[]]$Servers, [string[]]$Doubts, [bool]$Closed)
    $cluster = $List['cluster']
    $name = "$($cluster.name)"
    if (-not $name) { $name = 'the old cluster' }
    $title = "What $name leaves behind"
    $html = @('<!DOCTYPE html>', '<html lang="en"><head><meta charset="utf-8">', "<title>$(ConvertTo-PageText $title)</title>")
    $html += "<style>$(Get-MigrationCss)$(Get-ReportCss)</style></head><body><div class=`"wrap`">"
    $html += '<div class="kicker">HYPER-V NODE SETUP &middot; STEP 17</div>'
    $meta = "Read $(Get-DownVerifyTime -Text (Get-ChapterTwoDrainNow)) on $env:COMPUTERNAME by $(Get-ChapterTwoRunningAccount)"
    if ($cluster) { $meta += ". The list was written $(Get-DownVerifyTime -Text (ConvertTo-DrainTime $cluster.readAt)), while $name still answered" }
    $html += "<h1>$(ConvertTo-PageText $title)</h1><div class=`"meta`">$(ConvertTo-PageText "$meta.")</div>"
    $html += Get-DownVerifyTiles -Entries $Entries -Kind "$($cluster.kind)"
    $stand = @(Get-DownVerifyStand -Entries $Entries -Servers $Servers -Doubts $Doubts -Kind "$($cluster.kind)")
    if ($Closed) { $stand += 'The record of the pause of step 11 is closed, and steps 13 and 14 do not count this cluster any more.' }
    $html += @($stand | ForEach-Object { "<p>$(ConvertTo-PageText $_)</p>" })
    $rows = @($Servers | ForEach-Object { Get-DownVerifyServerRow -Server $_ })
    if ($rows.Count -gt 0) { $html += "<h2>The old servers</h2>$(Get-ReportFactsTable -Rows $rows)" }
    foreach ($part in $script:DownVerifyParts) { $html += Get-DownVerifyPartHtml -Part $part -Entries $Entries -Kind "$($cluster.kind)" }
    return ((@($html) + @(Get-DownVerifyClosing)) -join "`n")
}

# One old server as a row: whether its old system is gone, and what is not proven.
function Get-DownVerifyServerRow {
    param($Server)
    $stands = 'not gone'
    if ($Server.Gone) { $stands = 'gone' }
    return [pscustomobject][ordered]@{ 'Old server' = $Server.Name; 'Service tag' = $Server.Tag; 'Its old system' = $stands; 'Why' = $Server.Why }
}

# The tiles: how many things are gone, still there, not checked, and left to a person.
function Get-DownVerifyTiles {
    param([object[]]$Entries, [string]$Kind)
    $count = Get-DownVerifyCounts -Entries $Entries -Kind $Kind
    $tiles = Get-DownVerifyTile -Name 'GONE' -Value $count.gone -Text "of $($count.all) on the list"
    $tiles += Get-DownVerifyTile -Name 'STILL THERE' -Value $count.open -Text 'for a task of step 17'
    $tiles += Get-DownVerifyTile -Name 'NOT CHECKED' -Value $count.unread -Text 'never counted as gone'
    $tiles += Get-DownVerifyTile -Name 'LEFT TO YOU' -Value $count.yours -Text 'no task removes them'
    return "<div class=`"tiles`">$tiles</div>"
}

# One part of the page with its things in the order in which a person removes them; '' when nothing stands in it.
function Get-DownVerifyPartHtml {
    param($Part, [object[]]$Entries, [string]$Kind)
    $mine = @($Entries | Where-Object { $_ -and (Get-DownVerifyPart -Entry $_ -Kind $Kind) -eq $Part.Part })
    if ($mine.Count -eq 0) { return '' }
    $sorted = @($mine | Sort-Object { $script:DownVerifyOrder.IndexOf("$($_.kind)") }, { "$($_.name)" })
    $rows = @($sorted | ForEach-Object { Get-DownVerifyRow -Entry $_ -Part $Part.Part })
    return "<h2>$(ConvertTo-PageText $Part.Title)</h2><div class=`"meta`">$(ConvertTo-PageText $Part.Note)</div>$(Get-ReportFactsTable -Rows $rows)"
}

# The end of the page: what it is, and what it does not say.
function Get-DownVerifyClosing {
    $said = @('The list of step 17 as it stood when it was read last. What tasks 17.4 to 17.8 changed cannot be taken back.'
        'A thing reads gone only when the same kind of read found something that must be there; one that could not be read reads not checked.'
        'The users of a thing were looked for in the subscriptions that this account can see: another user can be where it sees nothing.'
        'Look at a thing once more right before you delete it.'
        'The list holds the A records of the old names. Look yourself for AAAA records of these names, and for PTR records of their addresses.')
    return @('<h2>What this page is</h2>', "<div class=`"meta`">$(ConvertTo-PageText ($said -join ' '))</div>", '</div></body></html>')
}

# Writes the page from the list as it stands, and names it. Returns its path. A list that cannot be read gives a page that says so.
function Write-DownVerifyPage {
    param([object[]]$Entries, [object[]]$Servers, [string[]]$Doubts, [bool]$Closed)
    $list = @{}
    try {
        $list = Read-GuardFile -Kind 'takedown'
        if ($null -eq $Servers) { $Servers = @(Get-DownServers) }
    }
    catch { $Doubts = @($Doubts) + @("the list of step 17 could not be read ($(Get-GuardProblem -Problem $_))") }
    $html = Get-DownVerifyHtml -List $list -Entries $Entries -Servers $Servers -Doubts @($Doubts | Where-Object { $_ } | Select-Object -Unique) -Closed $Closed
    $path = Write-ReportPage -Name 'HyperV-Node.takedown.html' -Html $html
    Write-ChapterTwoWrapped -Status 'OK' -Text "the page is written: $path"
    return $path
}
