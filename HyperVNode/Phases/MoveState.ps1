# Step 5: the run and what its page says before anything can be chosen: the warnings of this run,
# whether the path is proven, where the test VM is, and what an earlier run left half done.

# The run of step 5: what every flow of it shares.
#   Cfg, Link              the settings and the link with the cluster (read at the start)
#   Cluster, ClusterAddress  the cluster's name, and the name its commands are sent to (-Cluster)
#   Nodes, Others          the usable nodes, and the others with the reason (@{ Name; Why })
#   Record                 the record of the moves (Read-MoveRecord)
#   Account, Gap, Cloud    Get-MoveAccountBlock, Get-MoveBuildGap, Get-MoveCloudSign
#   Live, LiveAt           the answer to the live question of this run ('yes', 'no', '') and its time
#   Keep                   the old disk files of a move by copy stay at the source: true unless the typed yes of Confirm-KeepOldFiles;
#                          false for the wizard's own test VM
#   Method                 how this pair of servers moves VMs when it is known: copy, live, or ''
#   Cpu                    the processors read in this run, by computer
#   Results, Ended         the end table, and why the list ended ('' while it goes on)
#   CardNotes              the lines for the cards whose switch name the destination lacked (Get-MoveCardFates)
#   NoCare                 flow O: the VMs left on a node without the cluster's care whose entry is closed (Set-MoveRunNote)
#   InSwitches             flow I: '<node>|<switch name>' -> the switch of this server for such cards, '' = not connected
#   InBack                 flow I: '<id>|<card key>' -> the switch here that a card left not connected goes back on (Move/CardBack.ps1)
#   Left                   what an earlier run left half done (Get-MoveLeftRows)
#   Repaired               the broken copies repaired in this run (Close-MoveBrokenRepaired), for the note of the step
#   Unproven               flows I and O: the time of the yes to moving although the path is not proven (Get-MoveFlowGate), else ''
#   Proving, LastCtx       flow T: this run is the proof (its test VM is being moved); the context of the VM that flow I moved last
function New-MoveRun {
    param($Cfg)
    return @{ Cfg = $Cfg; Link = $null; Cluster = ''; ClusterAddress = ''; Nodes = @(); Others = @(); Record = $null
        Account = @{ Why = ''; Unread = '' }; Gap = $null; Cloud = @{ State = 'no'; Yes = @(); Unread = @() }; Live = ''; LiveAt = ''; Method = ''
        Unproven = ''; Proving = $false; LastCtx = $null; Keep = $true; CardNotes = @(); InSwitches = @{}; InBack = @{}; NoCare = @(); Repaired = 0
        Cpu = @{}; Results = @(); Ended = ''; Left = @(); HostLabel = "$env:COMPUTERNAME".ToUpperInvariant(); HostFqdn = '' }
}

# The facts of this run that the warnings and the flows need: the account, the Windows builds and
# the cloud layer of the cluster.
function Read-MoveRunFacts {
    param($Run)
    $Run.Account = Get-MoveAccountBlock
    $Run.Gap = Get-MoveBuildGap -Nodes $Run.Nodes
    $Run.Cloud = Get-MoveCloudSign -Nodes $Run.Nodes
}

# The text of the WARN line "Azure Local's cloud layer", or '' when it does not apply.
function Get-MoveCloudText {
    param($Cloud)
    $first = "Azure Local's cloud layer (MOC) runs on this cluster (the service wssdagent is on $(@($Cloud.Yes) -join ', '))."
    if ($Cloud.State -eq 'unread') {
        $first = ("It could not be read whether Azure Local's cloud layer (MOC) runs on this cluster ($(@($Cloud.Unread)[0])): it is taken as " +
            'running.')
    }
    elseif ($Cloud.State -ne 'yes') { return '' }
    return ("$first Microsoft does not support moving an Azure Local VM (one made in Azure) out of its cluster or moving its storage: such a " +
        'VM can become unmanageable from Azure, and there is no supported way to turn a moved VM back into an Azure Local VM. This server ' +
        'cannot see which VMs were made in Azure. VMs of AKS on this cluster may not be known by their name: check each VM before you mark it.')
}

