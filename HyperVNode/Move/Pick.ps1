# The VMs to move are marked in a list, never typed: a window with check boxes where the server has
# a desktop, else a list in the console that is marked with keys. A long console list is shown in
# pages; the marks are kept from page to page.

$script:MarkPageSize = 30

# One VM as its line in the list to mark: its whole name (a cut name could look like another VM),
# where it is, its state, what its disks hold, its switches.
function Format-MoveLine {
    param($Row)
    $line = '{0,-28} {1,-12} {2,-8} {3,9}   {4}' -f $Row.name, $Row.computer, $Row.state, (Format-GB $Row.usedGB), $Row.switches
    return $line.TrimEnd()
}

# One VM that can move, as its row in the table.
function ConvertTo-MoveTableRow {
    param($Row)
    $role = 'no'
    if ($Row.clustered) { $role = 'yes' }
    $note = ''
    if ($Row.PSObject.Properties['note']) { $note = "$($Row.note)" }
    return [pscustomobject]@{ VM = $Row.name; On = $Row.computer; State = $Row.state; Disks = (Format-GB $Row.usedGB)
        'Memory GB' = (Format-Number $Row.memNeedGB 1); Switch = $Row.switches; 'Cluster role' = $role; Note = $note }
}

# One VM with its reasons, as a line of its own, and what can be done about them.
function Write-MoveReasonLines {
    param($Entry)
    Write-Line 'INFO' "$($Entry.Row.name) on $($Entry.Row.computer): $(@($Entry.Why) -join '; ')"
    $steps = @(Get-MoveReasonSteps -Why @($Entry.Why))
    if ($steps.Count -gt 0) { Write-Line 'INFO' "$($Entry.Row.name): what you can do: $($steps -join '; ')." }
}

# The lists of a flow: the VMs that can be marked, the ones among them that have a warning ($Warn),
# and the VMs that cannot move as they are because of a critical finding ($Cannot), each with its
# reasons. $Warn and $Cannot hold @{ Row; Why } each. A reason is a whole sentence, often longer
# than the window is wide: each such VM is a line of its own, not a row of a table (a table breaks
# a long text in the middle of its columns: seen on a real server).
function Write-MoveLists {
    param([object[]]$Can, [object[]]$Cannot, [object[]]$Warn = @())
    Write-Section 'VMS THAT CAN MOVE'
    if (@($Can).Count -eq 0) { Write-Line 'INFO' 'None.' }
    Write-Table (@($Can | Where-Object { $_ }) | ForEach-Object { ConvertTo-MoveTableRow -Row $_ })
    $warned = @($Warn | Where-Object { $_ })
    if ($warned.Count -gt 0) {
        Write-Section 'CAN BE MARKED, WITH A WARNING'
        Write-Line 'INFO' 'A warning keeps no VM out of the list: each marked VM is checked again on its own before anything is changed for it.'
        foreach ($w in $warned) { Write-MoveReasonLines -Entry $w }
    }
    $stopped = @($Cannot | Where-Object { $_ })
    if ($stopped.Count -eq 0) { return }
    Write-Section 'CANNOT MOVE AS THEY ARE'
    foreach ($s in $stopped) { Write-MoveReasonLines -Entry $s }
}

# Writes one page of the list to mark: its lines with their keys, and, when the list has more pages
# than one, where this page is and how many lines are marked in all.
function Write-MarkPage {
    param($State)
    $first = $State.Page * $State.Size
    $last = [math]::Min($first + $State.Size, $State.Lines.Count) - 1
    $keys = @(1..($last - $first + 1) | ForEach-Object { Get-PortKey $_ })
    $marked = @($State.Marked | Where-Object { $_ -ge $first -and $_ -le $last } | ForEach-Object { $_ - $first })
    Write-MarkList -Lines @($State.Lines[$first..$last]) -Keys $keys -Marked $marked -Max $State.Max
    if ($State.Guard) { Write-Host ('  ' + (Get-MoveMarkStatus -Guard $State.Guard -Marked @($State.Marked))) }
    $pages = [int][math]::Ceiling($State.Lines.Count / [double]$State.Size)
    if ($pages -le 1) { return }
    Write-Host ("  Page $($State.Page + 1) of ${pages}: lines $($first + 1) to $($last + 1) of $($State.Lines.Count). " +
        "> next page, < page before. Marked on all pages: $($State.Marked.Count).")
}

