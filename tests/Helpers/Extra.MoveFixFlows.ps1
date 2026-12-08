# Helpers of the tests of the fixes of the flows of phase 5 (tests/Fix.Move*.Tests.ps1, key 'flows'). They sit on top of the stand-in
# world of the moves (Extra.Move*.ps1) and add nothing to it. ASCII only.
#
#   Install-HVFixCompareSeen   a Compare-VM that notes, for every dry run towards a computer, whether Hyper-V still showed the VM as
#                              clustered and how many 5-second waits came before it; with $global:HVFixRefuseClustered it throws for a
#                              VM that Hyper-V shows as clustered while it has no role any more (what a real host may answer then)
#   New-HVFixRun               a run of phase 5 for a test of one function: the record in memory, one node AZL-N1, cluster AZL-OLD
#   New-HVFixRow               a row of a list for New-MoveCtx: id, name, node, clustered
#   New-HVFixEntry             an entry of the record as a flow writes it

$global:HVFixId = '11111111-2222-3333-4444-555555555555'
$global:HVFixN1 = @{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }
$global:HVFixN2 = @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' }

function global:Install-HVFixCompareSeen {
    $global:HVFixSeen = New-Object System.Collections.ArrayList
    $global:HVFixRefuseClustered = $false
    Mock Compare-VM {
        $p = @{ Vm = $VM; DestinationHost = $DestinationHost; Storage = [bool]$IncludeStorage; Folder = $DestinationStoragePath }
        Add-HVMoveCall 'Compare-VM' (Get-HVMoveArgs @p -Report $CompatibilityReport)
        if ($CompatibilityReport) { return (Update-HVMoveReport -Report $CompatibilityReport) }
        Test-HVFixSeen -Vm $VM -To $DestinationHost
        New-HVMoveReport @p
    }
}

# Notes one dry run of Compare-VM, and throws as a real host may for a VM it still shows as clustered without a role.
function global:Test-HVFixSeen {
    param($Vm, [string]$To)
    $role = $global:HVWorld.ClusterRoles.ContainsKey("$($Vm.VMId)".ToLower())
    $seen = [pscustomobject]@{ To = (Resolve-HVMoveWhere $To); Clustered = [bool]$Vm.IsClustered; Role = $role; Sleeps = (Get-HVCallCount 'Start-Sleep:5') }
    [void]$global:HVFixSeen.Add($seen)
    $refuse = ($global:HVFixRefuseClustered -and [bool]$Vm.IsClustered -and -not $role)
    if ($refuse) { throw 'The operation cannot be performed while the virtual machine is clustered.' }
}

function global:New-HVFixRun {
    param([object[]]$Nodes = @($global:HVFixN1))
    $run = New-MoveRun -Cfg @{ VMName = 'VM01' }
    $run.Record = @{ Proof = $null; Moves = @(); Repair = $null; State = 'ok'; Path = 'x'; Why = ''; Computer = '' }
    $run.Nodes = @($Nodes); $run.Cluster = 'AZL-OLD'; $run.ClusterAddress = 'AZL-OLD'
    return $run
}

function global:New-HVFixRow {
    param([string]$Name = 'vm1', [string]$Id = $global:HVFixId, [string]$On = 'AZL-N1', [bool]$Clustered = $true)
    return [pscustomobject]@{ id = $Id; name = $Name; clustered = $Clustered; computer = $On }
}

function global:New-HVFixEntry {
    param([string]$Way, [string]$Result, [string]$Name = 'vm1', [string]$Id = $global:HVFixId)
    return [ordered]@{ at = '2026-12-08 10:00'; vm = $Name; id = $Id; way = $Way; result = $Result; note = ''; net = ''; group = $null }
}
