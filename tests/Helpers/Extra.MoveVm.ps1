# The stand-in world of step 5, part 5: the VMs of the world, their cards and their disks. ASCII only.
# A card is what Get-VMNetworkAdapter returns: Name, SwitchName, MacAddress, DynamicMacAddressEnabled, IPAddresses, VlanSetting,
# IsolationSetting, ComputerName (the computer that holds the VM) and the test property TestProfile (what the network controller
# of an SDN cluster put on it: '' none, a GUID text, or all zeros). A VM is what Get-VM returns, with Id, Path, Status,
# OperationalStatus, AutomaticStartAction, IsClustered, MoveCount (how often Move-VM moved it) and the Test* properties of the world.

# A MAC address that no other VM of the test has.
$global:HVMoveMacCounter = 0
function global:New-HVMoveMac {
    $global:HVMoveMacCounter = [int]$global:HVMoveMacCounter + 1
    return ('00155D{0:X6}' -f (1048576 + $global:HVMoveMacCounter))
}

# The VlanSetting of a card: Access with -Vlan, Untagged without, Trunk when -Mode says so.
function global:New-HVMoveVlanSetting {
    param([int]$Vlan = 0, [string]$Mode = '')
    if (-not $Mode) { $Mode = $(if ($Vlan -gt 0) { 'Access' } else { 'Untagged' }) }
    $id = $(if ($Mode -eq 'Access') { $Vlan } else { 0 })
    return [pscustomobject]@{ OperationMode = $Mode; AccessVlanId = [int]$id; NativeVlanId = 0 }
}

# The IsolationSetting of a card: the isolation VLAN that Azure Local sets for a logical network (-Isolation), else none.
function global:New-HVMoveIsolation {
    param([int]$Isolation = 0)
    if ($Isolation -gt 0) { return [pscustomobject]@{ IsolationMode = 'Vlan'; DefaultIsolationID = [int]$Isolation } }
    return [pscustomobject]@{ IsolationMode = 'None'; DefaultIsolationID = 0 }
}

# One network card of a VM. -Vlan / -Mode fill VlanSetting (Mode 'Access', 'Untagged' or 'Trunk'), -Isolation fills
# IsolationSetting, -Profile is the port profile of the network controller: '' none, 'zeros' all zeros, else a GUID text.
# Its Id is one that no other card has; Hyper-V keeps it on every server, whatever MAC address the card has there.
function global:New-HVMoveCard {
    param([string]$Name = 'Network Adapter', [string]$Switch = 'ExtSwitch', [string]$Mac = '', [bool]$Dynamic = $false, [string[]]$Ips = @(),
        [int]$Vlan = 0, [string]$Mode = '', [int]$Isolation = 0, [string]$Profile = '')
    if (-not $Mac) { $Mac = New-HVMoveMac }
    if ($Profile -eq 'zeros') { $Profile = ([guid]::Empty).ToString() }
    return [pscustomobject]@{ Id = "Microsoft:CARD-$Mac"; Name = $Name; SwitchName = $Switch; MacAddress = $Mac; DynamicMacAddressEnabled = $Dynamic
        IPAddresses = @($Ips); VlanSetting = (New-HVMoveVlanSetting -Vlan $Vlan -Mode $Mode); IsolationSetting = (New-HVMoveIsolation -Isolation $Isolation)
        ComputerName = ''; TestProfile = $Profile }
}