# The WARN and INFO lines of this run, each only when it applies, in this order: this server is older
# than the cluster, Azure Local's cloud layer, the signed-in account, a repair that was not safe.
function Write-MoveWarnings {
    param($Run)
    $gap = $Run.Gap
    if ($gap) {
        Write-Line 'WARN' ("This server runs Windows build $($gap.Here), older than $($gap.Node) (build $($gap.Build)). Microsoft warns that older " +
            "cluster commands may not manage a newer cluster. A VM's cluster role is therefore only removed or made from here after 'Prove the " +
            "path' has shown it with the test VM.")
    }
    $cloud = Get-MoveCloudText -Cloud $Run.Cloud
    if ($cloud) { Write-Line 'WARN' $cloud }
    if ($Run.Account.Why) {
        Write-Line 'INFO' ("Your account $(Get-CurrentAccount) $($Run.Account.Why): Active Directory never lets a server act for it. 'Prove the path' " +
            "and 'Move VMs from the cluster to this server' need that and do not run with it; 'Move VMs from this server to the cluster' does.")
    }
    elseif ($Run.Account.Unread) {
        Write-Line 'WARN' ("It could not be read whether your account can be delegated ($($Run.Account.Unread)). If a move fails with " +
            '0x8009030E, that is the likely cause.')
    }
    $repair = Get-MoveNoRepair -Run $Run
    if ($repair) {
        Write-Line 'WARN' ("On $repair, repairing Hyper-V's report for a move with $($Run.Record.Repair.node) changed the running VM. The wizard does " +
            'not repair cards on this cluster any more: a VM whose card needs another switch, or must be disconnected, is not moved.')
    }
}

# Whether the path is proven for this cluster: with which node, when, and what the cluster's care came to.
function Write-MoveProofState {
    param($Run)
    $proof = $Run.Record.Proof
    if (-not (Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster)) {
        $also = ''
        if ($proof) { $also = " (the record proves it for $($proof.cluster), another cluster)" }
        Write-Line 'INFO' "The path is not proven yet for $($Run.Cluster)$also`: 'Prove the path' makes a test VM in the cluster and moves it to this server."
        return
    }
    $care = "the cluster's care was not tried with the test VM"
    if ($proof.care -eq 'proven') { $care = 'the cluster let the test VM go' }
    if ($proof.care -eq 'failed') { $care = "the cluster's care failed: $($proof.careWhy)" }
    Write-Line 'INFO' "The path is proven with $($proof.node) ($($proof.cluster)) on $($proof.at); $care."
}

# The line about a test VM of a proof that did not end ($Where: Find-MoveVM for the trip), as
# @{ Status; Text }, or $null when it is on this server alone: a computer that could not be asked, a
# twin, or the node it is on.
function Get-MoveTripLine {
    param($Trip, $Where)
    $places = @(Get-MovePlaces -Where $Where)
    $unread = @($Where.Unread | Where-Object { $_ }) -join ', '
    if ($unread) {
        $text = ("The test VM of a proof that did not end is $(Get-MoveWhereText -Where $Where); not asked: $unread. 'Prove the path' goes on " +
            "once $unread can be asked.")
        return @{ Status = 'WARN'; Text = $text }
    }
    if ($places.Count -gt 1) {
        return @{ Status = 'WARN'; Text = "The test VM is registered $(Get-MovePlacesText -Places $places): a twin. Two copies of one VM must never run." }
    }
    if (-not $Where.Here -and $places.Count -eq 1) {
        return @{ Status = 'INFO'; Text = "The test VM is on $($places[0]) since $($Trip.at), a proof that did not end: 'Prove the path' brings it back." }
    }
    return $null
}

# The text that says the proof of the path is of an earlier test VM, or '': the proof of this cluster
# names the id of its test VM, and the test VM of that name on this server now has another id (it was
# made again). Not a stop: the path was proven, but not with the test VM that is here now. A proof
# without an id (an older record), or no test VM of that name here, says nothing.
function Get-MoveProofStaleText {
    param($Run, [object[]]$Here)
    $proof = $Run.Record.Proof
    if (-not (Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster) -or -not "$($proof.vmId)") { return '' }
    $now = @($Here | Where-Object { "$($_.name)" -eq "$($Run.Cfg.VMName)" } | ForEach-Object { ConvertTo-MoveId -Id "$($_.id)" })
    if ($now.Count -eq 0 -or $now -contains "$($proof.vmId)") { return '' }
    return ("The proof of the path (with $($proof.node) on $($proof.at)) is of an earlier test VM (id $($proof.vmId)): the test VM " +
        "$($Run.Cfg.VMName) on this server has the id $($now[0]) now, it was made again. Run 'Prove the path' again before you rely on the proof.")
}

# The VMs on this server that the record says came from the cluster, without the test VM that a proof of the path made.
# A VM that came from a node which is not in the cluster of this run stands in a line of its own, with that node.
function Write-MoveCameState {
    param($Run, [object[]]$Here)
    $own = @(); $other = @()
    foreach ($vm in $Here) {
        $entry = Get-MoveOrigin -Record $Run.Record -Id "$($vm.id)"
        if (-not $entry -or $entry.test) { continue }
        if (Test-MoveFromHere -Run $Run -Entry $entry) { $own += "$($vm.name)" }
        else { $other += "$($vm.name) ($(("$($entry.from)" -split '\.')[0]))" }
    }
    if ($own.Count -gt 0) { Write-Line 'INFO' "On this server from the cluster (the record says so): $($own -join ', ')" }
    if ($other.Count -gt 0) { Write-Line 'INFO' "On this server from a node that is not in $($Run.Cluster) (the record says so): $($other -join ', ')" }
}

