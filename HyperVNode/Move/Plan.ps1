# The plan of one move: which VM, from where to where, into which folder, and which of its cards
# get another switch at the destination or are disconnected there. Hyper-V itself is asked whether
# the move can be made (Compare-VM, the dry run of a move: it changes nothing and needs the same
# sign-in between the two servers as the move). A name or a path of the plan goes to a command only
# as the value of a parameter; in the command line that a step shows, it stands as a quoted literal.

# A plan before Hyper-V was asked. One side is always this server: $From is '' when the VM starts
# here, else the full name of its node; $To is the full name of the destination.
#   Row, Vm          the row of the VM and the VM as Hyper-V returned it
#   Folder, Volume   the folder at the destination, and the volume it lies on (a move onto the cluster)
#   Switches         switch name at the source -> the switch chosen for it at the destination ('' = not connected)
#   Have, Wishes     the switches the destination has, and MAC address -> the switch a card was on there before
#   Back             flow I: card key -> the switch here that a card that is not connected goes back on (Move/CardBack.ps1)
#   Connect          the cards of Hyper-V's report that get another switch (Test-MovePlan fills it)
#   Disconnect       the cards of the report that are disconnected (a switch of Azure Local itself, or left so)
#   Refused          what stops the move, as sentences; Deferred: Hyper-V's answers that only mean
#                    "clustered" and are checked again once the role is gone; Compared: Hyper-V answered
#   SourceChanged    the repair of the report changed the running VM (Invoke-VMMove)
#   Root             the folder below which the folders of the path to Folder are looked at (set by the check)
#   Method           live (Hyper-V moves it) or copy (shut down, its files copied, imported in place: Move/CopyPlan.ps1)
#   Hard             a copy plan whose VM runs and takes no shut-down from outside: the move can only turn it off
#   Record           the record of the moves, set right before the move: a move by copy writes its mark there
#   Keep, Kept       a copy plan: the run asked to keep the old disk files at the source, and the files that were kept (Move/Keep.ps1)
#   Editions         the node and this server run two editions of Windows (Move/Pair.ps1): the plan is a copy plan, Hyper-V is not asked
function New-MovePlan {
    param($Row, $Vm, [string]$From, [string]$FromLabel, [string]$To, [string]$ToLabel, [string]$Folder, $Switches = @{})
    if ($null -eq $Switches) { $Switches = @{} }
    return @{ Row = $Row; Vm = $Vm; From = $From; FromLabel = $FromLabel; To = $To; ToLabel = $ToLabel; Folder = $Folder; Volume = $null
        Switches = $Switches; Have = @(); Wishes = @{}; Back = @{}; Connect = @(); Disconnect = @(); Refused = @(); Deferred = @(); Compared = $false
        SourceChanged = $false; ChosenVolume = $null; Root = ''; Method = 'live'; Hard = $false; Keep = $false; Kept = @(); Editions = $false
        Record = $null }
}

# One side of a plan as it stands in a sentence: "this server", or the name of the node.
function Get-MoveSideText {
    param($Plan, [string]$Side)
    $startsHere = (-not "$($Plan.From)")
    if ($Side -eq 'to' -and $startsHere) { return "$($Plan.ToLabel)" }
    if ($Side -ne 'to' -and -not $startsHere) { return "$($Plan.FromLabel)" }
    return 'this server'
}

# Hyper-V's own message of an entry of its report, as it stands in a sentence.
function Get-MoveReportText {
    param($Entry)
    return "$((Get-MoveErrorLine "$($Entry.Message)").TrimEnd('.')) (message $($Entry.MessageId))"
}

# Sorts one entry 33012 ("Could not find Ethernet switch") into the plan: its Source is a card in
# Hyper-V's report. A card on a switch of Azure Local itself goes to Disconnect, and so does one that
# is to be left not connected there; another goes to Connect with the switch it gets there; a card
# without one is a refusal.
function Add-MovePlanCard {
    param($Plan, $Entry, [int]$Index)
    $card = @{ Name = "$($Entry.Source.Name)"; Switch = "$($Entry.Source.SwitchName)"; Mac = (ConvertTo-MoveMac "$($Entry.Source.MacAddress)") }
    $item = @{ Index = $Index; Card = $card.Name; Mac = $card.Mac; Was = $card.Switch; To = ''; Source = $Entry.Source }
    if (Test-MovePlatformSwitch -Name $card.Switch) { $Plan.Disconnect = @($Plan.Disconnect) + @($item); return }
    $have = @($Plan.Have | Where-Object { $_ -and $_ -ne $card.Switch })
    $to = Get-MoveCardSwitch -Card $card -Have $have -Wishes $Plan.Wishes -Chosen $Plan.Switches
    if ($to) { $item.To = "$to"; $Plan.Connect = @($Plan.Connect) + @($item); return }
    if ($null -ne $to -and $card.Switch) { $Plan.Disconnect = @($Plan.Disconnect) + @($item); return }
    $there = Get-MoveSideText -Plan $Plan -Side 'to'
    $Plan.Refused = @($Plan.Refused) + "the card '$($card.Name)' needs a switch on $there and none is chosen (there is no switch '$($card.Switch)' there)"
}

