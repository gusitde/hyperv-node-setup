# What step 5 reads about a VM: the VM by its id, its row (the facts of the report's list, plus
# its folder, its cards, its disk files and its state as Hyper-V reports it), where an id is
# registered, and whether the cluster cares for it. Read only.

# The feature of the network controller's port profile on a card (Microsoft's id of the feature).
$script:MovePortProfileId = '9940cd46-8b06-43bb-b9d5-93d50381fd56'

# Whether a VM with this id is on one computer ('' = this server): @{ Vm (the VM, or $null when it is
# not registered there); Planned; Held }. The list of all VMs of that computer decides, and an error
# of the list goes to the caller, whatever its category: an error of Get-VM -Id is no answer (Hyper-V
# gives the category ObjectNotFound also when it cannot reach that computer at all), and a computer
# that cannot be asked is never taken as "the VM is not there". Get-VM -Id is asked too, quietly (many
# look-ups expect no VM on that side, and its error would only put a TerminatingError line into the
# run's log): a VM of the id that it finds and the list does not hold is a planned VM, a copy read and
# never imported (Move/CopyUndo.ps1), never a VM. Planned is true then, and Held is that planned VM as
# Get-VM -Id returned it (it is discarded through Hyper-V's module with it: Remove-MovePlannedHeld).
function Read-MoveVM {
    param([string]$Id, [string]$Fqdn)
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    $guid = [guid]$Id
    $found = @()
    try { $found = @(Get-VM @where -Id $guid -ErrorAction SilentlyContinue) } catch { $found = @() }
    $all = @(Get-VM @where -ErrorAction Stop)
    $of = { param([object[]]$List) @($List | Where-Object { $_ -and "$($_.VMId)" -ieq "$guid" }) | Select-Object -First 1 }
    $vm = & $of $all
    $held = $null
    if (-not $vm) { $held = & $of $found }
    return @{ Vm = $vm; Planned = [bool]$held; Held = $held }
}

# The VM with this id on one computer ('' = this server), or $null when it is not registered there
# (a planned VM of the id is not a VM: Read-MoveVM). An error of the read goes to the caller.
function Get-MoveVM {
    param([string]$Id, [string]$Fqdn)
    return (Read-MoveVM -Id $Id -Fqdn $Fqdn).Vm
}

# The VMs of one computer ('' = this server) with what a twin check needs: id, name, state and the
# fixed (static) MAC addresses of their cards. An error goes to the caller.
function Get-MoveNames {
    param([string]$Fqdn)
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    $out = @()
    foreach ($vm in @(Get-VM @where -ErrorAction Stop)) {
        $nics = @(Get-VMNetworkAdapter -VM $vm -ErrorAction Stop | Where-Object { -not $_.DynamicMacAddressEnabled })
        $macs = @($nics | ForEach-Object { ConvertTo-MoveMac "$($_.MacAddress)" } | Where-Object { $_ })
        $out += [pscustomobject]@{ id = "$($vm.VMId)"; name = "$($vm.Name)"; state = "$($vm.State)"; macs = $macs }
    }
    return $out
}

# The VLAN of a card in words: 'VLAN <n>' (the isolation VLAN that Azure Local sets for a logical
# network, else the access VLAN), 'untagged', 'trunk' (its VLANs are not read), or 'not read' when the
# card object carries no VLAN setting.
function Get-MoveCardVlan {
    param($Nic)
    $iso = $Nic.IsolationSetting
    if ($iso -and "$($iso.IsolationMode)" -eq 'Vlan' -and [int]$iso.DefaultIsolationID -gt 0) { return "VLAN $([int]$iso.DefaultIsolationID)" }
    $vlan = $Nic.VlanSetting
    if (-not $vlan) { return 'not read' }
    $mode = "$($vlan.OperationMode)"
    if ($mode -eq 'Access' -and [int]$vlan.AccessVlanId -gt 0) { return "VLAN $([int]$vlan.AccessVlanId)" }
    if ($mode -eq 'Access' -or $mode -eq 'Untagged') { return 'untagged' }
    return 'trunk'
}

