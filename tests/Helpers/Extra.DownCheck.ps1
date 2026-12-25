# The stand-in world of task 17.1 (AzureLocalCluster/Down/Check*.ps1): the old cluster AZL-OLD with AZL-N1, AZL-N2 and AZL-N3, the new
# cluster AZL-NEW with the server AZN-01, which was AZL-N1 before (service tag ABC1231), and this server, HV-NODE-01. Every VM has left
# the old cluster: APP-VM-01, APP-VM-02 and PAYROLL-01 went to the new one with step 16, APP-VM-03 came to this server with step 5. The
# scripts of the task run here as they are: the commands of Windows that they call answer from this world, as the server on which a
# script runs now. No test reaches a real server. Fictional names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8 in Chapter2.DryRun.Tests.ps1): this task does its work for real.
$global:HVRealMore += @('17.1')

# One VM as the commands of Hyper-V give it. Its id is made of $Number, a digit. Disks, Dvds, Floppies and Shots are what Windows gives for the
# drives and the checkpoints of a VM; a checkpoint has drives of its own.
function global:New-HVDownCheckVm {
    param([string]$Name, [string]$Number, [string]$Folder = 'C:\ClusterStorage\UserStorage_1', [string]$State = 'Running')
    $d = "$Number"
    $at = "$Folder\$Name"
    $id = [guid]"$($d * 8)-$($d * 4)-4$($d * 3)-8$($d * 3)-$($d * 12)"
    return [pscustomobject]@{ Name = $Name; VMId = $id; State = $State; Generation = 2; Path = $at
        ConfigurationLocation = $at; SnapshotFileLocation = $at; CheckpointFileLocation = $at; SmartPagingFilePath = $at; SmartPagingFileInUse = $false
        Disks = @([pscustomobject]@{ Path = "$at\Virtual Hard Disks\$Name.vhdx"; DiskNumber = $null }); Dvds = @(); Floppies = @(); Shots = @() }
}

# One server. Fails: by the name of a command of Windows, the words with which it fails there. Drives: letter = how Windows reaches the disk.
function global:New-HVDownCheckServer {
    param([string]$Cluster, [string]$Tag, [int]$Number, [object[]]$Vms = @(), [string]$Version = '22H2', [string]$Build = '20349.2700')
    $windows = [pscustomobject]@{ ProductName = 'Azure Stack HCI'; DisplayVersion = $Version; CurrentBuild = ($Build -split '\.')[0]
        UBR = [int]($Build -split '\.')[1] }
    $made = [DateTime]::SpecifyKind([DateTime]'2026-12-17T12:00:00', [DateTimeKind]::Utc).ToLocalTime()
    return @{ Cluster = $Cluster; Tag = $Tag; On = $true; Windows = $windows; Sku = [uint32]406; Installed = $made; Vms = @($Vms); Fails = @{}
        NoHyperV = $false; Addresses = @("10.10.50.$Number", "fe80::${Number}%4", '127.0.0.1', '::1'); Sessions = @(); Files = @()
        Drives = [ordered]@{ C = 'SATA'; V = 'NVMe' } }
}

# One cluster: its nodes as it names them (name = state and service tag), its own roles (name, kind, server), roles that were stopped with their
# VMs, and its volumes.
function global:New-HVDownCheckCluster {
    param([System.Collections.IDictionary]$Tags, [string]$Volume, [hashtable]$System)
    $nodes = [ordered]@{}
    foreach ($name in $Tags.Keys) { $nodes[$name] = @{ State = 'Up'; Serial = $Tags[$name] } }
    $on = @($Tags.Keys)[-1]
    $roles = @(@('Cluster Group', 'Cluster', $on), @('Available Storage', 'AvailableStorage', $on), @('SDDC Group', 'CoreSddc', $on),
        @('Cloud Management', 'Unknown', $on))
    return @{ Nodes = $nodes; Roles = $roles; Stopped = @(); Volumes = @("C:\ClusterStorage\$Volume"); System = $System; Fails = @{} }
}