# Sorts what Compare-VM found into the plan. An entry 33012 names a card (Add-MovePlanCard). With
# -Clustered (the answer the path proof noted for the clustered test VM: @{ ids; error }), an answer
# whose id the proof saw goes to Deferred: it only means "clustered" and step I.3 checks it again.
# Anything else stops the move: it goes to Refused with Hyper-V's own message and its id. With
# -Unproven (a run that moves without the proof, for a VM that still has its role) it goes to
# Deferred as well: nobody has shown which answers only mean "clustered", and step I.3 asks again.
function Set-MovePlanFindings {
    param($Plan, [object[]]$Found, $Clustered = $null, [bool]$Unproven = $false)
    $Plan.Connect = @(); $Plan.Disconnect = @(); $Plan.Refused = @(); $Plan.Deferred = @()
    $seen = @()
    if ($Clustered) { $seen = @($Clustered.ids | ForEach-Object { "$_" }) }
    for ($i = 0; $i -lt @($Found).Count; $i++) {
        $entry = $Found[$i]
        if ("$($entry.MessageId)" -eq '33012') { Add-MovePlanCard -Plan $Plan -Entry $entry -Index $i; continue }
        $said = Get-MoveReportText -Entry $entry
        if ($seen -contains "$($entry.MessageId)") {
            $later = 'checked again at step I.3 once the role is gone'
            $Plan.Deferred = @($Plan.Deferred) + "Hyper-V says $said while the cluster cares for it, as it did for the test VM: $later"
            continue
        }
        if ($Unproven) { $Plan.Deferred = @($Plan.Deferred) + "Hyper-V says $said while the cluster cares for it; $($script:MoveUnprovenLater)"; continue }
        $Plan.Refused = @($Plan.Refused) + "Hyper-V says: $said"
    }
}

# What a failed sign-in between the two servers means here, as a sentence to add; '' when the error
# speaks of none. 0x8009030E: the node could not act for the account. Credentials, a logon or
# 0x80090322: the sign-in itself failed.
function Get-MoveSignInHint {
    param($Problem)
    $all = "$($Problem.FullyQualifiedErrorId) $($Problem.Exception.Message) $Problem"
    if ($all -match '(?i)0x8009030E') {
        return (' The node could not act for your account: an account in Protected Users or marked ''sensitive and cannot be delegated'' is ' +
            'never delegated, and the delegation of phase 2 needs some minutes to reach every domain controller.')
    }
    if ($all -notmatch '(?i)credential|logon|0x80090322') { return '' }
    return (' The sign-in between the two servers failed: phase 2 sets it, and a change in Active Directory needs some minutes to reach ' +
        'every domain controller.')
}

# The hint for a VM that still has its cluster role while the path proof holds no answer of Hyper-V
# for the clustered test VM.
$script:MoveClusteredHint = " Choose 'Prove the path' with its care steps: it shows which of Hyper-V's objections only mean 'clustered'."

# The end of a plan line of a run that moves without the proof, for an answer of Hyper-V about a VM
# that still has its cluster role.
$script:MoveUnprovenLater = "the path was not proven, so it is not known whether that only means 'clustered': checked again at step I.3 once the role is gone"

# A Compare-VM that could not run, sorted into the plan: Deferred when the proof says that it threw
# for the clustered test VM too and the error is no sign-in error, else Refused. In a run that moves
# without the proof (-Unproven) it is Deferred for a VM with a role, unless it is a sign-in error.
function Set-MovePlanThrow {
    param($Plan, $Problem, $Clustered, [bool]$ForRole, [bool]$Unproven = $false)
    $why = (Get-MoveErrorLine $Problem).TrimEnd('.')
    $hint = Get-MoveSignInHint -Problem $Problem
    if ($ForRole -and $Unproven -and -not $hint) {
        $Plan.Deferred = @("Compare-VM could not run for it while the cluster cares for it ($why); $($script:MoveUnprovenLater)")
        return
    }
    if ($ForRole -and $Clustered -and "$($Clustered.error)" -and -not $hint) {
        $Plan.Deferred = @(("Compare-VM could not run for it while the cluster cares for it ($why), as for the test VM: checked again at step I.3 " +
            'once the role is gone'))
        return
    }
    $more = ''
    if ($ForRole -and -not $Clustered) { $more = $script:MoveClusteredHint }
    $Plan.Refused = @("Hyper-V's own check of the move (Compare-VM) could not run: $why.$hint$more")
}

