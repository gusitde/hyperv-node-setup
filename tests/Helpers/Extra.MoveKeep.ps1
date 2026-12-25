# Helpers of the tests of "keep the old disk files at the source" (Move.Keep.Tests.ps1, Move.KeepMore.Tests.ps1). The files of a test
# are real files in the temp folder of the test: every path of a side (this server, or a node through its administrative share) is
# one file there, so that the product's own file commands run against them. Names start with HVKeep. Fictional names only. ASCII only.

$global:HVKeepId = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
$global:HVKeepNode = 'azl-n1.corp.example'
$global:HVKeepDisks = @('C:\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx',
    'C:\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01-data.vhdx')

# The start of a test: the console of the stand-in world, no side down, the paths of a side mapped onto real files, the record not written.
function global:Initialize-HVKeep {
    Reset-HV
    Install-HVMocksConsole
    $global:HVKeepDown = @(); $global:HVKeepSaved = 0; $global:HVKeepSteps = @()
    Mock ConvertTo-MoveCopyPath { Get-HVKeepOpen -Path $Path -Fqdn $Fqdn }
    Mock Save-MoveRecord { $global:HVKeepSaved++; $true }
}

# The real file that stands for a path of a side ('' = this server). The drive of a side is its folder; a side that is down leads to a
# folder that is not there.
function global:Get-HVKeepOpen {
    param([string]$Path, [string]$Fqdn = '')
    $side = 'host'
    if ($Fqdn) { $side = $Fqdn }
    $base = [System.IO.Path]::Combine($global:HVTempFolder, "side-$side")
    if ($global:HVKeepDown -contains $side) { $base = [System.IO.Path]::Combine($global:HVTempFolder, "down-$side") }
    elseif (-not [System.IO.Directory]::Exists($base)) { $null = [System.IO.Directory]::CreateDirectory($base) }
    if ("$Path".Length -le 3) { return $base }
    return [System.IO.Path]::Combine($base, ("$Path" -replace '[:\\]', '_'))
}

# Makes a file of a side with $Bytes bytes. Returns the real path.
function global:Add-HVKeepFile {
    param([string]$Path, [string]$Fqdn = '', [int]$Bytes = 2048)
    $open = Get-HVKeepOpen -Path $Path -Fqdn $Fqdn
    [System.IO.File]::WriteAllBytes($open, [byte[]]@(1..$Bytes | ForEach-Object { $_ % 251 }))
    return $open
}

# The kept disks of APP-VM-01 on the node AZL-N1, made. Returns what they are now (Get-HVKeepState).
function global:Add-HVKeepDisks {
    foreach ($path in $global:HVKeepDisks) { $null = Add-HVKeepFile -Path $path -Fqdn $global:HVKeepNode }
    return (Get-HVKeepState)
}

# True when a file of a side is there.
function global:Test-HVKeepFile {
    param([string]$Path, [string]$Fqdn = '')
    return [System.IO.File]::Exists((Get-HVKeepOpen -Path $Path -Fqdn $Fqdn))
}

# The size and the SHA-256 of each kept disk of APP-VM-01 on the node, as one text each ('gone' for a file that is not there).
function global:Get-HVKeepState {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $out = @()
    foreach ($path in $global:HVKeepDisks) {
        $open = Get-HVKeepOpen -Path $path -Fqdn $global:HVKeepNode
        if (-not [System.IO.File]::Exists($open)) { $out += 'gone'; continue }
        $bytes = [System.IO.File]::ReadAllBytes($open)
        $out += "$($bytes.Length) $([System.BitConverter]::ToString($sha.ComputeHash($bytes)))"
    }
    return $out
}

# A copy plan of APP-VM-01 from the node AZL-N1 to this server, in a run of step 5 that uses both nodes of the cluster.
function global:New-HVKeepPlan {
    param([bool]$Keep = $true)
    $row = [pscustomobject]@{ name = 'APP-VM-01'; id = $global:HVKeepId; cards = @(); path = 'C:\ClusterStorage\Volume1\APP-VM-01'; state = 'Running'
        startAction = 'Start'; running = $true; usedGB = 1; files = @($global:HVKeepDisks | ForEach-Object { @{ Path = $_; Parents = @() } }) }
    $plan = New-MovePlan -Row $row -Vm $null -From $global:HVKeepNode -FromLabel 'AZL-N1' -To 'hv-node-01.corp.example' -ToLabel 'HV-NODE-01' `
        -Folder 'V:\Hyper-V\APP-VM-01'
    $plan.Method = 'copy'; $plan.Keep = $Keep
    $plan.Run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' }); Others = @()
        Cluster = 'AZL-OLD'; ClusterAddress = 'azl-old.corp.example'; Proving = $false }
    return $plan
}

# The copy list of a plan as the product builds it: each disk from its path on the node to the folder on this server. The files of
# the source are made.
function global:New-HVKeepList {
    param($Plan)
    $list = @()
    foreach ($disk in @($Plan.Row.files)) {
        $leaf = "$($disk.Path)".Split('\')[-1]
        $from = Add-HVKeepFile -Path "$($disk.Path)" -Fqdn "$($Plan.From)"
        $to = Get-HVKeepOpen -Path "$($Plan.Folder)\Virtual Hard Disks\$leaf"
        $list += @{ From = $from; To = $to; Kind = 'disk'; Leaf = $leaf; Source = "$($disk.Path)" }
    }
    return $list
}

# An entry of the record: APP-VM-01 came to this server on 9 Dec by copy, and its old disk files were kept on AZL-N1.
function global:New-HVKeepEntry {
    param([string[]]$Kept = $global:HVKeepDisks, [hashtable]$More = @{})
    $e = [ordered]@{ at = '2026-12-09 14:02'; vm = 'APP-VM-01'; id = $global:HVKeepId; way = 'to this server'; from = 'AZL-N1'; to = 'HV-NODE-01'
        folder = 'V:\Hyper-V\APP-VM-01'; fromFolder = 'C:\ClusterStorage\Volume1\APP-VM-01'; result = 'moved'; cards = @(); method = 'copy'
        kept = @($Kept); keptGone = '' }
    foreach ($k in $More.Keys) { $e[$k] = $More[$k] }
    return $e
}

# The run of step 5 for a test: the two nodes, the record with the entries given, where the VM is now (what Find-MoveVM answers), and
# the disks that the VMs of the source side use now.
function global:New-HVKeepRun {
    param([object[]]$Entries = @(), [hashtable]$Where = @{ Here = $true; Nodes = @(); Unread = @() }, [string[]]$Used = @())
    $global:HVKeepWhere = $Where
    $global:HVKeepUsed = @($Used)
    Mock Find-MoveVM { $global:HVKeepWhere }
    Mock Get-VM { @($global:HVKeepUsed | ForEach-Object { [pscustomobject]@{ Name = 'APP-OTHER'; Disk = $_ } }) }
    Mock Get-MoveDiskFiles { @{ Path = "$($Vm.Disk)"; Parents = @() } }
    $run = New-MoveRun -Cfg $null
    $run.Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' })
    $run.Record = @{ Proof = @{ method = 'copy' }; Moves = @($Entries); State = 'ok' }
    return $run
}
