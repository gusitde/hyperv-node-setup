# Helpers of the unit tests of the move engine (tests/Move.<Part>.Tests.ps1 of the engine key). They sit on top of the stand-in
# world of phase 5 (Extra.Move*.ps1) and add nothing to it but small builders and readers. ASCII only.

# The full name of a node from its short name (azl-n1 gives azl-n1.corp.example).
function global:Get-HVEngNode {
    param([string]$Short)
    return "$($Short.ToLower()).corp.example"
}

# A VM is put on a node (default AZL-N1) or on this server ('host'): -Cards is a list of New-HVMoveCard results, -Extra more
# parameters of New-HVClusterVm. Without -NoRole a VM on a node gets a cluster role. Returns the VM.
function global:Add-HVEngVm {
    param([string]$Name, [string]$Where = 'azl-n1', $Cards = $null, [string]$State = 'Running', [string]$Dir = '', [hashtable]$Extra = @{},
        [object[]]$Disks = @(), [switch]$NoRole, [string]$StartAction = 'StartIfRunning')
    if (-not $Dir) { $Dir = $(if ($Where -eq 'host') { 'V:\Hyper-V' } else { 'C:\ClusterStorage\Volume1' }) }
    $vm = New-HVMoveVm -Name $Name -Dir $Dir -State $State -Cards $Cards -Extra $Extra -Disks $Disks -StartAction $StartAction
    if ($NoRole) { return (Add-HVMoveVm -W $global:HVWorld -Where $Where -Vm $vm -NoRole) }
    return (Add-HVMoveVm -W $global:HVWorld -Where $Where -Vm $vm)
}

# The row of a VM as the product reads it now (Get-MoveRows): on a node (short name) or on this server ('host').
function global:Get-HVEngRow {
    param([string]$Name, [string]$Where = 'azl-n1')
    $fqdn = ''; $label = 'HV-NODE-01'; $side = 'host'
    if ($Where -ne 'host') { $fqdn = Get-HVEngNode $Where; $label = $Where.ToUpper(); $side = 'cluster' }
    return (@(Get-MoveRows -Fqdn $fqdn -Side $side -Label $label) | Where-Object { $_.name -eq $Name } | Select-Object -First 1)
}

# A plan for a VM of the world, as the flows make it: from a node (short name) or 'host', to 'host' or a node. The folder, the
# switches of the destination (Have) and the switches chosen for the cards are the world's unless given.
function global:New-HVEngPlan {
    param([string]$Name, [string]$From = 'azl-n1', [string]$To = 'host', [string]$Folder = '', [string[]]$Have = $null, $Switches = @{},
        $Wishes = @{})
    $row = Get-HVEngRow -Name $Name -Where $From
    $fromFqdn = ''; $fromLabel = 'HV-NODE-01'; $toFqdn = 'hv-node-01.corp.example'; $toLabel = 'HV-NODE-01'
    if ($From -ne 'host') { $fromFqdn = Get-HVEngNode $From; $fromLabel = $From.ToUpper() }
    if ($To -ne 'host') { $toFqdn = Get-HVEngNode $To; $toLabel = $To.ToUpper() }
    if (-not $Folder) { $Folder = $(if ($To -eq 'host') { "V:\Hyper-V\$Name" } else { "C:\ClusterStorage\Volume1\$Name" }) }
    $vm = Get-MoveVM -Id "$($row.id)" -Fqdn $fromFqdn
    $plan = New-MovePlan -Row $row -Vm $vm -From $fromFqdn -FromLabel $fromLabel -To $toFqdn -ToLabel $toLabel -Folder $Folder -Switches $Switches
    if ($null -eq $Have) { $Have = Get-HVMoveSwitches -Where (Resolve-HVMoveWhere $To) }
    $plan.Have = @($Have)
    $plan.Wishes = $Wishes
    return $plan
}

# The usable nodes of the link as phase 5 reads them now (Get-UsableNodes over Get-ClusterLink).
function global:Get-HVEngNodes {
    $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    $link = Get-ClusterLink -Cfg $cfg -Running $true
    return (Get-UsableNodes -Cfg $cfg -Link $link)
}

# The usable node rows of the link (a table with Usable and Others, see Get-UsableNodes), one row by short name.
function global:Get-HVEngNodeRow {
    param([string]$Short)
    return (@((Get-HVEngNodes).Usable) | Where-Object { $_.Name -eq $Short.ToUpper() } | Select-Object -First 1)
}

# An error record of a command, as a catch block gets it: category and the text of the error.
function global:New-HVEngError {
    param([string]$Text, [string]$Category = 'NotSpecified')
    $cat = [System.Management.Automation.ErrorCategory]$Category
    return (New-Object System.Management.Automation.ErrorRecord ((New-Object System.Exception $Text), 'Test.Error', $cat, $null))
}

# A bad entry of Hyper-V's report: its message, its id and the card it names (Source).
function global:New-HVEngEntry {
    param([int]$Id = 33012, [string]$Message = '', $Source = $null)
    if (-not $Message) { $Message = "Could not find Ethernet switch 'Lost'." }
    return [pscustomobject]@{ Message = $Message; MessageId = $Id; Source = $Source }
}

# A card as Hyper-V's report holds it (the Source of an entry): name, switch and MAC address.
function global:New-HVEngSource {
    param([string]$Name = 'Network Adapter', [string]$Switch = 'Lost', [string]$Mac = '00155D0A0B0C')
    return [pscustomobject]@{ Name = $Name; SwitchName = $Switch; MacAddress = $Mac }
}

# A record (the table Read-MoveRecord gives) in a state that the engine functions need: no proof, no moves.
function global:New-HVEngRecord { return @{ Proof = $null; Moves = @(); Repair = $null; State = 'none'; Path = ''; Why = '' } }

# Empties the call log and the list of recorded arguments of the world (Clear-HVRun alone keeps the latter), so that a test counts
# only what the product did after this line.
function global:Clear-HVEngCalls {
    Clear-HVRun
    if ($null -ne $global:HVWorld.MoveCalls) { $global:HVWorld.MoveCalls.Clear() }
}
