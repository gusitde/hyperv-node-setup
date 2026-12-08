# The stand-in world of phase 5, part 2: where the VMs are, Compare-VM and Move-VM. ASCII only.
# Compare-VM never changes anything. Move-VM -CompatibilityReport takes the VM object out of the list of its computer and puts it
# into the list of the destination (this server: $W.HostVMs, a node: $W.Nodes[fqdn].VMs). With -IncludeStorage its Path and
# the paths of its disks become the destination folder and the folder it left is gone. Not modelled: the free memory of the
# computers and the free space of the volumes do not change with a move.

# A folder path as a key of the folder lists: lower case, no trailing backslash.
function global:ConvertTo-HVMoveKey {
    param([string]$Path)
    return ("$Path".Replace('/', '\').TrimEnd('\')).ToLower()
}

# The VMs on one computer: 'host' (this server: the list of the world, else the test VM) or the full name of a node.
function global:Get-HVMoveList {
    param([string]$Where)
    $W = $global:HVWorld
    if ($Where -eq 'host') {
        if ($null -ne $W.HostVMs) { return @($W.HostVMs) }
        if ($W.VM) { return @($W.VM) }
        return @()
    }
    if (-not $W.Nodes.ContainsKey($Where)) { return @() }
    return @($W.Nodes[$Where].VMs)
}

function global:Set-HVMoveList {
    param([string]$Where, $List)
    if ($Where -eq 'host') { $global:HVWorld.HostVMs = @($List); return }
    $global:HVWorld.Nodes[$Where].VMs = @($List)
}

# The folders that exist on one computer: folder key -> file names.
function global:Get-HVMoveFolders {
    param([string]$Where)
    $W = $global:HVWorld
    if ($Where -eq 'host') {
        if ($null -eq $W.HostFolders) { $W.HostFolders = @{} }
        return $W.HostFolders
    }
    if ($null -eq $W.Nodes[$Where].Folders) { $W.Nodes[$Where].Folders = @{} }
    return $W.Nodes[$Where].Folders
}

# The names of the switches that a computer has.
function global:Get-HVMoveSwitches {
    param([string]$Where)
    $W = $global:HVWorld
    if ($Where -eq 'host') { return @($W.Switches | ForEach-Object { "$($_.Name)" }) }
    $items = @($W.Nodes[$Where].Switches)
    return @($items | ForEach-Object { if ($_ -is [string]) { $_ } else { "$($_.Name)" } })
}

# The text of a failure flag of the world: the flag is a text for every VM, or a table by VM name. '' = no failure.
function global:Get-HVMoveFlagText {
    param([string]$Key, [string]$Name)
    $flag = $global:HVWorld[$Key]
    if ($null -eq $flag) { return '' }
    if ($flag -is [hashtable]) { if ($flag.ContainsKey($Name)) { return "$($flag[$Name])" } else { return '' } }
    return "$flag"
}

# The computer that a destination name stands for: 'host' or a node that answers; else the error of the real command.
function global:Resolve-HVMoveDestination {
    param([string]$DestinationHost)
    $W = $global:HVWorld
    $where = Resolve-HVMoveWhere $DestinationHost
    $unknown = ($where -ne 'host' -and -not $W.Nodes.ContainsKey($where))
    $closed = ($where -ne 'host' -and $W.Ports["${where}:5985"] -eq $false)
    if ($unknown -or $closed -or @($W.VmRowsFail) -contains $where) {
        throw "Cannot connect to the server '$DestinationHost': the destination does not answer (the WinRM service)."
    }
    return $where
}

# The entries of the report: a 33012 for every card whose switch the destination lacks, and what the world key MoveIncompat says.
function global:Get-HVMoveIncompat {
    param($Report)
    $list = @()
    $have = @(Get-HVMoveSwitches -Where $Report.Where)
    foreach ($nic in @($Report.Nics)) {
        $s = "$($nic.SwitchName)"
        if ($s -and ($have -notcontains $s)) {
            $list += [pscustomobject]@{ Message = "Could not find Ethernet switch '$s'."; MessageId = 33012; Source = $nic }
        }
    }
    $extra = $global:HVWorld.MoveIncompat
    if ($extra -and $extra.ContainsKey("$($Report.VM.Name)")) {
        foreach ($e in @($extra["$($Report.VM.Name)"])) {
            $list += [pscustomobject]@{ Message = "$($e.Message)"; MessageId = [int]$e.MessageId; Source = $e.Source }
        }
    }
    return @($list + @(Get-HVMoveClusteredRefusal -Report $Report))
}

# What Hyper-V says for a VM that still has its cluster role when it goes to this server (world key MoveClusteredRefusal): a list
# of entries, or a text that Compare-VM throws. Once the role is gone it says nothing of the kind.
function global:Get-HVMoveClusteredRefusal {
    param($Report)
    $key = $global:HVWorld.MoveClusteredRefusal
    $role = $global:HVWorld.ClusterRoles["$($Report.VM.VMId)".ToLower()]
    if ($null -eq $key -or -not $role -or $Report.Where -ne 'host') { return @() }
    if ($key -is [string]) { throw $key }
    return @($key | ForEach-Object { [pscustomobject]@{ Message = "$($_.Message)"; MessageId = [int]$_.MessageId; Source = $null } })
}

# True when a world key that is $true or a list of VM names names this VM.
function global:Test-HVMoveFlagName {
    param([string]$Key, [string]$Name)
    $flag = $global:HVWorld[$Key]
    return ($flag -eq $true -or @($flag) -contains $Name)
}

# Compare-VM -CompatibilityReport: the report is read again (the cards may have another switch now).
function global:Update-HVMoveReport {
    param($Report)
    $text = Get-HVMoveFlagText -Key 'MoveCompareFails' -Name "$($Report.VM.Name)"
    if ($text) { throw $text }
    $Report.Incompatibilities = @(Get-HVMoveIncompat -Report $Report)
    return $Report
}

# Compare-VM -VM -DestinationHost: the dry run. The report holds copies of the cards (Source of an entry is such a copy), or the
# live cards of the VM with the world key RepairTouchesSource (then a repair of the report changes the running VM).
function global:New-HVMoveReport {
    param($Vm, [string]$DestinationHost, [bool]$Storage, [string]$Folder)
    $places = @(Get-HVMoveWhere -Id "$($Vm.VMId)")
    if ($places.Count -eq 0) { throw "Hyper-V was unable to find a virtual machine with ID '$($Vm.VMId)'." }
    $where = Resolve-HVMoveDestination -DestinationHost $DestinationHost
    if ($where -eq $places[0].Where) { throw "The virtual machine '$($Vm.Name)' is on the destination server already." }
    $live = Test-HVMoveFlagName -Key 'RepairTouchesSource' -Name "$($Vm.Name)"
    $nics = @($places[0].Vm.TestNics | ForEach-Object { if ($live) { $_ } else { $_.PSObject.Copy() } })
    $report = [pscustomobject]@{ VM = $places[0].Vm; Source = $places[0].Where; Destination = $DestinationHost; Where = $where
        IncludeStorage = $Storage; DestinationStoragePath = $Folder; Nics = $nics; Incompatibilities = @() }
    return (Update-HVMoveReport -Report $report)
}

# The copy of a VM that stays behind when the world key MoveLeavesTwin says so.
function global:New-HVMoveTwin {
    param($Vm)
    $copy = $Vm.PSObject.Copy()
    $copy.State = 'Off'
    $copy.TestNics = @($Vm.TestNics | ForEach-Object { $_.PSObject.Copy() })
    $copy.TestDrives = @($Vm.TestDrives | ForEach-Object { $_.PSObject.Copy() })
    return $copy
}

# What Hyper-V refuses before it moves: a report with entries left, and a VM that a cluster role still holds.
function global:Test-HVMoveRefused {
    param($Report)
    $vm = $Report.VM
    $text = Get-HVMoveFlagText -Key 'MoveFails' -Name "$($vm.Name)"
    if ($text) { throw $text }
    if (@($Report.Incompatibilities).Count -gt 0) {
        throw "The virtual machine cannot be moved: $(@($Report.Incompatibilities)[0].Message)"
    }
    $role = $global:HVWorld.ClusterRoles["$($vm.VMId)".ToLower()]
    if ($role -and $Report.Source -ne 'host' -and $Report.Where -eq 'host') {
        throw "The virtual machine '$($vm.Name)' is a cluster role and cannot be moved to a server outside the cluster."
    }
}

# A move that failed can leave files in the destination folder (world key MoveLeavesFiles: VM name -> file names).
function global:Set-HVMoveLeftovers {
    param($Report)
    $left = $global:HVWorld.MoveLeavesFiles
    $name = "$($Report.VM.Name)"
    if (-not $left -or -not $left.ContainsKey($name) -or -not $Report.DestinationStoragePath) { return }
    (Get-HVMoveFolders -Where $Report.Where)[(ConvertTo-HVMoveKey $Report.DestinationStoragePath)] = @($left[$name])
}

# The VM changes its list, its cards their computer, and the cluster role its owner.
function global:Move-HVMoveVmObject {
    param($Report, $Vm, $Twin)
    $others = @(Get-HVMoveList -Where $Report.Source | Where-Object { -not [object]::ReferenceEquals($_, $Vm) })
    if ($Twin) { $others += $Twin }
    Set-HVMoveList -Where $Report.Source -List $others
    Set-HVMoveList -Where $Report.Where -List (@(Get-HVMoveList -Where $Report.Where) + $Vm)
    $label = $(if ($Report.Where -eq 'host') { "$env:COMPUTERNAME" } else { $Report.Where })
    foreach ($nic in @($Vm.TestNics)) { $nic | Add-Member -NotePropertyName ComputerName -NotePropertyValue $label -Force }
    $Vm.MoveCount = [int]$Vm.MoveCount + 1
    $role = $global:HVWorld.ClusterRoles["$($Vm.VMId)".ToLower()]
    if ($role) { $role.Owner = ((("$($Report.Where)") -split '\.')[0]).ToUpper() }
    if ($Report.Where -eq 'host') { $Vm.IsClustered = $false }
}

# Move-VM -CompatibilityReport: the VM changes its computer. Throws what Hyper-V would, and moves nothing then.
function global:Invoke-HVMoveExecute {
    param($Report)
    $vm = $Report.VM
    try { Test-HVMoveRefused -Report $Report } catch { Set-HVMoveLeftovers -Report $Report; throw }
    $places = @(Get-HVMoveWhere -Id "$($vm.VMId)" | Where-Object { $_.Where -eq $Report.Source })
    if ($places.Count -eq 0) { throw "Hyper-V was unable to find a virtual machine with ID '$($vm.VMId)' on '$($Report.Source)'." }
    $twin = $null
    if (Test-HVMoveFlagName -Key 'MoveLeavesTwin' -Name "$($vm.Name)") { $twin = New-HVMoveTwin -Vm $vm }
    $vm = $places[0].Vm
    for ($i = 0; $i -lt @($Report.Nics).Count; $i++) { $vm.TestNics[$i].SwitchName = $Report.Nics[$i].SwitchName }
    Move-HVMoveVmObject -Report $Report -Vm $vm -Twin $twin
    if ($Report.IncludeStorage -and $Report.DestinationStoragePath) {
        Move-HVMoveFiles -Vm $vm -From $Report.Source -To $Report.Where -Folder $Report.DestinationStoragePath
    }
}

# The arguments of Compare-VM and Move-VM as the test reads them back.
function global:Get-HVMoveArgs {
    param($Vm, $Report, [string]$DestinationHost, [bool]$Storage, [string]$Folder)
    $name = ''; $id = ''
    if ($Report) { $Vm = $Report.VM; $DestinationHost = "$($Report.Destination)"; $Storage = [bool]$Report.IncludeStorage
        $Folder = "$($Report.DestinationStoragePath)" }
    if ($Vm) { $name = "$($Vm.Name)"; $id = "$($Vm.VMId)" }
    return @{ VM = $name; Id = $id; DestinationHost = $DestinationHost; IncludeStorage = $Storage; DestinationStoragePath = $Folder
        FromReport = [bool]$Report }
}

function global:Install-HVMocksMoveEngine {
    Mock Compare-VM {
        $p = @{ Vm = $VM; DestinationHost = $DestinationHost; Storage = [bool]$IncludeStorage; Folder = $DestinationStoragePath }
        Add-HVMoveCall 'Compare-VM' (Get-HVMoveArgs @p -Report $CompatibilityReport)
        if ($CompatibilityReport) { return (Update-HVMoveReport -Report $CompatibilityReport) }
        $text = Get-HVMoveFlagText -Key 'MoveCompareFails' -Name "$($VM.Name)"
        if ($text) { throw $text }
        New-HVMoveReport @p
    }
    Mock Move-VM {
        $p = @{ Vm = $VM; DestinationHost = $DestinationHost; Storage = [bool]$IncludeStorage; Folder = $DestinationStoragePath }
        Add-HVMoveCall 'Move-VM' (Get-HVMoveArgs @p -Report $CompatibilityReport)
        $report = $CompatibilityReport
        if (-not $report) { $report = New-HVMoveReport @p }
        Invoke-HVMoveExecute -Report $report
        if ($PassThru) { $report.VM }
    }
    Install-HVMocksMoveCards
}

# Connect and Disconnect on a card: counted with their arguments, they change the card object they are given.
function global:Install-HVMocksMoveCards {
    Mock Connect-VMNetworkAdapter {
        $a = @{ Adapter = "$($VMNetworkAdapter.Name)"; Mac = "$($VMNetworkAdapter.MacAddress)"; SwitchName = $SwitchName
            Was = "$($VMNetworkAdapter.SwitchName)" }
        Add-HVMoveCall 'Connect-VMNetworkAdapter' $a
        $VMNetworkAdapter.SwitchName = $SwitchName
        if ($PassThru) { $VMNetworkAdapter }
    }
    Mock Disconnect-VMNetworkAdapter {
        $a = @{ Adapter = "$($VMNetworkAdapter.Name)"; Mac = "$($VMNetworkAdapter.MacAddress)"; Was = "$($VMNetworkAdapter.SwitchName)" }
        Add-HVMoveCall 'Disconnect-VMNetworkAdapter' $a
        $VMNetworkAdapter.SwitchName = ''
        if ($PassThru) { $VMNetworkAdapter }
    }
}