# The world afresh. Known and Near: what the directory says of the clusters and of the computers next to their names. Leads: a name that
# leads to another server. Parents, Bad and Links: of a path, the disk under it, why it cannot be read, and that it is a link. Calls: every
# script that ran on a server, by its name.
function global:Set-HVDownCheck {
    $old = 'OU=Old,DC=corp,DC=example'; $new = 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example'
    $formed = '12.2606.1003.205'
    $of = @{ Tags = [ordered]@{ 'AZL-N1' = 'ABC1231'; 'AZL-N2' = 'ABC1232'; 'AZL-N3' = 'ABC1233' }; Volume = 'OldVolume_1' }
    $of.System = @{ Version = ''; Initial = ''; Package = ''; Switchless = '' }
    $clusters = @{ 'AZL-OLD' = (New-HVDownCheckCluster @of) }
    $of = @{ Tags = [ordered]@{ 'AZN-01' = 'ABC1231' }; Volume = 'UserStorage_1' }
    $of.System = @{ Version = $formed; Initial = $formed; Package = '2.1.0.0'; Switchless = '' }
    $clusters['AZL-NEW'] = New-HVDownCheckCluster @of
    $clusters['AZL-OLD'].Nodes['AZL-N1'].State = 'Down'
    $moved = @((New-HVDownCheckVm 'APP-VM-01' 1), (New-HVDownCheckVm 'APP-VM-02' 2 -State 'Off'), (New-HVDownCheckVm 'PAYROLL-01' 4))
    $here = @((New-HVDownCheckVm 'APP-VM-03' 3 'V:\VMs'), (New-HVDownCheckVm 'VM01' 5 'V:\VMs' -State 'Off'))
    $servers = @{
        'AZL-N1' = (New-HVDownCheckServer -Cluster 'AZL-OLD' -Tag 'ABC1231' -Number 21)
        'AZL-N2' = (New-HVDownCheckServer -Cluster 'AZL-OLD' -Tag 'ABC1232' -Number 22)
        'AZL-N3' = (New-HVDownCheckServer -Cluster 'AZL-OLD' -Tag 'ABC1233' -Number 23)
        'AZN-01' = (New-HVDownCheckServer -Cluster 'AZL-NEW' -Tag 'ABC1231' -Number 11 -Vms $moved -Version '24H2' -Build '26100.32230')
        'HV-NODE-01' = (New-HVDownCheckServer -Tag 'ABC1239' -Number 20 -Vms $here) }
    $servers['AZL-N1'].On = $false
    $global:HVDownCheck = @{ Clusters = $clusters; Servers = $servers; Known = @(@{ Name = 'AZL-NEW'; Place = $new }, @{ Name = 'AZL-OLD'; Place = $old })
        KnownFails = ''; Near = @{ $old = @('AZL-N1', 'AZL-N2', 'AZL-N3'); $new = @('AZN-01') }; Leads = @{}; Parents = @{}; Bad = @{}; Links = @{}
        Calls = [System.Collections.Generic.List[string]]::new()
        Image = @{ Path = 'V:\ISO\azl-ab.iso'; Sha = 'AB' * 32; Bytes = [long]7516192768; Reads = 0 } }
    Set-HVDownCheckNew
    Set-HVDownCheckFiles
}