# The port profile that the cluster's network controller (SDN) set on a card: its ProfileId when it
# is a GUID other than all zeros, else ''. The card object read from a node carries its host: the
# command has no -ComputerName. An error goes to the caller.
function Get-MoveCardProfile {
    param($Nic)
    $feature = @(Get-VMSwitchExtensionPortFeature -VMNetworkAdapter $Nic -FeatureId $script:MovePortProfileId -ErrorAction Stop) |
        Select-Object -First 1
    if (-not $feature) { return '' }
    $text = "$($feature.SettingData.ProfileId)"
    if (-not $text) { $text = "$($feature.ProfileId)" }
    $id = ConvertTo-MoveId -Id $text
    if (-not $id -or $id -eq ([guid]::Empty).ToString()) { return '' }
    return $id
}

# The network cards of a VM: @{ Name; Switch; Mac; DynamicMac; Ips; Vlan; Profile; ProfileWhy } each.
# Switch is '' for a card that is not connected. ProfileWhy holds the first line of the error when
# the port profile could not be read (Profile is then ''). An error of the read of the cards goes to
# the caller.
function Get-MoveCards {
    param($Vm)
    $cards = @()
    foreach ($nic in @(Get-VMNetworkAdapter -VM $Vm -ErrorAction Stop)) {
        $card = @{ Id = "$($nic.Id)"; Name = "$($nic.Name)"; Switch = "$($nic.SwitchName)"; Mac = (ConvertTo-MoveMac "$($nic.MacAddress)")
            DynamicMac = [bool]$nic.DynamicMacAddressEnabled; Ips = @($nic.IPAddresses | Where-Object { $_ } | ForEach-Object { "$_" })
            Vlan = (Get-MoveCardVlan -Nic $nic); Profile = ''; ProfileWhy = '' }
        try { $card.Profile = Get-MoveCardProfile -Nic $nic } catch { $card.ProfileWhy = Get-MoveErrorLine $_ }
        $cards += $card
    }
    return $cards
}

# The chain of parents of a disk file, nearest first (a differencing disk stands on its parent, a
# checkpoint on the disk before it). At most 64 levels. An error goes to the caller.
function Get-MoveDiskParents {
    param([hashtable]$Remote, [string]$Path)
    $parents = @()
    $vhd = Get-VHD @Remote -Path $Path -ErrorAction Stop
    for ($level = 0; $level -lt 64 -and "$($vhd.ParentPath)"; $level++) {
        $parents += "$($vhd.ParentPath)"
        $vhd = Get-VHD @Remote -Path "$($vhd.ParentPath)" -ErrorAction Stop
    }
    return $parents
}

# The disk files of these drives, each with the chain of its parents: @{ Path; Parents }. A
# pass-through disk has no file and is not listed (the row of the VM counts it). An error goes to the caller.
function Get-MoveDriveFiles {
    param([object[]]$Drives, [string]$Fqdn)
    $remote = @{}
    if ($Fqdn) { $remote['ComputerName'] = $Fqdn }
    foreach ($drive in @($Drives | Where-Object { $_ -and $null -eq $_.DiskNumber -and "$($_.Path)" })) {
        @{ Path = "$($drive.Path)"; Parents = @(Get-MoveDiskParents -Remote $remote -Path "$($drive.Path)") }
    }
}

# Every disk file of a VM with the chain of its parents: @( @{ Path; Parents } ). $Fqdn is the computer
# of the VM ('' = this server). An error goes to the caller.
function Get-MoveDiskFiles {
    param($Vm, [string]$Fqdn)
    return @(Get-MoveDriveFiles -Drives @(Get-VMHardDiskDrive -VM $Vm -ErrorAction Stop) -Fqdn $Fqdn)
}

