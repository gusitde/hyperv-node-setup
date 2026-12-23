# The page of the migration report (step 6): HyperV-Node.migration.html next to the script. It is
# one file with no script in it and needs no internet. Every text that comes from the record or from
# a server (a VM is named by whoever manages it) is written as text, never as a part of the page.

# A text as the page shows it: every character that could be read as HTML is written as its escape.
function ConvertTo-PageText {
    param($Text)
    return [System.Net.WebUtility]::HtmlEncode("$Text")
}

# The look of the page. A word is broken only when it is longer than its column (a path, an id), and the columns with
# short sentences under their first line keep room for a word.
function Get-MigrationCss {
    return @'
body{font-family:Segoe UI,Arial,sans-serif;margin:0;background:#f5f6f8;color:#1b1f24}
.wrap{max-width:1500px;margin:0 auto;padding:28px 32px 60px}
.kicker{font-size:12px;letter-spacing:.12em;color:#5b6572;font-weight:600}
h1{margin:6px 0 4px;font-size:30px} h2{margin:34px 0 10px;font-size:19px}
.meta{color:#5b6572;font-size:14px}
.tiles{display:flex;gap:14px;flex-wrap:wrap;margin:20px 0}
.tile{background:#fff;border:1px solid #dfe3e8;border-radius:10px;padding:14px 18px;min-width:170px}
.tile .k{font-size:11px;letter-spacing:.1em;color:#5b6572;font-weight:600}
.tile .v{font-size:26px;font-weight:700;margin-top:4px} .tile .s{font-size:12px;color:#5b6572}
table{border-collapse:collapse;width:100%;background:#fff;border:1px solid #dfe3e8;font-size:14px}
th{text-align:left;background:#eef1f5;padding:9px 12px;font-size:12px;letter-spacing:.05em;color:#3b4350}
td{padding:10px 12px;border-top:1px solid #e8ebef;vertical-align:top}
th{white-space:nowrap} td:first-child{min-width:170px} td:nth-child(2){min-width:150px} td:nth-child(8){min-width:190px}
td:nth-child(4){min-width:110px} td:nth-child(6){min-width:140px} td{overflow-wrap:anywhere}
.sub{color:#6a7380;font-size:12px;margin-top:3px} .small{font-size:12.5px}
.num{white-space:nowrap;font-variant-numeric:tabular-nums}
.pill{display:inline-block;padding:2px 9px;border-radius:10px;font-size:12px;font-weight:600}
.ok{background:#dff3e4;color:#17602c} .warn{background:#fde2e0;color:#8a1c13} .info{background:#e1ecfb;color:#1c4f9c}
ol,p{font-size:14px;line-height:1.55}
@media print{body{background:#fff}.wrap{padding:0}}
'@
}

# One tile of the top row: a label, a figure, a line under it.
function Get-MigrationTile {
    param([string]$Label, [string]$Value, [string]$Under)
    return ('<div class="tile"><div class="k">{0}</div><div class="v">{1}</div><div class="s">{2}</div></div>' -f
        (ConvertTo-PageText $Label), (ConvertTo-PageText $Value), (ConvertTo-PageText $Under))
}

# The tiles: the workloads moved, in each direction; the time away; what is on this server now; the path, with the
# cluster that it was proven with. That cluster stands nowhere else on the page: the moves of the record can belong to
# more than one, for example to the old and to the new cluster, and each row names its own nodes.
function Get-MigrationTiles {
    param($Data)
    $work = @($Data.Work)
    $in = @($work | Where-Object { "$($_.Entry.way)" -eq 'to this server' }).Count
    $away = [int](@($work | ForEach-Object { [int]$_.Entry.seconds }) | Measure-Object -Sum).Sum
    $most = [int](@($work | ForEach-Object { [int]$_.Entry.seconds }) | Measure-Object -Maximum).Maximum
    $bytes = [double](@($Data.Rows | Where-Object { $_.Last -and $_.Now -and $_.Now.Here } | ForEach-Object { $_.Now.Bytes }) | Measure-Object -Sum).Sum
    $under = "$in to this server, $($work.Count - $in) to the cluster; $(@($Data.Vms).Count) VM(s)"
    $tiles = @(Get-MigrationTile 'MOVES OF WORKLOADS' "$($work.Count)" $under)
    $tiles += Get-MigrationTile 'TIME AWAY, IN ALL' (Format-MigrationAway $away) "the longest: $(Format-MigrationAway $most)"
    $here = "VMs of the record; their disk files hold $(Format-GB ($bytes / 1GB))"
    $tiles += Get-MigrationTile 'ON THIS SERVER NOW' "$([int]$Data.Here) of $([int]$Data.Read)" $here
    $tiles += Get-MigrationTile 'NOT MOVED OR HALF DONE' "$(@($Data.Other).Count)" 'entries of the record that do not say moved'
    if ($Data.Proof) {
        $with = "with $($Data.Proof.node) of the cluster $($Data.Proof.cluster) on $($Data.Proof.at), $($Data.Proof.method)"
        $tiles += Get-MigrationTile 'THE PATH' "$($Data.Proof.care)" $with
    }
    return ('<div class="tiles">' + ($tiles -join '') + '</div>')
}

# The cards of an entry, one line each: the switch after the move, the MAC address and what became
# of it, the VLAN.
function Get-MigrationCards {
    param($Entry)
    $lines = @()
    foreach ($card in @($Entry.cards | Where-Object { $_ })) {
        $mac = "MAC $($card.mac) (static: it is kept)"
        if ($card.dynamic) { $mac = "MAC $($card.mac) (dynamic: Hyper-V gives another one at the next start)" }
        if (Test-MoveNoMac -Mac "$($card.mac)") { $mac = 'no MAC address yet (Hyper-V gives one at the first start)' }
        $lines += ConvertTo-PageText "$($card.name): switch '$($card.now)', $mac, $($card.vlan)"
    }
    if ($lines.Count -eq 0) { return 'no card on record' }
    return ($lines -join '<br>')
}

# The cells of one row that say what the record holds: the VM, from and to, when, how, away.
function Get-MigrationRecordCells {
    param($Entry)
    $how = "by $($Entry.method)"
    if (-not "$($Entry.method)") { $how = 'the record does not say how' }
    $cells = '<td><b>{0}</b><div class="sub">{1}</div></td>' -f (ConvertTo-PageText $Entry.vm), (ConvertTo-PageText $Entry.id)
    $cells += '<td>{0} &rarr; {1}<div class="sub">{2}</div><div class="sub">into {3}</div></td>' -f (ConvertTo-PageText $Entry.from),
        (ConvertTo-PageText $Entry.to), (ConvertTo-PageText $Entry.way), (ConvertTo-PageText $Entry.folder)
    $cells += '<td class="num">{0}</td>' -f (ConvertTo-PageText $Entry.at)
    $cells += '<td>{0}<div class="sub">it was {1} before</div></td>' -f (ConvertTo-PageText $how), (ConvertTo-PageText $Entry.state)
    $cells += '<td class="num">{0}</td>' -f (Format-MigrationAway $Entry.seconds)
    return $cells
}

# One move as a row of the table.
function ConvertTo-MigrationRow {
    param($Row)
    $now = Get-MigrationNowText -Row $Row
    $size = ''
    if ($Row.Last -and $Row.Now -and $Row.Now.Here) { $size = "its disk files hold $(Format-GB ($Row.Now.Bytes / 1GB))" }
    $notes = @(Get-MigrationNotes -Row $Row | ForEach-Object { ConvertTo-PageText $_ })
    if ($notes.Count -eq 0) { $notes = @('nothing') }
    $cells = Get-MigrationRecordCells -Entry $Row.Entry
    $cells += '<td><span class="pill {0}">{1}</span><div class="sub">{2}</div></td>' -f $now.Kind, (ConvertTo-PageText $now.Text), (ConvertTo-PageText $size)
    $cells += '<td class="small">{0}</td><td class="small">{1}</td>' -f (Get-MigrationCards -Entry $Row.Entry), ($notes -join '<br>')
    return "<tr>$cells</tr>"
}

# The table of the moves, or one sentence when there is none of that kind.
function Get-MigrationTable {
    param([object[]]$Rows, [string]$None)
    if (@($Rows).Count -eq 0) { return "<p>$(ConvertTo-PageText $None)</p>" }
    $head = '<tr><th>VM</th><th>FROM &rarr; TO</th><th>WHEN</th><th>HOW</th><th>AWAY</th><th>WHERE IT IS NOW</th><th>NETWORK</th><th>TO LOOK AT</th></tr>'
    return ('<table>' + $head + (@($Rows | ForEach-Object { ConvertTo-MigrationRow -Row $_ }) -join "`n") + '</table>')
}

# An entry that does not say moved, as a row: the VM, the way, when, and what the record says.
function ConvertTo-MigrationOtherRow {
    param($Row)
    $entry = $Row.Entry
    $now = Get-MigrationNowText -Row $Row
    return ('<tr><td><b>{0}</b></td><td>{1} &rarr; {2}<div class="sub">{3}</div></td><td class="num">{4}</td><td>{5}</td><td>{6}</td></tr>' -f
        (ConvertTo-PageText $entry.vm), (ConvertTo-PageText $entry.from), (ConvertTo-PageText $entry.to), (ConvertTo-PageText $entry.way),
        (ConvertTo-PageText $entry.at), (ConvertTo-PageText $entry.result), (ConvertTo-PageText $now.Text))
}

# The entries that do not say moved: not moved, or left half done.
function Get-MigrationOtherTable {
    param([object[]]$Rows)
    if (@($Rows).Count -eq 0) { return '<p>None: every entry of the record says that its VM arrived.</p>' }
    $head = '<tr><th>VM</th><th>FROM &rarr; TO</th><th>WHEN</th><th>WHAT THE RECORD SAYS</th><th>NOW</th></tr>'
    return ('<table>' + $head + (@($Rows | ForEach-Object { ConvertTo-MigrationOtherRow -Row $_ }) -join "`n") + '</table>')
}

# The part that says how the moves are made and what this page is.
function Get-MigrationHow {
    param($Cfg)
    $verify = 'SHA-256 (each copy is read back)'
    if ("$($Cfg.CopyVerify)" -eq 'size') { $verify = 'their size only' }
    return @"
<h2>How a move is made</h2>
<ol><li><b>by copy</b> (Windows does not move a VM directly between the two servers): the VM is shut down, or was off; its files are
copied and compared; it is registered at the destination with the identity it had and started again when it ran before; only then is it
taken off the source. The setting CopyVerify says how copies are compared; now it says: $(ConvertTo-PageText $verify). Its old disk
files at the source stay there unless the typed yes of the run asked to delete them. After a yes a file can still stay: it could not be
deleted, the copies were compared by their size only, or the VM did not start at the destination. The column TO LOOK AT names the
old files that stayed.</li>
<li><b>live</b>: the VM moved while it ran, with its disks, by Hyper-V's own move.</li></ol>
<h2>What this page is</h2>
<p>It is made from the record of the moves that step 5 keeps next to the script, and from a read of this server at the time above.
No other server was asked, and nothing was changed. A VM that was chosen and then not confirmed is not in the record, so it is not
on this page. Times are the time of this server. Keep this page with the records of the migration; step 6 writes it again at any time.</p>
"@
}

# The whole page as text.
function Get-MigrationPageHtml {
    param($Data, $Cfg)
    $work = @($Data.Moved | Where-Object { -not (Test-MigrationTrip -Entry $_.Entry) })
    $trips = @($Data.Moved | Where-Object { Test-MigrationTrip -Entry $_.Entry })
    $title = "Migration report of $($Data.Computer)"
    $meta = "Made on $($Data.Made) by Setup-HyperVNode $script:ScriptVersion, as $(Get-CurrentAccount)."
    $parts = @('<!DOCTYPE html>', '<html lang="en"><head><meta charset="utf-8">', "<title>$(ConvertTo-PageText $title)</title>")
    $parts += "<style>$(Get-MigrationCss)</style></head><body><div class=`"wrap`">"
    $parts += '<div class="kicker">HYPER-V NODE SETUP &middot; MIGRATION REPORT</div>'
    $parts += "<h1>$(ConvertTo-PageText $title)</h1><div class=`"meta`">$(ConvertTo-PageText $meta)</div>"
    $parts += Get-MigrationTiles -Data $Data
    $parts += '<h2>Workloads moved</h2>' + (Get-MigrationTable -Rows $work -None 'No workload is on record as moved.')
    $parts += '<h2>Not moved, or left half done</h2>' + (Get-MigrationOtherTable -Rows $Data.Other)
    $parts += '<h2>The moves of the test VM (the proof of the path)</h2>' + (Get-MigrationTable -Rows $trips -None 'No move of a test VM is on record.')
    $parts += Get-MigrationHow -Cfg $Cfg
    $parts += '</div></body></html>'
    return ($parts -join "`n")
}

# Writes the page. Returns its path. Throws when it cannot be written.
function Write-MigrationPage {
    param($Data, $Cfg)
    $out = Get-OutputPath -Name 'HyperV-Node.migration.html'
    [System.IO.File]::WriteAllText($out, (Get-MigrationPageHtml -Data $Data -Cfg $Cfg), (New-Object System.Text.UTF8Encoding $true))
    return $out
}