# What task 18.1 reads of the new cluster: one server, registered and connected, healthy, one network for management and the VMs, no storage
# network, and two free ports for one.
function global:Set-HVDownCheckNew {
    Set-HVJoin
    $new = $global:HVDownCheck.Clusters['AZL-NEW']
    $new.Azure = $global:HVJoin.Azure
    $new.Network = @{ Intents = @($global:HVJoin.Network.Intents[0]); Address = '10.10.50.11'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2') }
    $new.Storage = $global:HVJoin.Storage
    $made = @{ Health = 'Healthy'; Kind = 'Mirror'; Copies = 2; Loss = 1; Spread = 'StorageScaleUnit' }
    $volumes = @(($made + @{ Name = 'Infrastructure_1'; Path = 'C:\ClusterStorage\Infrastructure_1'; Used = [long]40GB }),
        ($made + @{ Name = 'UserStorage_1'; Path = 'C:\ClusterStorage\UserStorage_1'; Used = [long]900GB }))
    $new.Pool = @{ Nodes = @(@{ Name = 'AZN-01'; State = 'Up' }); Volumes = $volumes; Pool = 'SU1_Pool'; Free = [long]2000GB; Jobs = 0 }
    $new.Ports = @(@{ Name = 'Port1'; Up = $true; Use = @('the virtual switch VMs') }, @{ Name = 'Port3'; Up = $true; Use = @() },
        @{ Name = 'Port4'; Up = $true; Use = @() }, @{ Name = 'Port5'; Up = $false; Use = @() })
}

# The files next to the script as the steps leave them: the plan with the new cluster noted as formed and the image that step 14 installed
# AZN-01 from, the pause of AZL-N1, the scan, and the moves of the steps 5 and 16. The scan is older than the first move, by a day.
function global:Set-HVDownCheckFiles {
    Set-HVPlanFile -Servers 3
    $cluster = (Read-ChapterTwoParameters).cluster
    $cluster.installImage = $global:HVDownCheck.Image.Path
    $formed = [ordered]@{ cluster = 'AZL-NEW'; at = '2026-12-18T09:00:00Z'; by = 'CORP\admin' }
    Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster; formed = $formed })
    Set-HVFitNotes -Images @{ '1' = 'AB' }
    Set-HVNewPaused -Node 'AZL-N1' -Cluster 'AZL-OLD'
    Set-HVDownCheckScan
    $null = Set-HVMoveProof -NoProof -Moves @(New-HVCatchUpMove -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333')
    Set-HVDownCheckMoves -Moves (New-HVDownCheckMove 'APP-VM-01' 1), (New-HVDownCheckMove 'APP-VM-02' 2 -From 'AZL-N3'), (New-HVDownCheckMove 'PAYROLL-01' 4)
}

# One entry of the record of step 16, and the record with such entries, written by the wizard's own function.
function global:New-HVDownCheckMove {
    param([string]$Name, [string]$Number, [string]$From = 'AZL-N2', [string]$At = '2026-12-21T09:00:00Z', [string]$Result = 'moved',
        [string]$Cluster = 'AZL-OLD')
    $id = "$((New-HVDownCheckVm $Name $Number).VMId)"
    return [ordered]@{ id = $id; name = $Name; fromCluster = $Cluster; fromNode = $From; fromFolder = "C:\ClusterStorage\OldVolume_1\$Name"
        toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = "C:\ClusterStorage\UserStorage_1\$Name"; startedAt = $At; endedAt = $At; result = $Result
        state = 'Running'; role = $Name; seconds = 95; disks = @(); kept = @(); group = $null }
}
function global:Set-HVDownCheckMoves {
    param([object[]]$Moves = @())
    Save-AcrossRecord -Record @{ Path = (Get-AcrossRecordPath); Moves = @($Moves); Doubt = '' }
}

