# The pages that chapter 2 writes after an assessment (task 13.6): what the tasks of a step read, as lines that
# read OK, MISSING or NOT CHECKED, each with what was found and what sets it right. One file each, with no script in
# it, and no internet is needed. Every text that was read from a server, a switch or a cloud is written as text,
# never as a part of the page (ConvertTo-PageText). The look is the one of the migration report
# (HyperVNode/Report/MigrationPage.ps1).

# The look of these pages on top of the look of the migration report: that one gives its first two columns a
# width of their own, which its table needs and these tables do not. Here every column is as wide as what it
# holds, and a long address may break, so that a table with many columns fits a small screen. The mark of a result
# never breaks: on a small screen NOT CHECKED would else be cut inside a word.
function Get-ReportCss {
    return 'td:first-child,td:nth-child(2),td:nth-child(8){min-width:0} td{overflow-wrap:anywhere} .pill{white-space:nowrap}'
}

# The mark of a result: green for OK, red for MISSING, blue for a line that was not checked.
function Get-ReportPill {
    param([string]$Result)
    $class = @{ 'OK' = 'ok'; 'MISSING' = 'warn' }["$Result"]
    if (-not $class) { $class = 'info' }
    return "<span class=`"pill $class`">$(ConvertTo-PageText $Result)</span>"
}

# The lines of one part as a table: id, requirement, result, what was found, what sets it right.
function Get-ReportLinesTable {
    param($Lines)
    $rows = @($Lines | Where-Object { $_ } | ForEach-Object {
            $first = "<td class=`"num`">$(ConvertTo-PageText "$($_.Id)")</td><td>$(ConvertTo-PageText "$($_.Requirement)")</td>"
            $last = "<td>$(ConvertTo-PageText "$($_.Found)")</td><td class=`"small`">$(ConvertTo-PageText "$($_.Do)")</td>"
            "<tr>$first<td>$(Get-ReportPill "$($_.Result)")</td>$last</tr>"
        })
    $head = '<tr><th>ID</th><th>REQUIREMENT</th><th>RESULT</th><th>WHAT WAS FOUND</th><th>WHAT SETS IT RIGHT</th></tr>'
    return "<table>$head$($rows -join '')</table>"
}

# Rows that a task showed as a table (the hardware, the ports and what they hear), as a table of the page. ''
# when there are none.
function Get-ReportFactsTable {
    param($Rows)
    $list = @($Rows | Where-Object { $_ })
    if ($list.Count -eq 0) { return '' }
    $names = @($list[0].PSObject.Properties.Name)
    $head = @($names | ForEach-Object { "<th>$(ConvertTo-PageText "$_".ToUpperInvariant())</th>" }) -join ''
    $body = foreach ($row in $list) {
        '<tr>' + (@($names | ForEach-Object { "<td>$(ConvertTo-PageText "$($row.$_)")</td>" }) -join '') + '</tr>'
    }
    return "<table style=`"margin-top:12px`"><tr>$head</tr>$(@($body) -join '')</table>"
}

# The verdict of a page from its lines: ready ($Good: the word of this page for it), not ready (a line is missing), or open (a line was
# not checked).
function Get-ReportVerdict {
    param($Lines, [string]$Good = 'ready')
    $missing = @($Lines | Where-Object { "$($_.Result)" -eq 'MISSING' }).Count
    $open = @($Lines | Where-Object { "$($_.Result)" -notin 'OK', 'MISSING' }).Count
    if ($missing -gt 0) { return @{ Word = 'not ready'; Class = 'warn'; Text = "$missing line(s) must be set right first" } }
    if ($open -gt 0) { return @{ Word = 'open'; Class = 'info'; Text = "$open line(s) could not be checked" } }
    return @{ Word = $Good; Class = 'ok'; Text = 'every line reads OK' }
}