# The test VM of a proof of an earlier version that did not end: the node it is on (with a node that
# could not be asked, and a twin). A proof that names an earlier test VM. And the VMs from the cluster.
function Write-MoveVMsState {
    param($Run)
    $trip = Get-MoveTestTrip -Record $Run.Record
    try { $here = @(Get-MoveNames -Fqdn '') } catch { Write-Line 'WARN' "The VMs of this server could not be read: $(Get-MoveErrorLine $_)"; return }
    $line = $null
    if ($trip) { $line = Get-MoveTripLine -Trip $trip -Where (Find-MoveVM -Id "$($trip.id)" -Nodes $Run.Nodes) }
    if ($line) { Write-Line $line.Status $line.Text }
    $stale = Get-MoveProofStaleText -Run $Run -Here $here
    if ($stale) { Write-Line 'WARN' $stale }
    Write-MoveCameState -Run $Run -Here $here
    $bare = @(Get-MoveNoCareEntries -Record $Run.Record | ForEach-Object {
            "$($_.vm) on $($_.to) since its move of $($_.at) ($("$($_.result)" -replace "^moved, without the cluster's care: ", ''))" })
    if ($bare.Count -gt 0) { Write-Line 'INFO' "On a node WITHOUT the cluster's care (the record says so): $($bare -join '; ')" }
}

# The state of step 5, read now: the proof, the test VM, the VMs from the cluster, and what was
# left half done (Run.Left; in a session that can ask, the entries that are settled are written), and
# every move by copy that was broken off, with its repairs (Invoke-MoveBroken).
function Read-MoveState {
    param($Run)
    Write-Section 'STATE'
    Write-MoveProofState -Run $Run
    Write-MoveVMsState -Run $Run
    $Run.Left = @(Get-MoveLeftRows -Run $Run)
    Write-MoveLeft -Run $Run -Rows $Run.Left
    Invoke-MoveBroken -Run $Run
}

# The WARN line of an open entry whose VM, or whose role, cannot be read on its node: what could not
# be read, the first line of the error, and when to choose step 5 again.
function Get-MoveLeftUnreadText {
    param([string]$Said, [string]$Why, [string]$Again)
    return "${Said}: $("$Why".TrimEnd('.')). Choose step 5 again once $Again."
}

# An open entry whose VM is on a node without a cluster role: offered as "Finish what was left", and
# nothing else is offered while it stands. Not while this server makes no cluster role (its Windows
# is older than the cluster's and the care was not proven from here, Get-MoveCareGapText): the line
# then names the command to run on the node, and it locks nothing.
function Set-MoveLeftNoCare {
    param($Run, $Row, [string]$Node, $Vm)
    $e = $Row.Entry
    $Row.Why = ("$($e.vm) is on $Node WITHOUT the cluster's care since its move of $($e.at) ($($Vm.State)): the cluster does not restart it " +
        'when its node fails.')
    $gap = Get-MoveCareGapText -Run $Run -Id "$($e.id)" -Node $Node
    if ($gap) {
        $Row.Why += " $($gap.Substring(0, 1).ToUpperInvariant())$($gap.Substring(1)), then choose step 5 again."
        return $Row
    }
    $Row.Offer = $true; $Row.Lock = $true
    return $Row
}

# One open entry whose VM was found on a usable node: what it is there, read now. A VM or a role that
# cannot be read gets a WARN line that says what to do, and locks nothing.
function Get-MoveLeftOnNode {
    param($Run, $Row, [string]$Node)
    $e = $Row.Entry
    $fqdn = "$(@($Run.Nodes | Where-Object { "$($_.Name)" -eq $Node })[0].Fqdn)"
    try { $vm = Get-MoveVM -Id "$($e.id)" -Fqdn $fqdn }
    catch { $Row.Why = Get-MoveLeftUnreadText -Said "$($e.vm) could not be read on $Node" -Why (Get-MoveErrorLine $_) -Again 'it can be read'; return $Row }
    $Row.Where = $Node
    if ("$(@($vm.OperationalStatus)[0])" -ne 'Ok') {
        $Row.Why = "$($e.vm) is on $Node, and Hyper-V reports '$($vm.Status)' for it: wait, then start step 5 again."; $Row.Lock = $true; return $Row
    }
    $role = Get-MoveRoleState -Cluster $Run.ClusterAddress -Id "$($e.id)" -Vm $vm
    if ($role.State -eq 'unknown') {
        $said = "$($e.vm) is on $Node, and whether the cluster cares for it could not be read"
        $Row.Why = Get-MoveLeftUnreadText -Said $said -Why $role.Why -Again 'its role can be read'
        return $Row
    }
    if ($role.State -eq 'none') { return (Set-MoveLeftNoCare -Run $Run -Row $Row -Node $Node -Vm $vm) }
    $Row.Level = 'INFO'
    if ("$($e.way)" -eq 'to the cluster') { $Row.Why = "$($e.vm) is on $Node under the cluster's care."; $Row.Update = 'role made'; return $Row }
    if ("$($e.result)" -eq 'removing role') {
        $Row.Why = "$($e.vm) still has its cluster role: the run ended before the role was removed."
        $Row.Update = 'not moved: the run ended before its role was removed'; return $Row
    }
    $Row.Why = "$($e.vm) has its cluster role again."; $Row.Update = 'role made again'
    return $Row
}

# One open entry, looked for now. Returns @{ Entry; Where; Why; Offer; Lock; Level; Update }: Why
# is the line of the page, Offer: "Finish what was left" can put it under the cluster's care again,
# Lock: nothing else is offered while it stands, Update: the result its entry gets in a session
# that can ask ('' for none). A VM that is found nowhere, or whose place cannot be read, locks
# nothing: its WARN line says what to do, at every start. An entry of a move with another cluster is
# named and not judged: nobody asks that cluster in this run (Phases/MoveWhich.ps1).
function Get-MoveLeftRow {
    param($Run, $Entry)
    $row = @{ Entry = $Entry; Where = ''; Why = (Get-MoveOtherClusterText -Run $Run -Entry $Entry); Offer = $false; Lock = $false
        Level = 'WARN'; Update = '' }
    if ($row.Why) { return $row }
    $where = Find-MoveVM -Id "$($Entry.id)" -Nodes $Run.Nodes
    $places = @(Get-MovePlaces -Where $where)
    $name = "$($Entry.vm)"
    $unread = @($where.Unread) -join ', '
    $row.Why = "$name was left half done, and $unread could not be asked where it is now. Choose step 5 again once $unread can be asked."
    if (@($where.Unread).Count -gt 0) { return $row }
    $row.Why = "$name is registered $(Get-MovePlacesText -Places $places): a twin. Two copies of one VM must never run."
    if ($places.Count -gt 1) { return $row }
    if ($places.Count -eq 0) {
        $others = (@($Run.Others | ForEach-Object { "$($_.Name) ($($_.Why))" }) -join ', ')
        if (-not $others) { $others = 'none' }
        $row.Why = ("$name was found neither here nor on a usable node; not asked: $others. Find $name; when it is on a node of $($Run.Cluster), " +
            'choose step 5 again.')
        return $row
    }
    if (-not $where.Here) { return (Get-MoveLeftOnNode -Run $Run -Row $row -Node $places[0]) }
    $row.Level = 'INFO'
    $row.Where = 'this server'
    if ("$($Entry.way)" -eq 'to this server') { $row.Why = "$name arrived on this server after the run that moved it ended."; $row.Update = 'moved' }
    else { Set-MoveLeftHere -Run $Run -Row $row }
    return $row
}

# An open entry of a move to the cluster whose VM is still on this server: what the record shows. A
# copy that was broken off, ended with an error (how far it got, what was put back, the error) or was
# repaired is said with its mark (Get-MoveCopyHereWords); else the run ended before the move.
function Set-MoveLeftHere {
    param($Run, $Row)
    $e = $Row.Entry
    $said = Get-MoveCopyHereWords -Record $Run.Record -Id "$($e.id)" -Way "$($e.way)" -At "$($e.at)"
    $Row.Update = $said.Update
    $Row.Why = "$($e.vm) is still on this server: the run that was to move it ended before the move."
    if (-not $said.Copy) { return }
    $Row.Why = "$($e.vm) is still on this server. The record shows its copy to $($said.Copy.nodeLabel) of $($said.Copy.at), which $($said.Why)"
}

# What earlier runs left half done (Get-MoveLeft), each looked for now on this server and on the
# usable nodes, with its role read. Returns @( @{ Entry; Where; Why; Offer; Lock; Level; Update } ).
function Get-MoveLeftRows {
    param($Run)
    return @(Get-MoveLeft -Record $Run.Record | ForEach-Object { Get-MoveLeftRow -Run $Run -Entry $_ })
}

# Writes one line per entry that was left half done. In a session that can ask, the entries that are
# settled now get their result and the record is written once; a session that cannot ask writes
# nothing.
function Write-MoveLeft {
    param($Run, [object[]]$Rows)
    $settled = 0
    foreach ($row in @($Rows | Where-Object { $_ })) {
        Write-Line $row.Level $row.Why
        if (-not $row.Update -or -not (Test-CanAsk)) { continue }
        $row.Entry.result = $row.Update
        $settled++
    }
    if ($settled -gt 0) { $null = Save-MoveRecord -Record $Run.Record }
}
