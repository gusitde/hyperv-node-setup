# The stand-in world of phase 5 (Move VMs), part 1: the stubs with the real parameter names, the call record and the world builder.
# Part 2 (Extra.MoveEngine.ps1) is Compare-VM and Move-VM, part 3 (Extra.MoveFiles.ps1) the folders on a node and the system reads,
# part 4 (Extra.MoveMocks.ps1) the cluster commands and Install-HVMocksMove, part 5 (Extra.MoveVm.ps1) the VMs, cards and disks,
# part 6 (Extra.MoveStorage.ps1) roles, volumes and the storage pool, part 7 (Extra.MoveNode.ps1) the node state, not found, polls,
# ping and the account, part 8 (Extra.MoveRecord.ps1) the record file. ASCII only.
#
# Call order in BeforeEach:  Reset-HV -Kind 'ended'; Install-HVMocks; Add-HVCluster; Set-HVLinkDone; Add-HVMoveWorld -W $W;
#                            Install-HVMocksMove   (last: a mock made later elsewhere can hide one of these)
#                            or just Initialize-HVMoveTest
#
# World keys of phase 5 (all set by Add-HVMoveWorld; change them in the test):
#   ClusterTools       $true: the cluster commands exist here; $false: Get-Command finds none (a fresh server)
#   ClusterToolsRestart  'No' (default) or 'Yes': what Install-WindowsFeature RSAT-Clustering-PowerShell reports
#   ClusterToolsFail   text: that Install-WindowsFeature throws it
#   ClusterVolumes     the shared volumes: @{ Name; Path; State; FreeGB; SizeGB } (Add-HVMoveVolume)
#   ClusterRoles       VM id (lower case text) -> @{ Name; State; Owner; Priority; Preferred; Types; VMId; AntiAffinity; FailoverThreshold;
#                      FailoverPeriod; AutoFailback } (Add-HVMoveRole)
#   ClusterReadFails   text: Get-ClusterGroup, Get-ClusterSharedVolume, Get-ClusterResource, Get-ClusterOwnerNode throw it
#   ClusterRemoveFails / ClusterAddFails   text: Remove-ClusterGroup / Add-ClusterVirtualMachineRole throw it
#   RoleRemovalStops   $true: the VM is Off after Remove-ClusterGroup;  RoleAddStops  the same for Add-ClusterVirtualMachineRole
#   UnclusterPolls     n: IsClustered of the VM stays true for n reads of the VM (Get-VM) after Remove-ClusterGroup; 999999 = never clears
#   ClusterMovesVm     VM name -> node: after ClusterMovesAfter reads of its group (default 1) the cluster moves the VM there
#   NodeNow            node (full or short name) -> @{ State; Drain }: what Get-ClusterNode says; default from the cluster, Drain NotInitiated
#   NodeNowFails       text, or node -> text: Get-ClusterNode throws it
#   MoveNotFound       'error' (default): Get-VM -Id and Get-ClusterGroup -VMId throw ObjectNotFound for what is not there; 'empty': nothing
#   MoveIncompat       VM name -> @( @{ Message; MessageId } ): what Compare-VM reports besides the 33012 entries
#   MoveClusteredRefusal  @( @{ Message; MessageId } ) or a text: what Compare-VM says (or throws) for a VM that has a cluster role,
#                      towards this server
#   MoveCompareFails   text (every VM) or VM name -> text: Compare-VM throws it
#   MoveFails          text (every VM) or VM name -> text: Move-VM throws it, nothing is moved
#   MoveLeavesTwin     $true or a list of VM names: after Move-VM a copy of the VM (same id, Off) stays on the source
#   MoveLeavesFiles    VM name -> file names: left in the destination folder when Move-VM throws
#   MoveLeftBehind     VM name -> file names: stay in the source folder after a Move-VM that worked (@() = an empty folder stays)
#   RepairTouchesSource  $true or a list of VM names: the Source of a 33012 entry is the live card, so a repair changes the running VM
#   PortFeatureFails   text, or card MAC -> text: Get-VMSwitchExtensionPortFeature throws it
#   GuestPing          IP address -> $true or $false: whether a ping answers (default: a VM of the world answers)
#   GuestLostAfterMove VM names whose addresses stop answering once Move-VM moved them
#   HostFolders        folder key (lower case, no trailing backslash) -> file names: the folders that exist on this server
#   HostFreeMemGB, HostBuild   free memory and Windows build of this server (the build of the nodes: no gap by default)
#   HostCimFails       class -> text: that read of this server throws it
#   TokenSids, TokenSidsFail, AccountSensitive, AccountFlagFails   the token of the signed-in account (Install-HVMocksMoveAccount)
#   MoveCalls          the arguments of every changing or cluster command (Get-HVMoveCalls)
# Per node ($W.Nodes[fqdn]): VMs, Switches (names), Cap.Free (free memory in bytes), Wssd ($true: service wssdagent exists), Folders (folder
#   key -> file names), Links (folder keys that are links), ShareFails (text: its administrative share cannot be read), CimThrow (text:
#   Win32_OperatingSystem and Win32_Service throw it), CimFails (class -> text: that class throws it), VDisks, Pools (Extra.MoveStorage).