# Every disk file that a VM uses: its disks, and those that only one of its checkpoints holds (a disk that
# was taken off the VM after it). By this it is judged whether a file is an old one that nobody uses:
# a checkpoint whose disk is gone cannot be gone back to. An error goes to the caller, with the name of the
# VM: one disk that cannot be read is found by it, and does not look like a computer that does not answer.
function Get-MoveUsedFiles {
    param($Vm, [string]$Fqdn)
    try {
        $out = @(Get-MoveDiskFiles -Vm $Vm -Fqdn $Fqdn)
        foreach ($shot in @(Get-VMSnapshot -VM $Vm -ErrorAction Stop | Where-Object { $_ })) {
            $known = @($out | ForEach-Object { "$($_.Path)"; @($_.Parents) })
            $drives = @(Get-VMHardDiskDrive -VMSnapshot $shot -ErrorAction Stop | Where-Object { $known -notcontains "$($_.Path)" })
            $out += @(Get-MoveDriveFiles -Drives $drives -Fqdn $Fqdn)
        }
        return $out
    }
    catch { throw "the disks of $($Vm.Name): $(Get-MoveErrorLine $_)" }
}

# Adds to a row of the VM list what a move needs beyond the report: path (the VM's folder), cards,
# startAction, startDelay (seconds), status (Hyper-V's text), statusOk (the first OperationalStatus is
# Ok), files (the disk files with their parents) and factsWhy (a sentence for each of these that could not be read).
# Returns the row.
function Add-MoveRowFacts {
    param($Row, $Vm, [object[]]$Cards, [object[]]$Files, [string[]]$Why)
    $ops = @($Vm.OperationalStatus)
    $facts = [ordered]@{ path = "$($Vm.Path)"; cards = @($Cards | Where-Object { $_ }); startAction = "$($Vm.AutomaticStartAction)"
        startDelay = "$($Vm.AutomaticStartDelay)"; status = "$($Vm.Status)"; statusOk = ("$($ops[0])" -eq 'Ok'); files = @($Files | Where-Object { $_ })
        factsWhy = @($Why | Where-Object { $_ }) }
    foreach ($key in $facts.Keys) { $Row | Add-Member -NotePropertyName $key -NotePropertyValue $facts[$key] -Force }
    return $Row
}

# The row of one VM: the facts of the report's list (New-VMRow, with the memory it needs) plus the
# facts above. $Fqdn is the computer it is on ('' = this server). A failed read of its cards, of the
# port profiles or of its disk files goes into factsWhy (a blocker), not to the caller.
function Get-MoveRow {
    param($Vm, [string]$Fqdn, [string]$Side, [string]$Label)
    $remote = @{}
    $where = 'this server'
    if ($Fqdn) { $remote['ComputerName'] = $Fqdn; $where = $Label }
    $parts = [ordered]@{ Vm = $Vm; Side = $Side; Label = $Label; Net = (Get-VMNetworkFacts -Vm $Vm); Disks = (Get-VMDiskFacts -Vm $Vm -Remote $remote)
        Compat = (Get-VMCompatFacts -Vm $Vm); Guard = (Get-VMGuardFacts -Vm $Vm -Has (Get-VMCmdletSet)) }
    $row = New-VMRow @parts
    $row.memNeedGB = Get-VMMemoryNeedGB $row
    $why = @(); $cards = @(); $files = @()
    try { $cards = @(Get-MoveCards -Vm $Vm) } catch { $why += "the cards of it could not be read on ${where}: $(Get-MoveErrorLine $_)" }
    $noProfile = @($cards | Where-Object { $_.ProfileWhy }) | Select-Object -First 1
    if ($noProfile) { $why += "the network controller settings of its cards could not be read on ${where}: $($noProfile.ProfileWhy)" }
    try { $files = @(Get-MoveDiskFiles -Vm $Vm -Fqdn $Fqdn) } catch { $why += "the files of its disks could not be read on ${where}: $(Get-MoveErrorLine $_)" }
    return (Add-MoveRowFacts -Row $row -Vm $Vm -Cards $cards -Files $files -Why $why)
}

# The rows of every VM of one computer ('' = this server), sorted by name, each as Get-MoveRow
# completes it. An error of the list goes to the caller.
function Get-MoveRows {
    param([string]$Fqdn, [string]$Side, [string]$Label)
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    $vms = @(Get-VM @where -ErrorAction Stop | Sort-Object Name)
    $rows = @()
    foreach ($vm in $vms) {
        $rows += Get-MoveRow -Vm $vm -Fqdn $Fqdn -Side $Side -Label $Label
        # A computer with many VMs takes minutes: a line every 25 VMs says that the reading goes on.
        if ($rows.Count % 25 -eq 0 -and $rows.Count -lt $vms.Count) { Write-Line 'INFO' "${Label}: $($rows.Count) of $($vms.Count) VMs read ..." }
    }
    return $rows
}

