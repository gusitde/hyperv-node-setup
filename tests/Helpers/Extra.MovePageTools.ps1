# Helpers of the tests of phase 5 that are about the page, the gates, the cluster commands (C.1), flow F and the order of the
# questions (Phase5.Page, Phase5.Gates, Phase5.Tools, Phase5.Finish, Phase5.Questions). Built on the stand-in world Extra.Move*.ps1.
# Names start with HVP5 so that they do not meet the helpers of other test files. ASCII only.

$global:HVP5Changing = @('Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter', 'Remove-ClusterGroup',
    'Add-ClusterVirtualMachineRole', 'Install-WindowsFeature')

# The start of a test: the move world (a finished host, the cluster with its link, the VMs). -Proof writes a record with the proof
# for AZL-OLD (the care as given); -NoRole takes the world's usual roles as they are.
function global:Initialize-HVP5 {
    param([string]$Proof = '')
    Initialize-HVMoveTest
    if ($Proof) { $null = Set-HVMoveProof -Care $Proof }
}

# The settings of phase 5: the cluster is named (a setting of phase 2).
function global:New-HVP5Cfg {
    param([hashtable]$Extra = @{})
    $all = @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
    foreach ($k in $Extra.Keys) { $all[$k] = $Extra[$k] }
    return (New-HVCfg -Extra $all)
}

# One run of phase 5: the typed answers, the keys of the marking list, an answer for every question that is left. Returns the exit code.
function global:Invoke-HVP5 {
    param([string[]]$Answers = @(), [string[]]$Keys = @(), [string]$Default = '', [hashtable]$Extra = @{})
    if ($Keys.Count -gt 0) { $global:HVCanReadKey = $true; Set-HVKeys $Keys }
    Set-HVAnswers $Answers
    if ($Default) { Set-HVDefaultAnswer $Default }
    return (Get-HVExit (Invoke-PhaseMove -Cfg (New-HVP5Cfg -Extra $Extra)))
}

# The changing commands of phase 5 that ran, as one text ('' when none ran): "Move-VM=1 Remove-ClusterGroup=1".
function global:Get-HVP5Changes {
    $parts = @()
    foreach ($n in $global:HVP5Changing) {
        $c = @(Get-HVMoveCalls -Name $n).Count
        if ($c -gt 0) { $parts += "$n=$c" }
    }
    return ($parts -join ' ')
}

# The record file as the product wrote it (parsed), or $null when there is none.
function global:Read-HVP5Record {
    $path = Get-HVMoveRecordPath
    if (-not [System.IO.File]::Exists($path)) { return $null }
    return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}

# Where every VM of the world is, with its state and its cluster role, and the record file as text: one line each. Two snapshots that
# are equal prove that nothing moved, nothing was removed from or put under the cluster's care, and the record is unchanged.
function global:Get-HVP5Snapshot {
    $lines = @()
    foreach ($where in @('host') + @($global:HVWorld.Nodes.Keys | Sort-Object)) {
        foreach ($vm in @(Get-HVMoveList -Where $where)) { $lines += "vm|$where|$($vm.Name)|$($vm.VMId)|$($vm.State)|$($vm.Path)|$($vm.IsClustered)" }
    }
    foreach ($k in @($global:HVWorld.ClusterRoles.Keys | Sort-Object)) {
        $r = $global:HVWorld.ClusterRoles[$k]
        $lines += "role|$k|$($r.Name)|$($r.State)|$($r.Owner)"
    }
    $path = Get-HVMoveRecordPath
    if ([System.IO.File]::Exists($path)) { $lines += 'record|' + [System.IO.File]::ReadAllText($path) } else { $lines += 'record|none' }
    return ($lines -join "`n")
}

# Where a VM is: 'host', the short name of a node ('AZL-N1'), 'nowhere', or two places joined by '+' (a twin).
function global:Get-HVP5Where {
    param([string]$Name)
    $found = @()
    foreach ($vm in @(Get-HVMoveList -Where 'host')) { if ($vm.Name -eq $Name) { $found += 'host' } }
    foreach ($fqdn in @($global:HVWorld.Nodes.Keys | Sort-Object)) {
        foreach ($vm in @(Get-HVMoveList -Where $fqdn)) { if ($vm.Name -eq $Name) { $found += (($fqdn -split '\.')[0]).ToUpper() } }
    }
    if ($found.Count -eq 0) { return 'nowhere' }
    return ($found -join '+')
}

# The cluster role of a VM of the world by its name, or $null.
function global:Get-HVP5Role {
    param([string]$Name)
    foreach ($k in @($global:HVWorld.ClusterRoles.Keys)) {
        $r = $global:HVWorld.ClusterRoles[$k]
        if ("$($r.Name)" -eq $Name) { return $r }
    }
    return $null
}

# The questions of a run in the order they were asked: for each ASK line the last console line before it that ends with a question
# mark; the marking list (it asks with keys, not with a line) shows as 'MARK'. Repeats of one question (an answer that was refused)
# count once.
function global:Get-HVP5Questions {
    $out = @()
    $last = ''
    foreach ($line in @($global:HVConsole)) {
        $t = "$line".Trim()
        if ($t -match '\?$') { $last = $t }
        if ($t -match '^Move VMs from .+\. Mark the VMs to move') { $out += 'MARK'; continue }
        if ($t -notmatch '^ASK\s') { continue }
        if ($last -and ($out.Count -eq 0 -or $out[-1] -ne $last)) { $out += $last }
        $last = ''
    }
    return @($out)
}