# Stubs: the existing Get-VM and Get-VMDvdDrive get the parameters that phase 5 needs, the rest is new. Get-VMSwitchExtensionPortFeature
# has no -ComputerName in the parameter set of -VMNetworkAdapter: the card object read from a node carries its host.
function global:Get-VM { [CmdletBinding()] param($Name, $ComputerName, [guid]$Id) }
function global:Get-VMDvdDrive { [CmdletBinding()] param([string]$VMName, $VM) }
function global:Compare-VM {
    [CmdletBinding()]
    param($VM, [string]$DestinationHost, [switch]$IncludeStorage, [string]$DestinationStoragePath, $CompatibilityReport, [string[]]$ComputerName,
        [string]$Path, [switch]$Register)
}
function global:Import-VM { [CmdletBinding()] param($CompatibilityReport) }
function global:Move-VM {
    [CmdletBinding()]
    param($VM, [string]$DestinationHost, [switch]$IncludeStorage, [string]$DestinationStoragePath, $CompatibilityReport, [switch]$PassThru)
}
function global:Connect-VMNetworkAdapter { [CmdletBinding()] param($VMNetworkAdapter, [string]$SwitchName, [switch]$PassThru) }
function global:Disconnect-VMNetworkAdapter { [CmdletBinding()] param($VMNetworkAdapter, [switch]$PassThru) }
function global:Get-VMSwitchExtensionPortFeature {
    [CmdletBinding()]
    param([Parameter(ParameterSetName = 'Card')]$VMNetworkAdapter, [Parameter(ParameterSetName = 'Vm')]$VMName,
        [Parameter(ParameterSetName = 'Vm')]$ComputerName, [Parameter(ParameterSetName = 'Card')][Parameter(ParameterSetName = 'Vm')][guid]$FeatureId)
}
function global:Get-CimAssociatedInstance { [CmdletBinding()] param($InputObject, [string]$ResultClassName, [string]$Namespace) }
function global:Get-ClusterGroup { [CmdletBinding()] param([string]$Cluster, $Name, [guid[]]$VMId) }
function global:Remove-ClusterGroup {
    [CmdletBinding()]
    param([string]$Cluster, $Name, [guid[]]$VMId, [switch]$RemoveResources, [switch]$Force)
}
function global:Add-ClusterVirtualMachineRole { [CmdletBinding()] param([string]$Cluster, [guid[]]$VMId, $VirtualMachine, [string]$Name) }
function global:Get-ClusterSharedVolume { [CmdletBinding()] param([string]$Cluster, $Name) }
function global:Get-ClusterResource { [CmdletBinding()] param([string]$Cluster, $Name) }
function global:Get-ClusterParameter { [CmdletBinding()] param($InputObject, [string]$Name) }
function global:Get-ClusterOwnerNode { [CmdletBinding()] param([string]$Cluster, $Group) }
function global:Get-ClusterNode { [CmdletBinding()] param([string]$Cluster, $Name) }
function global:Start-ClusterGroup { [CmdletBinding()] param([string]$Cluster, $Name) }

foreach ($cmd in 'Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter', 'Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole') {
    if ($global:HVChangingCmdlets -notcontains $cmd) { $global:HVChangingCmdlets = @($global:HVChangingCmdlets) + $cmd }
}

# The calls of phase 5 with their arguments: every changing or cluster command is counted with Add-HVCall and kept here.
function global:Add-HVMoveCall {
    param([string]$Name, [hashtable]$Values = @{})
    Add-HVCall $Name
    if ($null -eq $global:HVWorld.MoveCalls) { $global:HVWorld.MoveCalls = New-Object System.Collections.ArrayList }
    [void]$global:HVWorld.MoveCalls.Add([pscustomobject]@{ Name = $Name; Args = $Values })
}