# The part of a path before its last backslash, and the part after it.
function global:Get-HVMoveDirOf { param([string]$Path) $i = "$Path".LastIndexOf('\'); if ($i -lt 0) { return '' }; return "$Path".Substring(0, $i) }
function global:Get-HVMoveLeafOf { param([string]$Path) return ("$Path" -split '\\')[-1] }

# The disks of a VM: -Disks is a list of @{ Path; Parent; SizeGB; UsedGB }. Parent is a path, or a list of paths (nearest first) for
# a chain of differencing disks. The disk files go into the Vhds table of the world (Get-VHD) with their ParentPath; a parent
# that lies outside the folder of the VM is a file that is not the VM's own.
function global:Set-HVMoveDisks {
    param($Vm, [object[]]$Disks)
    $W = $global:HVWorld
    foreach ($old in @($Vm.TestDrives)) { if ($old.Path) { $W.Vhds.Remove("$($old.Path)") } }
    $drives = @()
    foreach ($d in @($Disks)) {
        if ($d -is [string]) { $d = @{ Path = $d } }
        $size = $(if ($d.SizeGB) { [double]$d.SizeGB } else { 100 }); $used = $(if ($d.UsedGB) { [double]$d.UsedGB } else { 40 })
        $chain = @($d.Parent | Where-Object { $_ })
        $all = @("$($d.Path)") + @($chain | ForEach-Object { "$_" })
        for ($i = 0; $i -lt $all.Count; $i++) {
            $next = $(if ($i + 1 -lt $all.Count) { $all[$i + 1] } else { '' })
            $W.Vhds[$all[$i]] = [pscustomobject]@{ Size = [int64]($size * 1GB); FileSize = [int64]($used * 1GB); ParentPath = $next }
        }
        $drives += [pscustomobject]@{ Path = "$($d.Path)"; DiskNumber = $null; SupportPersistentReservations = $false }
    }
    $Vm.TestDrives = $drives
}

# A VM of the move world: New-HVClusterVm plus Id, Path, status facts, the cards with MAC and addresses, and an ISO when -Iso is given.
# -Cards: a list of New-HVMoveCard results (default: one card on -Switch with -Ip and -Vlan). -Extra: more parameters of
# New-HVClusterVm. -Disks: see Set-HVMoveDisks. -StartAction, -Status, -OpStatus: what Hyper-V reports for it.
function global:New-HVMoveVm {
    param([string]$Name, [string]$Dir = 'C:\ClusterStorage\Volume1', [string]$State = 'Running', [string]$Switch = 'ExtSwitch',
        [string]$Ip = '', $Cards = $null, [string]$Iso = '', [hashtable]$Extra = @{}, [int]$Vlan = 0, [string]$StartAction = 'StartIfRunning',
        [string]$Status = 'Operating normally', [string[]]$OpStatus = @('Ok'), [object[]]$Disks = @())
    $splat = @{ Name = $Name; Dir = $Dir; State = $State; Switch = $Switch }
    foreach ($k in $Extra.Keys) { $splat[$k] = $Extra[$k] }
    $vm = New-HVClusterVm @splat
    if (-not $Ip) { $Ip = '10.20.30.' + (10 + (($global:HVMoveMacCounter + 1) % 200)) }
    if ($null -eq $Cards) { $Cards = @(New-HVMoveCard -Switch $Switch -Ips @($Ip) -Vlan $Vlan) }
    $vm.TestNics = @($Cards)
    $facts = @{ Id = $vm.VMId; Path = "$Dir\$Name"; AutomaticStartAction = $StartAction; Status = $Status; OperationalStatus = @($OpStatus); MoveCount = 0 }
    foreach ($k in $facts.Keys) { $vm | Add-Member -NotePropertyName $k -NotePropertyValue $facts[$k] -Force }
    if ($Iso) { $vm | Add-Member -NotePropertyName TestDvds -NotePropertyValue @([pscustomobject]@{ Path = $Iso }) -Force }
    if (@($Disks).Count -gt 0) { Set-HVMoveDisks -Vm $vm -Disks $Disks }
    return $vm
}

# The folder of a VM exists with its disk files, on the computer that holds it.
function global:Set-HVMoveFolder {
    param($W, [string]$Where, [string]$Path, [string[]]$Files = @())
    $folders = Get-HVMoveFolders -Where (Resolve-HVMoveWhere $Where)
    $folders[(ConvertTo-HVMoveKey $Path)] = @($Files)
}

# One file goes into a folder of a computer (the folder is made when it is not there).
function global:Add-HVMoveFile {
    param([string]$Where, [string]$Dir, [string]$Leaf)
    $folders = Get-HVMoveFolders -Where $Where
    $key = ConvertTo-HVMoveKey $Dir
    $have = @($folders[$key])
    if ($have -notcontains $Leaf) { $have += $Leaf }
    $folders[$key] = @($have | Where-Object { $_ })
}

# The files of a VM are in the folders of the computer: every disk file and every parent of it in its own folder.
function global:Register-HVMoveFiles {
    param([string]$Where, $Vm)
    $folders = Get-HVMoveFolders -Where $Where
    if (-not $folders.ContainsKey((ConvertTo-HVMoveKey $Vm.Path))) { $folders[(ConvertTo-HVMoveKey $Vm.Path)] = @() }
    foreach ($drive in @($Vm.TestDrives | Where-Object { $_.Path })) {
        $path = "$($drive.Path)"
        for ($level = 0; $path -and $level -lt 64; $level++) {
            Add-HVMoveFile -Where $Where -Dir (Get-HVMoveDirOf $path) -Leaf (Get-HVMoveLeafOf $path)
            $vhd = $global:HVWorld.Vhds[$path]
            if ($vhd -and -not $vhd.PSObject.Properties['ParentPath']) { $vhd | Add-Member -NotePropertyName ParentPath -NotePropertyValue '' }
            $path = $(if ($vhd) { "$($vhd.ParentPath)" } else { '' })
        }
    }
}

# A VM is put on this server ('host') or on a node. A node VM gets a cluster role unless -NoRole; a VM without a role is not clustered.
function global:Add-HVMoveVm {
    param($W, [string]$Where, $Vm, [switch]$NoRole)
    $key = Resolve-HVMoveWhere $Where
    Set-HVMoveList -Where $key -List (@(Get-HVMoveList -Where $key) + $Vm)
    $computer = $(if ($key -eq 'host') { "$env:COMPUTERNAME" } else { $key })
    foreach ($card in @($Vm.TestNics)) { $card | Add-Member -NotePropertyName ComputerName -NotePropertyValue $computer -Force }
    Register-HVMoveFiles -Where $key -Vm $Vm
    if ($key -ne 'host' -and -not $NoRole) { Add-HVMoveRole -W $W -Vm $Vm -Node $key } else { $Vm.IsClustered = $false }
    return $Vm
}

# A VM of the world by name on one computer ('host' or a node), or $null.
function global:Get-HVMoveVmOn {
    param($W, [string]$Where, [string]$Name)
    return (@(Get-HVMoveList -Where (Resolve-HVMoveWhere $Where)) | Where-Object { $_.Name -eq $Name } | Select-Object -First 1)
}

# Where the id is registered: a list of @{ Where = 'host' or the node's full name; Vm }.
function global:Get-HVMoveWhere {
    param([string]$Id)
    $found = @()
    foreach ($vm in @(Get-HVMoveList -Where 'host')) { if ("$($vm.VMId)" -ieq $Id) { $found += @{ Where = 'host'; Vm = $vm } } }
    foreach ($fqdn in @($global:HVWorld.Nodes.Keys | Sort-Object)) {
        foreach ($vm in @(Get-HVMoveList -Where $fqdn)) { if ("$($vm.VMId)" -ieq $Id) { $found += @{ Where = $fqdn; Vm = $vm } } }
    }
    return @($found)
}

# The VMs of the cluster side of the move world: two running VMs and one Off VM on the nodes, one VM of the platform itself.
function global:Add-HVMoveClusterVms {
    param($W)
    $web = New-HVMoveVm -Name 'APP-WEB01' -Extra @{ Cpu = 4; MemGB = 16; DiskGB = 200; UsedGB = 96 }
    $sql = New-HVMoveVm -Name 'APP-SQL01' -Extra @{ Cpu = 8; MemGB = 32; DiskGB = 600; UsedGB = 400 }
    $db = New-HVMoveVm -Name 'APP-DB02' -State 'Off' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 30 }
    $bridge = New-HVMoveVm -Name 'azl-old-arcbridge-control-plane-0-7f3c' -Extra @{ MemGB = 16; DiskGB = 100; UsedGB = 40 }
    foreach ($pair in @(@('azl-n1', $web), @('azl-n1', $sql), @('azl-n2', $db), @('azl-n3', $bridge))) {
        $null = Add-HVMoveVm -W $W -Where $pair[0] -Vm $pair[1]
    }
}
