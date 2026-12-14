# The stand-in world of phase 5, part 9 (key 'proof'): what a scenario of flow T needs on
# top of the world of the other parts: a start, one call that runs the phase, and the readers of what is left where. It changes none of the
# world's own files. ASCII only.
#
#   Install-HVOldProof       the choice 'Prove the path' leads to the proof of earlier versions (Invoke-MoveTest) in this test
#   Install-HVProveWorld     what the proof of this version needs of the world: every right is there, and New-VM makes its VM on the node
#   Initialize-HVProofTest   Initialize-HVMoveTest, Install-HVOldProof, then the settings of the test (cluster AZL-OLD) in $global:HVProofCfg
#   Invoke-HVProof          queues the answers, runs Invoke-PhaseMove, returns @{ Exit; Calls; Text }
#   Get-HVProofPlaces       one line per VM of the world: 'name@place=State' (place: host or the node's short name), sorted
#   Get-HVProofOthers       the same list without the test VM; Initialize-HVProofTest keeps the first one in $global:HVProofOthers0
#   Get-HVProofRecord       the record file read back (a PSCustomObject), or $null when there is none
#   Get-HVProofCalls        the changing commands of the run as 'Name' (Move-VM, Connect-VMNetworkAdapter, ...) in order
#   Edit-HVProofTrip        changes fields of the latest entry 'test to the cluster' in the record file (a trip as an older run left it)
#   Remove-HVProofVm        takes a VM away from every computer of the world (the test VM found nowhere)
#   Invoke-HVProofOutCheck  flow O with one running VM of this server (APP-NEW01) up to the check of O.1 and a no to O.2: the node by number

# The answers of a whole proof: the phase's choice, the node, the volume, the live question, then T.2, T.3, T.5 and T.6.
$global:HVProofAll = @('1', '1', '1', 'y', 'y', 'y', 'y', 'y')

# For a test about the proof of earlier versions (the trip of this server's test VM to a node and back). The wizard still runs
# that flow to finish such a trip (Test-MoveProveOldTrip); the choice of the page leads to it in the test that calls this.
function global:Install-HVOldProof {
    Mock Invoke-MoveProve { param($Run) Invoke-MoveTest -Run $Run }
}

# For a test of the proof of this version (the wizard makes a test VM in the cluster and moves it to this server): the rights of
# the account are all there, and New-VM adds its VM, off and without a cluster role, to the node it names, and notes its call.
function global:Install-HVProveWorld {
    Mock Get-RightsMoveRows { @(New-RightsRow -Key 'Admin' -Result 'PASS' -Found 'this session runs as an administrator') }
    Mock New-VM {
        Add-HVMoveCall 'New-VM' @{ ComputerName = "$ComputerName"; Name = "$Name"; Path = "$Path"; NewVHDPath = "$NewVHDPath"; Version = "$Version" }
        $made = New-HVMoveVm -Name $Name -State 'Off' -Dir $Path -StartAction 'Nothing'
        $null = Add-HVMoveVm -W $global:HVWorld -Where "$ComputerName" -Vm $made -NoRole
        $made
    }
}

function global:Initialize-HVProofTest {
    Initialize-HVMoveTest
    Install-HVOldProof
    $global:HVProofCfg = New-HVCfg -Extra @{ ClusterName = 'azl-old' }
    $global:HVProofOthers0 = @(Get-HVProofOthers)
}

# Runs phase 5 with these answers. Answers left over from an earlier run are dropped; what is not queued is answered with Enter (no).
# Returns @{ Exit; Calls (the changing commands); Text }.
function global:Invoke-HVProof {
    param([string[]]$Answers = $global:HVProofAll)
    Clear-HVRun
    $global:HVAnswers.Clear()
    Set-HVAnswers $Answers
    $out = Invoke-PhaseMove -Cfg $global:HVProofCfg
    return @{ Exit = (Get-HVExit $out); Calls = @(Get-HVProofCalls); Text = @($global:HVConsole) }
}

# The commands that change something and that phase 5 counts, in the order they ran.
function global:Get-HVProofCalls {
    $names = 'Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter', 'Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole',
    'Install-WindowsFeature'
    return @(@($global:HVCalls) | Where-Object { $names -contains $_ })
}

# How many times one changing command ran in the last run.
function global:Get-HVProofCount {
    param([string]$Name)
    return @(Get-HVProofCalls | Where-Object { $_ -eq $Name }).Count
}

# Where every VM of the world is: 'name@place=State', sorted. The place is 'host' or the short name of the node.
function global:Get-HVProofPlaces {
    $W = $global:HVWorld
    $found = @()
    foreach ($vm in @($W.HostVMs)) { $found += "$($vm.Name)@host=$($vm.State)" }
    foreach ($fqdn in @($W.Nodes.Keys)) {
        $short = ($fqdn -split '\.')[0]
        foreach ($vm in @($W.Nodes[$fqdn].VMs)) { $found += "$($vm.Name)@$short=$($vm.State)" }
    }
    return @($found | Sort-Object)
}

# The record file read back, or $null.
function global:Get-HVProofRecord {
    $path = Get-HVMoveRecordPath
    if (-not [System.IO.File]::Exists($path)) { return $null }
    return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}

# The lines of the last run that match, as one text (for a test that only wants to know whether a sentence was said).
function global:Get-HVProofText {
    return (@($global:HVConsole) -join "`n")
}

# Changes fields of the latest entry 'test to the cluster' in the record file: -Set @{ clustered = $null; result = 'moving' }.
function global:Edit-HVProofTrip {
    param([hashtable]$Set)
    $path = Get-HVMoveRecordPath
    $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    $trip = @($json.moves | Where-Object { $_.way -eq 'test to the cluster' })[-1]
    foreach ($key in $Set.Keys) { $trip | Add-Member -NotePropertyName $key -NotePropertyValue $Set[$key] -Force }
    [System.IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $json -Depth 6), [System.Text.Encoding]::ASCII)
}

# Takes a VM (by name) away from this server and from every node: nobody holds it any more.
function global:Remove-HVProofVm {
    param([string]$Name)
    $W = $global:HVWorld
    $W.HostVMs = @($W.HostVMs | Where-Object { "$($_.Name)" -ne $Name })
    foreach ($fqdn in @($W.Nodes.Keys)) { $W.Nodes[$fqdn].VMs = @($W.Nodes[$fqdn].VMs | Where-Object { "$($_.Name)" -ne $Name }) }
}

# Flow O up to its first step that changes: the VM APP-NEW01 runs on this server (made once), is marked, the place is the node with this
# number in the list (the first volume, a yes to the live question), and O.2 is answered with no. Returns what Invoke-HVProof returns.
function global:Invoke-HVProofOutCheck {
    param([string]$NodeNumber)
    $W = $global:HVWorld
    if (-not (Get-HVMoveVmOn -W $W -Where 'host' -Name 'APP-NEW01')) {
        $vm = New-HVMoveVm -Name 'APP-NEW01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Add-HVMoveVm -W $W -Where 'host' -Vm $vm
    }
    $global:HVCanReadKey = $true
    Set-HVKeys @('1', 'Enter')
    return (Invoke-HVProof -Answers @('3', $NodeNumber, '1', 'y', 'n'))
}

# Where every VM of the world is except the test VM (it is VM01, or CON in the test of a device name): they must never move in a proof.
function global:Get-HVProofOthers {
    return @(Get-HVProofPlaces | Where-Object { $_ -notmatch '^(VM01|CON)@' })
}