# The recorded calls (one command name, or all).
function global:Get-HVMoveCalls {
    param([string]$Name = '')
    $all = @($global:HVWorld.MoveCalls)
    if (-not $Name) { return $all }
    return @($all | Where-Object { $_.Name -eq $Name })
}

# A computer as a key: 'host' for this server, else the lower case full name of a node (AZL-N1 -> azl-n1.corp.example).
function global:Resolve-HVMoveWhere {
    param([string]$Name)
    $n = "$Name".Trim().ToLower()
    $me = "$env:COMPUTERNAME".ToLower()
    if (-not $n -or $n -eq 'host' -or $n -eq $me -or $n -eq "$me.corp.example") { return 'host' }
    if ($n.Contains('.')) { return $n }
    return "$n.corp.example"
}

# The usual start of a test of phase 5, for BeforeEach: a finished host, the cluster with the link done, the move world, the mocks.
function global:Initialize-HVMoveTest {
    Reset-HV -Kind 'ended'
    Install-HVMocks
    Add-HVCluster -W $global:HVWorld
    Set-HVLinkDone -W $global:HVWorld
    Add-HVMoveWorld -W $global:HVWorld
    Install-HVMocksMove
    Clear-HVRun
}

# The keys of the world that every move test starts from (see the list above).
function global:Set-HVMoveKeys {
    param($W)
    $W.ClusterTools = $true; $W.ClusterToolsRestart = 'No'; $W.ClusterRoles = @{}; $W.ClusterVolumes = @()
    $W.MoveCalls = New-Object System.Collections.ArrayList
    $W.HostFolders = @{}; $W.HostFreeMemGB = 128; $W.HostCimFails = @{}
    $W.HostBuild = "$((@($W.Nodes.Values) | Select-Object -First 1).Cap.Build)"
    $W.MoveIncompat = @{}; $W.MoveCompareFails = $null; $W.MoveFails = @{}; $W.MoveLeavesTwin = @(); $W.MoveClusteredRefusal = $null
    $W.MoveLeavesFiles = @{}; $W.MoveLeftBehind = @{}; $W.RepairTouchesSource = @(); $W.PortFeatureFails = $null
    $W.RoleRemovalStops = $false; $W.RoleAddStops = $false; $W.UnclusterPolls = 0
    $W.ClusterMovesVm = @{}; $W.ClusterMovesAfter = 1; $W.ClusterMovesReads = @{}; $W.NodeNow = @{}; $W.NodeNowFails = $null; $W.MoveNotFound = 'error'
    $W.GuestPing = @{}; $W.GuestLostAfterMove = @()
    $W.TokenSids = @('S-1-5-21-111-222-333-513', 'S-1-5-32-544'); $W.TokenSidsFail = ''; $W.AccountSensitive = $false; $W.AccountFlagFails = ''
}

# The move world on top of Add-HVCluster, Add-HVEndState and Set-HVLinkDone: ids, cards with MAC addresses and cluster roles for
# the VMs of the nodes, a storage pool and two shared volumes (fixed), the cluster commands on this server, and the test VM on
# this server: running, with an id, and with the VLAN of the settings on its card.
function global:Add-HVMoveWorld {
    param($W)
    Set-HVMoveKeys -W $W
    foreach ($fqdn in @($W.Nodes.Keys)) { $W.Nodes[$fqdn].VDisks = @(); $W.Nodes[$fqdn].Pools = @() }
    Add-HVMovePool -W $W
    Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Vol1)' -Path 'C:\ClusterStorage\Volume1' -FreeGB 2600 -SizeGB 9000
    Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Vol2)' -Path 'C:\ClusterStorage\Volume2' -FreeGB 3000 -SizeGB 4000
    $W.HostVMs = @()
    $vlan = @(@($W.VMVlan) | Where-Object { $_ -and "$($_.OperationMode)" -eq 'Access' } | ForEach-Object { [int]$_.AccessVlanId }) | Select-Object -First 1
    $test = New-HVMoveVm -Name $W.VM.Name -Dir 'V:\Hyper-V' -Vlan ([int]$vlan) -Extra @{ MemGB = 8; DiskGB = 127; UsedGB = 11; Clustered = $false }
    $null = Add-HVMoveVm -W $W -Where 'host' -Vm $test
    Add-HVMoveClusterVms -W $W
}