# Asks Hyper-V whether the plan can be made (Compare-VM with the destination and the folder). Fills
# Connect, Disconnect, Refused and Deferred, and sets Compared when Hyper-V answered. -Clustered is
# given for a VM that still has its cluster role: the proof's answer for the clustered test VM
# ($null when the proof holds none). -Pair is how the path proof says these two servers move a VM
# ('copy' or 'live'; '' when it is not known): on a copy pair, a VM that still has its role gets a
# copy plan although Hyper-V cannot be asked about it yet (Set-MoveCopyRolePlan). A plan between this
# server and a node of two editions (Plan.Editions) is a copy plan without asking Hyper-V, with or
# without a role (Set-MoveEditionsPlan). -Unproven: the operator said yes to a move without the
# proof; what Hyper-V says about a VM that still has its role is then checked again at step I.3 and
# does not stop it here. Every call decides the way of the move anew. Never throws. Changes nothing.
function Test-MovePlan {
    param($Plan, $Clustered = $null, [string]$Pair = '', [bool]$Unproven = $false)
    $forRole = $PSBoundParameters.ContainsKey('Clustered')
    $open = ($forRole -and $Unproven)
    $Plan.Connect = @(); $Plan.Disconnect = @(); $Plan.Refused = @(); $Plan.Deferred = @(); $Plan.Compared = $false
    $Plan.Method = 'live'; $Plan.Hard = $false
    if (-not (Test-MoveFolderPath -Path "$($Plan.Folder)")) { $Plan.Refused = @('no folder at the destination could be named for it'); return }
    if ($Plan.Editions) { Set-MoveEditionsPlan -Plan $Plan; return }
    try {
        $report = Compare-VM -VM $Plan.Vm -DestinationHost "$($Plan.To)" -IncludeStorage -DestinationStoragePath "$($Plan.Folder)" -ErrorAction Stop
        Set-MovePlanFindings -Plan $Plan -Found @($report.Incompatibilities | Where-Object { $_ }) -Clustered $Clustered -Unproven $open
        $Plan.Compared = $true
    }
    catch {
        if (Test-MoveEditionRefusal -Problem $_) { Set-MoveCopyPlan -Plan $Plan; return }
        if ($forRole -and $Pair -eq 'copy' -and -not (Get-MoveSignInHint -Problem $_)) { Set-MoveCopyRolePlan -Plan $Plan -Problem $_; return }
        Set-MovePlanThrow -Plan $Plan -Problem $_ -Clustered $Clustered -ForRole $forRole -Unproven $open
    }
    if ($forRole -and -not $Clustered -and $Plan.Compared) {
        $Plan.Refused = @(@($Plan.Refused) | ForEach-Object { if ("$_" -like 'Hyper-V says:*') { "$_.$($script:MoveClusteredHint)" } else { "$_" } })
    }
}

# The commands of the move as they are run, in one line for the step that asks: every name, id
# and path as a quoted literal. A card that gets another switch, or is disconnected, is named by
# its place in Hyper-V's report.
function Get-MoveCommandText {
    param($Plan)
    if ("$($Plan.Method)" -eq 'copy') { return (Get-MoveCopyCommandText -Plan $Plan) }
    $get = "`$vm = Get-VM -Id $(ConvertTo-QuotedLiteral "$($Plan.Row.id)")"
    if ("$($Plan.From)") { $get += " -ComputerName $(ConvertTo-QuotedLiteral "$($Plan.From)")" }
    $compare = "`$r = Compare-VM -VM `$vm -DestinationHost $(ConvertTo-QuotedLiteral "$($Plan.To)") -IncludeStorage " +
        "-DestinationStoragePath $(ConvertTo-QuotedLiteral "$($Plan.Folder)")"
    $lines = @($get, $compare)
    foreach ($c in @($Plan.Connect | Where-Object { $_ })) {
        $lines += "Connect-VMNetworkAdapter -VMNetworkAdapter `$r.Incompatibilities[$([int]$c.Index)].Source -SwitchName $(ConvertTo-QuotedLiteral "$($c.To)")"
    }
    foreach ($d in @($Plan.Disconnect | Where-Object { $_ })) {
        $lines += "Disconnect-VMNetworkAdapter -VMNetworkAdapter `$r.Incompatibilities[$([int]$d.Index)].Source"
    }
    if (@($Plan.Connect).Count + @($Plan.Disconnect).Count -gt 0) { $lines += '$r = Compare-VM -CompatibilityReport $r' }
    $lines += 'Move-VM -CompatibilityReport $r'
    return ($lines -join '; ')
}