# Where an id is registered now: @{ Here; Nodes; Unread; Planned }. Here: on this server. Nodes: the
# names of the usable nodes that hold it. Unread: who could not be asked ("this server", or a node's
# name): a twin cannot be ruled out there. Planned: where a planned VM of the id is ("this server",
# or a node's name; Read-MoveVM), which is no VM. One VM (one id) on two servers must never happen.
# A server without the Hyper-V service has no VM: it is not named as one that could not be asked.
function Find-MoveVM {
    param([string]$Id, [object[]]$Nodes)
    $out = @{ Here = $false; Nodes = @(); Unread = @(); Planned = @() }
    $asked = @(@{ Name = 'this server'; Fqdn = ''; Here = $true }) +
        @($Nodes | Where-Object { $_ } | ForEach-Object { @{ Name = "$($_.Name)"; Fqdn = "$($_.Fqdn)"; Here = $false } })
    foreach ($one in $asked) {
        try { $read = Read-MoveVM -Id $Id -Fqdn $one.Fqdn }
        catch { if (-not $one.Here -or (Test-HyperVServiceThere)) { $out.Unread += $one.Name }; continue }
        if ($read.Planned) { $out.Planned += $one.Name }
        if (-not $read.Vm) { continue }
        if ($one.Here) { $out.Here = $true } else { $out.Nodes += $one.Name }
    }
    return $out
}

# The places of a Find-MoveVM result as names for a sentence: "this server" and the nodes.
function Get-MovePlaces {
    param($Where)
    $places = @()
    if ($Where -and $Where.Here) { $places += 'this server' }
    if ($Where) { $places += @($Where.Nodes | Where-Object { $_ }) }
    return $places
}

# Whether the cluster cares for a VM: @{ State; Group; Why }. State is role (Group holds it, see
# Get-ClusterVMGroup), none, or unknown (Why says what failed). The cluster is asked by the VM's
# id. When that read fails with another error than "not found", Hyper-V's own word decides
# ($Vm.IsClustered): the failed read is "none" only for a VM that Hyper-V shows as not clustered.
# In every other case it is unknown, never "none".
function Get-MoveRoleState {
    param([string]$Cluster, [string]$Id, $Vm)
    $out = @{ State = 'none'; Group = $null; Why = '' }
    try {
        $out.Group = Get-ClusterVMGroup -Cluster $Cluster -Id $Id
        if ($out.Group) { $out.State = 'role' }
        return $out
    }
    catch { $out.Why = Get-MoveErrorLine $_ }
    if ($Vm -and $null -ne $Vm.IsClustered -and -not [bool]$Vm.IsClustered) { return $out }
    $out.State = 'unknown'
    return $out
}

# Waits until Hyper-V on a node shows a VM as no longer clustered: its IsClustered can stay true for
# some seconds after its cluster role was removed. Reads every 5 seconds, at most $Seconds. Returns
# '' when Hyper-V shows it as not clustered, else the reason in a sentence. $Name names the VM.
function Wait-MoveUnclustered {
    param([string]$Id, [string]$Fqdn, [int]$Seconds = 120, [string]$Name = 'the VM')
    $polls = [int][math]::Ceiling($Seconds / 5)
    for ($i = 0; $i -le $polls; $i++) {
        try { $vm = Get-MoveVM -Id $Id -Fqdn $Fqdn }
        catch { return "$Name could not be read on ${Fqdn}: $(Get-MoveErrorLine $_)" }
        if (-not $vm) { return "$Name is not on $Fqdn any more" }
        if ($null -eq $vm.IsClustered) { return "Hyper-V on $Fqdn does not say whether $Name is clustered" }
        if (-not [bool]$vm.IsClustered) { return '' }
        if ($i -lt $polls) { Start-Sleep -Seconds 5 }
    }
    return "Hyper-V on $Fqdn still shows $Name as clustered after $Seconds seconds"
}