# The FAIL line of gate N of phase 5 (1 cluster node, 2 open folder, 3 Hyper-V, 4 no cluster named, 5 link error, 6 no usable node), as a pattern.
function global:Get-HVP5GatePattern {
    param([int]$N)
    $p = @{}
    $p[1] = '^FAIL This server is a node of the failover cluster AZL-OLD\. The wizard never changes a cluster node: start it on the server ' +
        'that becomes the Hyper-V node\.$'
    $p[2] = '^FAIL Phase 5 is not started: accounts other than the administrators group, the system and the account that runs the wizard ' +
        'can change the folder of the wizard \(.+\), and what is saved there steers the next run\.'
    $p[3] = '^FAIL Hyper-V is not running on this host: phase 1 first\.$'
    $p[4] = '^FAIL No cluster is named: phase 5 needs the cluster that the VMs move to and from\. Give ClusterName in the settings file or ' +
        'on the command line, or answer the question at the console\.$'
    $p[5] = "^FAIL The link with AZL-OLD: 'AZL-OLD' was not found in DNS\.$"
    $p[6] = '^FAIL No node of AZL-OLD can be used by phase 5 \(the INFO lines above say why\)\. Nothing was moved\.$'
    return $p[$N]
}

# Puts a VM of the world on another computer ('host' or a node), as it would be after a run that ended: its cards follow, a VM that goes
# to this server loses its cluster role (as Remove-ClusterGroup does), a VM that goes to a node keeps the role it has. Nothing is counted.
function global:Move-HVP5Vm {
    param([string]$Name, [string]$To)
    $W = $global:HVWorld
    $found = $null
    foreach ($where in @('host') + @($W.Nodes.Keys)) {
        foreach ($vm in @(Get-HVMoveList -Where $where)) { if ($vm.Name -eq $Name) { $found = @{ Where = $where; Vm = $vm } } }
    }
    if (-not $found) { throw "The world has no VM named $Name." }
    $key = Resolve-HVMoveWhere $To
    $rest = @(Get-HVMoveList -Where $found.Where | Where-Object { -not [object]::ReferenceEquals($_, $found.Vm) })
    Set-HVMoveList -Where $found.Where -List $rest
    Set-HVMoveList -Where $key -List (@(Get-HVMoveList -Where $key) + $found.Vm)
    $computer = $(if ($key -eq 'host') { "$env:COMPUTERNAME" } else { $key })
    foreach ($card in @($found.Vm.TestNics)) { $card | Add-Member -NotePropertyName ComputerName -NotePropertyValue $computer -Force }
    if ($key -eq 'host') { $W.ClusterRoles.Remove("$($found.Vm.VMId)".ToLower()); $found.Vm.IsClustered = $false }
}

# A VM of the world by name, wherever it is ('host' or any node), or $null.
function global:Get-HVP5Vm {
    param([string]$Name)
    foreach ($where in @('host') + @($global:HVWorld.Nodes.Keys | Sort-Object)) {
        $vm = @(Get-HVMoveList -Where $where | Where-Object { $_.Name -eq $Name }) | Select-Object -First 1
        if ($vm) { return $vm }
    }
    return $null
}

# A record with one open entry for a VM of the world (a move that was left half done) and the world as such a run leaves it: for the
# way 'to this server' the role is taken from the VM (unless -KeepRole), the entry holds the role's facts. Returns the VM.
function global:Open-HVP5Left {
    param([string]$Name = 'APP-WEB01', [string]$Way = 'to this server', [string]$Result = 'role removed', [switch]$KeepRole, $Group = $null,
        [string]$Care = 'proven')
    $vm = Get-HVP5Vm -Name $Name
    if (-not $KeepRole -and $Way -eq 'to this server') { $null = Remove-HVMoveRole -VMId $vm.VMId -Resources $true -Force $true }
    $null = Set-HVMoveLeft -Vm $vm -Way $Way -Result $Result -Group $Group -Care $Care
    return $vm
}

# The lines of the snapshot that are VMs (where each is, its state and path, not whether it is clustered): a role that was made or taken
# does not change them.
function global:Get-HVP5Places {
    $lines = @((Get-HVP5Snapshot) -split "`n" | Where-Object { $_ -like 'vm|*' } | ForEach-Object { $_ -replace '\|(True|False)$', '' })
    return ($lines -join "`n")
}

# The last entry of the record for a VM name, or $null.
function global:Get-HVP5Entry {
    param([string]$Name)
    $record = Read-HVP5Record
    if (-not $record) { return $null }
    return (@($record.moves | Where-Object { $_.vm -eq $Name }) | Select-Object -Last 1)
}

# Two VMs on this server under Hyper-V's folder (as the test VM is): APP-NEW01 runs, APP-OFF01 is off. Returns nothing.
function global:Add-HVP5HostVms {
    foreach ($spec in @(@('APP-NEW01', 'Running', 20), @('APP-OFF01', 'Off', 10))) {
        $extra = @{ MemGB = 8; DiskGB = 100; UsedGB = $spec[2]; Clustered = $false }
        $vm = New-HVMoveVm -Name $spec[0] -Dir 'V:\Hyper-V' -State $spec[1] -Extra $extra
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $vm
    }
}

# Only the node AZL-N1 can be used and only the volume Volume1 is there: the place is then taken without a question.
function global:Set-HVP5OnePlace {
    foreach ($n in 'azl-n2', 'azl-n3') { $global:HVWorld.Nodes["$n.corp.example"].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP' }
    Clear-HVMoveVolumes -W $global:HVWorld
    Add-HVMoveVolume -W $global:HVWorld -Name 'Cluster Virtual Disk (Vol1)' -Path 'C:\ClusterStorage\Volume1' -FreeGB 2600 -SizeGB 9000
}