# The tiles of the top row: the verdict, and how many lines read OK, MISSING and NOT CHECKED. $Open: what a line that
# reads NOT CHECKED is on this page. $Good: the word for a page whose every line reads OK.
function Get-ReportTiles {
    param($Lines, [string]$Open = 'could not be read', [string]$Good = 'ready')
    $all = @($Lines | Where-Object { $_ })
    $verdict = Get-ReportVerdict -Lines $all -Good $Good
    $count = { param($Word) @($all | Where-Object { "$($_.Result)" -eq $Word }).Count }
    $tile = { param($Key, $Value, $Under) "<div class=`"tile`"><div class=`"k`">$Key</div><div class=`"v`">$Value</div><div class=`"s`">$Under</div></div>" }
    $tiles = @(& $tile 'RESULT' "<span class=`"pill $($verdict.Class)`">$(ConvertTo-PageText $verdict.Word)</span>" (ConvertTo-PageText $verdict.Text))
    $tiles += & $tile 'LINES OK' (& $count 'OK') "of $($all.Count) line(s)"
    $tiles += & $tile 'MISSING' (& $count 'MISSING') 'to set right'
    $tiles += & $tile 'NOT CHECKED' ($all.Count - (& $count 'OK') - (& $count 'MISSING')) (ConvertTo-PageText $Open)
    return "<div class=`"tiles`">$($tiles -join '')</div>"
}

# One part of a page: its title, what it is, its lines and the rows that the task showed.
function Get-ReportPartHtml {
    param($Part)
    $html = "<h2>$(ConvertTo-PageText "$($Part.Title)")</h2>"
    if ("$($Part.Note)") { $html += "<div class=`"meta`">$(ConvertTo-PageText "$($Part.Note)")</div>" }
    if (@($Part.Lines | Where-Object { $_ }).Count -gt 0) { $html += Get-ReportLinesTable -Lines $Part.Lines }
    return $html + (Get-ReportFactsTable -Rows $Part.Rows)
}

# The whole page as text. $Page: @{ Kind; Title; Meta }, Open when a line that reads NOT CHECKED is on this page not
# only one that could not be read, and Good when a page whose every line reads OK says more than ready. $Parts: @{
# Title; Note; Lines; Rows } each.
function Get-ReportPageHtml {
    param($Page, $Parts)
    $open = 'could not be read'
    if ("$($Page.Open)") { $open = "$($Page.Open)" }
    $good = 'ready'
    if ("$($Page.Good)") { $good = "$($Page.Good)" }
    $lines = @($Parts | ForEach-Object { @($_.Lines) } | Where-Object { $_ })
    $html = @('<!DOCTYPE html>', '<html lang="en"><head><meta charset="utf-8">', "<title>$(ConvertTo-PageText "$($Page.Title)")</title>")
    $html += "<style>$(Get-MigrationCss)$(Get-ReportCss)</style></head><body><div class=`"wrap`">"
    $html += "<div class=`"kicker`">HYPER-V NODE SETUP &middot; $(ConvertTo-PageText "$($Page.Kind)")</div>"
    $html += "<h1>$(ConvertTo-PageText "$($Page.Title)")</h1><div class=`"meta`">$(ConvertTo-PageText "$($Page.Meta)")</div>"
    $html += Get-ReportTiles -Lines $lines -Open $open -Good $good
    $html += @($Parts | ForEach-Object { Get-ReportPartHtml -Part $_ })
    $html += '<h2>What this page is</h2><div class="meta">The lines of one run of the wizard, as it read them: nothing was changed by '
    $html += 'reading. A line that reads MISSING says what sets it right; a line that reads NOT CHECKED ' + (ConvertTo-PageText $open) + ', and is never '
    $html += 'counted as OK. Run the step again after a change: the page is written anew.</div></div></body></html>'
    return ($html -join "`n")
}

# Opens pages in the browser where this server has a desktop and the session can ask; elsewhere they are only
# named. The page is handed to the desktop (explorer.exe), as the pages of chapter 1 are.
function Show-ReportPages {
    param([string[]]$Paths)
    if (-not ((Test-CanAsk) -and (Test-DesktopDialog))) { return }
    foreach ($path in @($Paths | Where-Object { $_ })) {
        try { Start-Process -FilePath (Join-Path "$env:SystemRoot" 'explorer.exe') -ArgumentList "`"$path`"" } catch { $null = $_ }
    }
}

# Writes a page next to the script. Returns its path. Throws when it cannot be written.
function Write-ReportPage {
    param([string]$Name, [string]$Html)
    $out = Get-OutputPath -Name $Name
    [System.IO.File]::WriteAllText($out, $Html, (New-Object System.Text.UTF8Encoding $true))
    return $out
}