# What one key does on a page: > and < turn the page, the key of a line marks or unmarks it. The
# marks are numbers of lines in the whole list, so they stay when the page turns. With the rules of
# a list of VMs ($State.Guard), a line that cannot be marked, or that would overfill this server,
# is not marked: a WARN line says why.
function Set-MarkPageKey {
    param($State, [string]$Char)
    $pages = [int][math]::Ceiling($State.Lines.Count / [double]$State.Size)
    if ($Char -eq '>') { $State.Page = [math]::Min($State.Page + 1, $pages - 1); return }
    if ($Char -eq '<') { $State.Page = [math]::Max($State.Page - 1, 0); return }
    $first = $State.Page * $State.Size
    $onPage = [math]::Min($State.Size, $State.Lines.Count - $first)
    $keys = @(1..$onPage | ForEach-Object { Get-PortKey $_ })
    $at = [array]::IndexOf([string[]]$keys, $Char.ToLowerInvariant())
    if ($at -lt 0) { return }
    $line = $first + $at
    if ($State.Marked -contains $line) { $State.Marked.Remove($line); return }
    $no = ''
    if ($State.Guard) { $no = "$((Get-MoveMarkAnswer -Guard $State.Guard -Index $line -Marked @($State.Marked)).Text)" }
    if (-not $no -and $State.Marked.Count -ge $State.Max) { $no = "At most $($State.Max) can be marked: unmark one first." }
    if ($no) { Write-Line 'WARN' $no; return }
    $null = $State.Marked.Add($line)
}

# The console list in pages of 30 lines. Each line of a page has a key (1-9, then a-u): the key
# marks or unmarks it, > and < turn the page, Enter takes the marked lines of all pages, Esc cancels.
# Returns @{ Indexes; Cancelled; Shown }: Shown is $false when this console cannot read keys.
function Show-MarkPages {
    param([string[]]$Lines, [int]$Max, $Guard = $null)
    if (@($Lines).Count -eq 0 -or -not (Test-CanReadKey)) { return @{ Indexes = @(); Cancelled = $false; Shown = $false } }
    $state = @{ Page = 0; Size = $script:MarkPageSize; Lines = @($Lines); Max = $Max; Marked = (New-Object System.Collections.ArrayList); Guard = $Guard }
    while ($true) {
        Write-MarkPage -State $state
        $k = Read-Key
        if ("$($k.Key)" -eq 'Escape') { return @{ Indexes = @(); Cancelled = $true; Shown = $true } }
        if ("$($k.Key)" -eq 'Enter' -and $state.Marked.Count -ge 1) {
            return @{ Indexes = @($state.Marked | Sort-Object); Cancelled = $false; Shown = $true }
        }
        if ("$($k.Key)" -eq 'Enter') { Write-Line 'WARN' 'Mark at least one line.'; continue }
        Set-MarkPageKey -State $state -Char "$($k.KeyChar)"
    }
}

