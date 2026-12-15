# The stand-in world of phase 5, part 7: the state of a node, "not found" answers, a role that leaves late, a cluster that moves a
# VM by itself, the port profile of a card, the ping of a VM and the signed-in account. ASCII only.

# An error of the category ObjectNotFound, as a command writes it (Write-Error: it throws under -ErrorAction Stop and is silent under
# SilentlyContinue, as the real one).
function global:Write-HVMoveNotFound {
    param([string]$Text, $Target = $null)
    Write-Error -Message $Text -Category ObjectNotFound -ErrorId 'ObjectNotFound,Test.World' -TargetObject $Target
}

# IsClustered of a VM that lost its role stays true for UnclusterPolls reads of the VM by its id (PollsLeft), then turns false.
function global:Step-HVMoveUncluster {
    param($Vm)
    if (-not $Vm.PSObject.Properties['PollsLeft']) { return }
    if ([int]$Vm.PollsLeft -gt 0) { $Vm.PollsLeft = [int]$Vm.PollsLeft - 1; return }
    $Vm.IsClustered = $false
    $Vm.PSObject.Properties.Remove('PollsLeft')
}

# The cluster moves a VM from one node to another: its list, the role's owner and the folders (the storage is shared by the nodes).
function global:Move-HVMoveBetweenNodes {
    param($Found, [string]$To)
    $W = $global:HVWorld
    if (-not $W.Nodes.ContainsKey($To)) { throw "The world has no node $To." }
    $vm = $Found.Vm
    Set-HVMoveList -Where $Found.Where -List @(Get-HVMoveList -Where $Found.Where | Where-Object { -not [object]::ReferenceEquals($_, $vm) })
    Set-HVMoveList -Where $To -List (@(Get-HVMoveList -Where $To) + $vm)
    foreach ($nic in @($vm.TestNics)) { $nic | Add-Member -NotePropertyName ComputerName -NotePropertyValue $To -Force }
    $role = $W.ClusterRoles["$($vm.VMId)".ToLower()]
    if ($role) { $role.Owner = (($To -split '\.')[0]).ToUpper() }
    $mine = ConvertTo-HVMoveKey $vm.Path
    $from = Get-HVMoveFolders -Where $Found.Where
    foreach ($k in @($from.Keys)) { if ($k -eq $mine -or $k.StartsWith($mine + '\')) { (Get-HVMoveFolders -Where $To)[$k] = @($from[$k]) } }
}

# World key ClusterMovesVm (VM name -> node): after ClusterMovesAfter reads (default 1) of the group of that VM the cluster moves it.
function global:Invoke-HVMoveClusterMoves {
    param([string]$Id)
    $W = $global:HVWorld
    $found = Get-HVMoveClusterVm -Id $Id
    if (-not $found -or -not $W.ClusterMovesVm -or -not $W.ClusterMovesVm.ContainsKey("$($found.Vm.Name)")) { return }
    if ($null -eq $W.ClusterMovesReads) { $W.ClusterMovesReads = @{} }
    $name = "$($found.Vm.Name)"
    $W.ClusterMovesReads[$name] = [int]$W.ClusterMovesReads[$name] + 1
    $after = $(if ($W.ClusterMovesAfter) { [int]$W.ClusterMovesAfter } else { 1 })
    if ($W.ClusterMovesReads[$name] -lt $after) { return }
    $target = Resolve-HVMoveWhere "$($W.ClusterMovesVm[$name])"
    $W.ClusterMovesVm.Remove($name)
    Move-HVMoveBetweenNodes -Found $found -To $target
}

# A failure flag that is a text for every node, or a table node (full or short name) -> text. '' = no failure.
function global:Get-HVMoveNodeFlag {
    param([string]$Key, [string]$Name)
    $flag = $global:HVWorld[$Key]
    if ($flag -is [string]) { return $flag }
    if ($flag -isnot [hashtable]) { return '' }
    $short = (("$Name" -split '\.')[0]).ToUpper()
    foreach ($k in @($flag.Keys)) { if ((("$k" -split '\.')[0]).ToUpper() -eq $short) { return "$($flag[$k])" } }
    return ''
}

# One node as Get-ClusterNode shows it: the state the cluster has (Up, Down, Paused, Joining), or the one in NodeNow, and its drain status.
function global:New-HVMoveClusterNode {
    param($Row)
    $W = $global:HVWorld
    $words = @{ 0 = 'Up'; 1 = 'Down'; 2 = 'Paused'; 3 = 'Joining' }
    $state = $words[[int]$Row.State]; $drain = 'NotInitiated'
    foreach ($k in @($W.NodeNow.Keys)) {
        if ((("$k" -split '\.')[0]).ToUpper() -ne "$($Row.Name)") { continue }
        if ($W.NodeNow[$k].State) { $state = "$($W.NodeNow[$k].State)" }
        if ($W.NodeNow[$k].Drain) { $drain = "$($W.NodeNow[$k].Drain)" }
    }
    return [pscustomobject]@{ Name = "$($Row.Name)"; State = $state; DrainStatus = $drain }
}

# Get-ClusterNode: every node, or the one that -Name names (short or full name). Not named: an ObjectNotFound error.
function global:Get-HVMoveClusterNodes {
    param($Name)
    $W = $global:HVWorld
    $rows = @($W.Cluster.Nodes)
    if ($null -ne $Name) {
        $short = (("$Name" -split '\.')[0]).ToUpper()
        $rows = @($rows | Where-Object { "$($_.Name)" -eq $short })
        if ($rows.Count -eq 0) { Write-HVMoveNotFound -Text "The cluster node '$Name' was not found." -Target "$Name"; return }
    }
    foreach ($r in $rows) {
        $text = Get-HVMoveNodeFlag -Key 'NodeNowFails' -Name "$($r.Name)"
        if ($text) { throw $text }
        New-HVMoveClusterNode -Row $r
    }
}

# The port profile that the network controller put on a card (TestProfile of the card), for the feature id of that profile only.
function global:Get-HVMovePortFeature {
    param($Card, [string]$FeatureId)
    $fails = $global:HVWorld.PortFeatureFails
    $mac = ("$($Card.MacAddress)".ToUpper()) -replace '[-:]', ''
    if ($fails -is [string] -and $fails) { throw $fails }
    if ($fails -is [hashtable] -and $fails.ContainsKey($mac)) { throw "$($fails[$mac])" }
    if (-not "$($Card.TestProfile)" -or "$FeatureId" -ne '9940cd46-8b06-43bb-b9d5-93d50381fd56') { return }
    $setting = [pscustomobject]@{ ProfileId = [guid]"$($Card.TestProfile)"; ProfileData = 1 }
    [pscustomobject]@{ FeatureId = [guid]$FeatureId; SettingData = $setting }
}

# The VM that has this IP address on one of its cards, on this server or on a node, or $null.
function global:Get-HVMoveVmByIp {
    param([string]$Ip)
    $places = @('host') + @($global:HVWorld.Nodes.Keys)
    foreach ($where in $places) {
        foreach ($vm in @(Get-HVMoveList -Where $where)) {
            if (@($vm.TestNics | ForEach-Object { $_.IPAddresses }) -contains $Ip) { return $vm }
        }
    }
    return $null
}

# Get-PathLatency: the milliseconds of a ping, or $null when it does not answer. GuestPing (IP -> bool) decides when it names the
# address; else a VM of the world answers while it runs (and until it moved, for a name in GuestLostAfterMove); any other address
# answers as before.
function global:Get-HVMovePing {
    param([string]$ComputerName)
    $W = $global:HVWorld
    if ($W.GuestPing -and $W.GuestPing.ContainsKey($ComputerName)) { if ([bool]$W.GuestPing[$ComputerName]) { return 0.8 } else { return $null } }
    $vm = Get-HVMoveVmByIp -Ip $ComputerName
    if (-not $vm) { return 0.8 }
    if ("$($vm.State)" -ne 'Running') { return $null }
    if ([int]$vm.MoveCount -gt 0 -and @($W.GuestLostAfterMove) -contains "$($vm.Name)") { return $null }
    return 0.8
}

function global:Install-HVMocksMoveNode {
    Mock Get-ClusterNode {
        Add-HVMoveCall 'Get-ClusterNode' @{ Cluster = $Cluster; Name = "$Name" }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterNode'
        Get-HVMoveClusterNodes -Name $Name
    }
    Mock Get-VMSwitchExtensionPortFeature {
        Add-HVMoveCall 'Get-VMSwitchExtensionPortFeature' @{ Card = "$($VMNetworkAdapter.Name)"; Mac = "$($VMNetworkAdapter.MacAddress)"
            FeatureId = "$FeatureId"; Host = "$($VMNetworkAdapter.ComputerName)" }
        Get-HVMovePortFeature -Card $VMNetworkAdapter -FeatureId "$FeatureId"
    }
    Mock Get-PathLatency { Add-HVCall 'Get-PathLatency'; Get-HVMovePing -ComputerName $ComputerName }
}

# The token of the signed-in account and its flag, as phase 5 asks for them (the product functions are replaced; the world keys
# are TokenSids, TokenSidsFail, AccountSensitive and AccountFlagFails). Default: no Protected Users, not sensitive.
function global:Install-HVMocksMoveAccount {
    Mock Get-MoveTokenSids {
        if ($global:HVWorld.TokenSidsFail) { throw "$($global:HVWorld.TokenSidsFail)" }
        @($global:HVWorld.TokenSids)
    }
    Mock Get-MoveAccountFlag {
        if ($global:HVWorld.AccountFlagFails) { throw "$($global:HVWorld.AccountFlagFails)" }
        [bool]$global:HVWorld.AccountSensitive
    }
}

# The rights of a move, as flows T, I and O read them for the signed-in account before anything is asked: all there. The world key
# Rights holds other rows (New-RightsRow) for a test of an account that lacks one.
function global:Install-HVMocksMoveRights {
    Mock Get-RightsMoveRows {
        if ($global:HVWorld.Rights) { return @($global:HVWorld.Rights) }
        @(New-RightsRow -Key 'Admin' -Result 'PASS' -Found 'this session runs as an administrator')
    }
}

# The processors of this server for the sums of the marking: 64 logical processors and none in use, unless the world says otherwise
# (world key HostCpuCount: @{ Logical; Now }).
function global:Install-HVMocksMoveBudget {
    Mock Get-MoveHostCpu {
        if ($global:HVWorld.HostCpuCount) { return $global:HVWorld.HostCpuCount }
        @{ Logical = 64; Now = 0 }
    }
}

# The account of the test: -ProtectedUsers puts the group Protected Users (SID ending in -525) into the token, -Sensitive sets the flag
# "sensitive and cannot be delegated", -TokenFails / -FlagFails make that read throw the text.
function global:Set-HVMoveAccount {
    param($W, [switch]$ProtectedUsers, [switch]$Sensitive, [string]$TokenFails = '', [string]$FlagFails = '')
    $sids = @('S-1-5-21-111-222-333-513', 'S-1-5-32-544')
    if ($ProtectedUsers) { $sids += 'S-1-5-21-111-222-333-525' }
    $W.TokenSids = $sids; $W.AccountSensitive = [bool]$Sensitive; $W.TokenSidsFail = $TokenFails; $W.AccountFlagFails = $FlagFails
}
