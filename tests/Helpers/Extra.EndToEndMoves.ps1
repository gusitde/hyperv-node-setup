# Helpers of the end-to-end runs of step 5 (Scenario.EndToEndMoves.Tests.ps1): the same stand-in server as in the nine runs of
# Scenario.EndToEnd.Tests.ps1 (it is brought to the state after run 9 without storing anything), and the move world on top of it:
# the test VM running, a cluster with the cloud layer and its VMs, with fixed ids so that two captures are the same. ASCII only.

# One run of the earlier nine, not stored and not checked: the answers are queued and the wizard runs.
function global:Invoke-HVE2EEarlierRun {
    param([string[]]$Answers, [hashtable]$Bound = @{})
    Clear-HVRun
    Set-HVAnswers $Answers
    $null = Invoke-HyperVNode -Bound $Bound
}

# The server as the nine runs leave it: step 1 done (the ISO out of the DVD drive, the disk first to boot), the cluster AZL-OLD with
# its three nodes, steps 2, 3 and 4 done (their results are noted for the first page). The answers are those of the nine runs.
function global:Initialize-HVE2EEarlier {
    param([string]$Iso)
    Install-HVMocks; Install-HVE2EMocks
    Set-HVCanAsk $true
    Enable-HVMarking
    $a = @('1', '', '', '10.10.50.0/24', '', 'ExtSwitch', '', '', '', '', '', '', '', $Iso, 'n', 'n', 'y', 'y', 'yes', 'y', 'y')
    Invoke-HVE2EEarlierRun $a
    Complete-HVRestart
    Set-HVOneIp
    Invoke-HVE2EEarlierRun @('1', 'y', 'y', 'y', 'y', 'y', '', 'X')
    Invoke-HVE2EEarlierRun @('T', '', 'P', 'y', 'y', '', 'X')
    Set-HVScanFacts $global:HVWorld
    Add-HVE2ECluster -W $global:HVWorld
    Invoke-HVE2EEarlierRun @('2', 'AZL-OLD', 'y', 'y', 'y', 'y', 'y', 'y', '', 'X')
    Invoke-HVE2EEarlierRun @('3', 'y', '', 'X')
    Invoke-HVE2EEarlierRun @('4', '', 'X')
}

# A fixed id for a VM name: the same on every run (the ids show in the commands of step 5).
function global:Get-HVE2EVmId {
    param([string]$Name)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    $bytes = $md5.ComputeHash([System.Text.Encoding]::ASCII.GetBytes("hv-e2e-$Name"))
    return [guid]::new($bytes)
}

# The move world on the server: this is the cluster AZL-OLD with the cloud layer (the service of Azure Local on every node) and the
# VMs that step 5 meets on it. The test VM runs (the operator started it). VMs get fixed ids. The cluster commands are NOT here yet.
function global:Add-HVE2EMoveWorld {
    param($W)
    foreach ($fqdn in @($W.Nodes.Keys)) { $W.Nodes[$fqdn].VMs = @(); $W.Nodes[$fqdn].Wssd = $true }
    Add-HVMoveWorld -W $W
    foreach ($vm in @(Get-HVMoveList -Where 'host')) { Set-HVE2EVmId -Vm $vm }
    $off = Get-HVMoveVmOn -W $W -Where 'azl-n2' -Name 'APP-DB02'
    $null = Remove-HVMoveRole -VMId $off.VMId -Resources $true -Force $true
    foreach ($fqdn in @($W.Nodes.Keys)) { foreach ($vm in @($W.Nodes[$fqdn].VMs)) { Set-HVE2EVmId -Vm $vm } }
    $W.ClusterTools = $false
}

# The id of a VM of the world, and its role, by the fixed id.
function global:Set-HVE2EVmId {
    param($Vm)
    $id = Get-HVE2EVmId -Name $Vm.Name
    $old = "$($Vm.VMId)".ToLower()
    $Vm.VMId = $id; $Vm.Id = $id
    $roles = $global:HVWorld.ClusterRoles
    if ($roles -and $roles.ContainsKey($old)) {
        $role = $roles[$old]; $roles.Remove($old)
        $role.VMId = $id; $roles["$id".ToLower()] = $role
    }
}

# The New-VM of the proof of the path (task T.1): it makes its VM on the node it names, with a fixed id.
function global:Install-HVE2EProveMocks {
    Mock New-VM {
        Add-HVMoveCall 'New-VM' @{ ComputerName = "$ComputerName"; Name = "$Name"; Path = "$Path"; NewVHDPath = "$NewVHDPath"; Version = "$Version" }
        $made = New-HVMoveVm -Name $Name -State 'Off' -Dir $Path -StartAction 'Nothing'
        $null = Add-HVMoveVm -W $global:HVWorld -Where "$ComputerName" -Vm $made -NoRole
        Set-HVE2EVmId -Vm $made
        $made
    }
}

# One run of step 5 from the first page: the keys of the marked lists and the typed answers are queued, the wizard runs, the
# text is kept or compared (Save-HVE2ERun). Returns the exit code, the changing calls and the message of a run that differs ('').
function global:Invoke-HVE2EMoveRun {
    param([string]$Name, [string[]]$Answers, [string[]]$Keys = @())
    Clear-HVRun
    $global:HVCanReadKey = $true
    Set-HVKeys $Keys
    Set-HVAnswers $Answers
    $code = Get-HVExit (Invoke-HyperVNode -Bound @{})
    return [pscustomobject]@{ Code = $code; Calls = @(Get-HVChangeCalls); Stored = (Save-HVE2ERun -Name "$Name.txt") }
}

# The rows of the results tables of a run, in the order they were printed: "C.1 OK". Tasks of step 5 repeat in a run (every VM
# has its own I.1 to I.5), so the rows are compared as a list, not as a table by id.
function global:Test-HVE2EMoveRows {
    param([string[]]$Rows, [string[]]$Heads)
    @(Get-HVE2ETableRows) -join ',' | Should -Be ($Rows -join ',') -Because 'the rows of the results tables, in the order of the run'
    @(Get-HVE2EShownSteps) -join ',' | Should -Be ($Heads -join ',') -Because 'the tasks that were announced, asked and done'
}