# The scan of step 3, as step 3 writes it: when it was made, of which servers, and the VMs (name = number of the VM).
function global:Set-HVDownCheckScan {
    param([string]$At = '2026-12-19 18:00 UTC+01:00', [string]$Cluster = 'AZL-OLD', [string[]]$Nodes = @('AZL-N1', 'AZL-N2', 'AZL-N3'),
        [System.Collections.IDictionary]$Vms = [ordered]@{ 'APP-VM-01' = 1; 'APP-VM-02' = 2; 'APP-VM-03' = 3; 'PAYROLL-01' = 4 })
    $rows = @($Vms.Keys | ForEach-Object { [ordered]@{ side = 'cluster'; computer = $Nodes[0]; name = $_; id = "$((New-HVDownCheckVm $_ $Vms[$_]).VMId)" } })
    $seen = @($Nodes | ForEach-Object { [ordered]@{ name = $_; fqdn = "$_.corp.example"; state = 'Up'; scanned = $true; error = '' } })
    $scan = [ordered]@{ meta = [ordered]@{ script = '1.0'; scannedAt = $At; account = 'CORP\admin'; accountBlock = '' }
        host = [ordered]@{ name = 'HV-NODE-01'; versions = @('12.0'); switches = @(); volume = $null; cap = $null; inbound = $null; vms = @() }
        cluster = [ordered]@{ name = $Cluster; error = '' }; nodes = $seen; volumes = @(); vms = $rows
        path = [ordered]@{ measured = $false; error = '' } }
    ConvertTo-Json -InputObject $scan -Depth 8 | Set-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') -Encoding UTF8
}

# Another Windows on servers of the world, and the file with the names of the VMs from before the first move.
function global:Set-HVDownCheckWindows {
    param([string]$Version, [string]$Build, [string[]]$On = @('AZL-N2', 'AZL-N3'))
    foreach ($name in $On) { $global:HVDownCheck.Servers[$name].Windows = (New-HVDownCheckServer -Version $Version -Build $Build).Windows }
}
function global:Set-HVDownCheckNames {
    param([string[]]$Names)
    Set-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.vms-before.txt') -Value $Names
}

# The names of the kinds of a role, as Windows has them: a word with a number behind it.
if (-not ('HVDownCheckKind' -as [type])) {
    Add-Type -TypeDefinition ('public enum HVDownCheckKind { Cluster = 1, AvailableStorage = 2, FileServer = 100, GenericService = 108, ' +
        'VirtualMachine = 111, ScaleoutFileServer = 114, ClusterUpdateAgent = 117, InfrastructureFileServer = 122, CoreSddc = 123, Unknown = 9999 }')
}

# One run of task 17.1 as step 17 runs it, with the answers of the person: Enter takes the old cluster that is proposed. Returns its exit code,
# its row and what it left in the run for the tasks after it.
function global:Invoke-HVDownCheckRun {
    param([string[]]$Answers = @(''))
    foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVDownCheck.Calls) { $list.Clear() }
    Set-HVAnswers $Answers
    $ctx = @{ Exit = $null; Restart = $false }
    $data = @((Get-ChapterTwoEntry -Key 17).Tasks | Where-Object { "$($_.Id)" -eq '17.1' })[0]
    $run = Invoke-ChapterTwoSteps -Steps @(New-ChapterTwoFlowStep -Data $data) -Ctx $ctx
    return @{ Exit = $run.Exit; Row = @($run.Rows)[0]; Down = $ctx.Down; Ctx = $ctx }
}

# One line of a run by its id, and everything that the person saw of the run as one text.
function global:Get-HVDownCheckLine { param($Run, [string]$Id) return @($Run.Down.Lines | Where-Object { $_.Id -eq $Id })[0] }
function global:Get-HVDownCheckSaid { return (($global:HVLines -join ' ') -replace '\s+', ' ') }

# What must be true when a line ends the step: exit code 1, the row STOP with the name of the cluster and the id of the line, the line with what
# was read, the same on the console, and no call that changes anything.
function global:Assert-HVDownCheckStop {
    param($Run, [string]$Id, [string]$Result, [string]$Want)
    $Run.Exit | Should -Be 1
    $Run.Row.Result | Should -Be 'STOP'
    $Run.Row.Detail | Should -Match "\AAZL-OLD is not given up yet: \d+ of 12 lines are OK; .*$($Result): ([T0-9, -]+, )?$Id\b"
    $line = Get-HVDownCheckLine $Run $Id
    $line.Result | Should -Be $Result
    $line.Found | Should -Match $Want
    Get-HVDownCheckSaid | Should -Match "$Id $($Result): "
    @(Get-HVChangeCalls) | Should -BeNullOrEmpty
}