# Has the VMs to move marked. The list holds every VM: $Rows can be marked (the ones in $Warn carry
# their warning), the VMs of $Blocked (a critical finding each) are listed after them and cannot be
# marked. With $Budget (this server is the destination) the marked VMs are added up, and a mark
# that would overfill this server is refused. Returns @{ Code; Rows }: Code 0 with the marked rows
# in the order of the list, 1 when there is nothing to mark or nothing to mark with (no window and
# no console that reads keys; the FAIL line says which), 2 when the marking was cancelled.
function Select-MoveVMs {
    param([object[]]$Rows, [string]$Title, [object[]]$Blocked = @(), [object[]]$Warn = @(), $Budget = $null)
    $all = @($Rows | Where-Object { $_ })
    if ($all.Count -eq 0) { Write-Line 'FAIL' 'There is no VM to mark. Nothing was moved.'; return @{ Code = 1; Rows = @() } }
    $guard = New-MoveMarkGuard -Can $all -Blocked $Blocked -Warn $Warn -Budget $Budget
    $label = 'Mark the VMs to move. They move one at a time, in the order of the list; each is checked and asked again on its own.'
    $r = Show-VmMarkDialog -Title $Title -Label $label -Guard $guard
    if (-not $r.Shown) {
        Write-Host ''
        Write-Host ('  ' + (ConvertTo-ShownText "$Title. $label")) -ForegroundColor White
        $r = Show-MarkPages -Lines $guard.Lines -Max $all.Count -Guard $guard
    }
    if (-not $r.Shown) {
        Write-Line 'FAIL' ('The VMs are marked in a list, never typed, and this session can show neither a window nor a list that reads keys. ' +
            'Start the wizard at the console of the server. Nothing was moved.')
        return @{ Code = 1; Rows = @() }
    }
    if ($r.Cancelled -or @($r.Indexes).Count -eq 0) {
        Write-Line 'INFO' 'No VM was marked. Nothing was moved.'
        return @{ Code = 2; Rows = @() }
    }
    return @{ Code = 0; Rows = @($r.Indexes | Sort-Object | Where-Object { [int]$_ -lt $all.Count } | ForEach-Object { $all[[int]$_] }) }
}

# The first two sentences of the WARN line "Microsoft and live moves": what Microsoft supports.
$script:MoveLiveWords = @('Microsoft does not support live migration between Windows Server and Azure Local, in either direction.',
    'Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all.')

# What is said under the question for a pair of servers that moves VMs by copy.
$script:MoveCopyWords = @('Windows does not move a VM directly between this server and this cluster (two editions of Windows): a VM is moved by copy.',
    'A VM that runs is shut down by its own shut-down, copied, and started again at the other side: it is away for as long as the copy takes.',
    'A no leaves every running VM of this run where it is; a VM that is off is moved as it is.')

# The live question, asked once per run: whether running VMs are moved although Microsoft does not
# support it. Returns 'yes', 'no', or '' when no row is Running (nothing is asked then: a VM that is
# off is moved as it is).
function Confirm-LiveMoves {
    param([object[]]$Rows, [switch]$Copy)
    if (@($Rows | Where-Object { $_ -and "$($_.state)" -eq 'Running' }).Count -eq 0) { return '' }
    if ($Copy) {
        if (Read-YesNo -Question 'Shut running VMs down for their move?' -Why $script:MoveCopyWords) { return 'yes' }
        return 'no'
    }
    $why = @($script:MoveLiveWords) + @('A no leaves every running VM of this run where it is; a VM that is off is moved as it is.')
    if (Read-YesNo -Question 'Move running VMs although Microsoft does not support it?' -Why $why) { return 'yes' }
    return 'no'
}

# The confirmation for one VM on a cluster where Azure Local's cloud layer runs: the typed word yes
# that the VM was not made in Azure, with the risk in Microsoft's words. Returns $true for yes.
function Confirm-NotAzureVM {
    param($Row)
    $name = "$($Row.name)"
    $why = @(("Microsoft lists as unsupported for Azure Local VMs (VMs made in Azure): 'Live migrate a VM from one cluster to another' and " +
            "'Storage live migration on a VM'."),
        "Microsoft: 'Performing these operations can lead to Azure Local VMs becoming unmanageable from the Azure portal.'",
        ("Microsoft: 'Currently, conversion of an Azure Arc-enabled server or an unmanaged VM to an Azure Local VM isn't supported.' A VM " +
            'made in Azure that is moved here cannot be made an Azure Local VM again.'),
        "This server cannot see which VMs were made in Azure. Type yes only when you know that $name was not.")
    return (Read-TypedYes -Question "$name was NOT made in Azure: move it?" -Why $why)
}
