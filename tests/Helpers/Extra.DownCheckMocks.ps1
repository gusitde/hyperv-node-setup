# The commands of Windows and the wizard's own reads as the world of task 17.1 answers them (Extra.DownCheck.ps1). A script of the task runs here
# as on one of the servers: $env:COMPUTERNAME says on which one, and each stand-in answers for that server. No test reaches a real server.
# Fictional names only. ASCII only.

# Commands of Windows that the other helpers do not have, or have with fewer parameters. A test file asks for them in BeforeAll, after Load.ps1. The
# module of the shares is loaded first: its own commands would take the place of these when Windows loads it later.
function global:Install-HVDownCheckStubs {
    Import-Module -Name SmbShare -ErrorAction SilentlyContinue
    function global:Get-SmbSession { [CmdletBinding()] param() }
    function global:Get-SmbOpenFile { [CmdletBinding()] param() }
    function global:Get-VMFloppyDiskDrive { [CmdletBinding()] param($VM, $VMSnapshot) }
    function global:Get-VMHardDiskDrive { [CmdletBinding()] param([string]$VMName, $VM, $VMSnapshot) }
    function global:Get-VMDvdDrive { [CmdletBinding()] param([string]$VMName, $VM, $VMSnapshot) }
    function global:Get-Cluster { [CmdletBinding()] param([string]$Name) }
    function global:Get-ClusterQuorum { [CmdletBinding()] param() }
}

# The server on which a script runs now. $Command: the command of Windows that was called; it throws when the world says that it fails there.
function global:Get-HVDownCheckHere {
    param([string]$Command = '')
    $one = $global:HVDownCheck.Servers["$env:COMPUTERNAME"]
    if (-not $one) { throw "test guard: $env:COMPUTERNAME is no server of the world" }
    if ($Command -and $one.Fails[$Command]) { throw "$($one.Fails[$Command])" }
    return $one
}

# Runs a script as on a server of the world, by the name that was asked for, and hands its answer on as a remote session does: as the text that
# travels between two computers, and back. Calls says which script of the task it was: cluster, server, vms, or other.
function global:Invoke-HVDownCheckOn {
    param([string]$Server, [scriptblock]$Script, [object[]]$Arguments = @())
    $w = $global:HVDownCheck
    $name = ("$Server" -split '\.')[0].ToUpperInvariant()
    if ($w.Leads[$name]) { $name = $w.Leads[$name] }
    $kinds = @{ "$script:DownCheckClusterRead" = 'cluster'; "$script:DownCheckServerRead" = 'server'; "$script:DownCheckVmRead" = 'vms' }
    $kind = $kinds["$Script"]
    if (-not $kind) { $kind = 'other' }
    $w.Calls.Add("$name $kind")
    $one = $w.Servers[$name]
    if (-not $one -or -not $one.On) { throw "Connecting to remote server $Server failed: WinRM cannot complete the operation." }
    if ($one.Fails[$kind]) { throw "$($one.Fails[$kind])" }
    $before = $env:COMPUTERNAME
    $env:COMPUTERNAME = $name
    try { $answers = @(& $Script @Arguments) } finally { $env:COMPUTERNAME = $before }
    $text = [System.Management.Automation.PSSerializer]
    foreach ($answer in $answers) { $text::Deserialize($text::Serialize($answer, 1)) }
}

# One part of a cluster as task 18.1 or a task of step 18 reads it through one of its servers.
function global:Get-HVDownCheckPart {
    param([string]$Part, [string]$Node)
    $w = $global:HVDownCheck
    $name = ("$Node" -split '\.')[0].ToUpperInvariant()
    if ($w.Leads[$name]) { $name = $w.Leads[$name] }
    $one = $w.Servers[$name]
    if (-not $one -or -not $one.On -or -not $one.Cluster) { throw "Connecting to remote server $Node failed: WinRM cannot complete the operation." }
    $cluster = $w.Clusters[$one.Cluster]
    if ($cluster.Fails[$Part]) { throw "$($cluster.Fails[$Part])" }
    return $cluster[$Part]
}

# The VMs of the cluster of the server on which a script runs, as the cluster names them: those that its servers have, and those whose role is
# stopped (Stopped: @{ Name; Number; On; State }).
function global:Get-HVDownCheckClusterVms {
    $w = $global:HVDownCheck
    $cluster = (Get-HVDownCheckHere).Cluster
    foreach ($name in @($w.Servers.Keys | Where-Object { $w.Servers[$_].Cluster -eq $cluster -and $w.Servers[$_].On } | Sort-Object)) {
        foreach ($vm in $w.Servers[$name].Vms) { @{ Name = $vm.Name; Id = "$($vm.VMId)"; On = $name; State = 'Online' } }
    }
    foreach ($vm in $w.Clusters[$cluster].Stopped) {
        @{ Name = $vm.Name; Id = "$((New-HVDownCheckVm $vm.Name $vm.Number).VMId)"; On = $vm.On; State = $vm.State }
    }
}

# The mocks of the world, after Install-HVMocks and Install-HVWhoMocks.
function global:Install-HVDownCheckMocks {
    Mock Invoke-ChapterTwoOnServer { Invoke-HVDownCheckOn -Server $Server -Script $Script -Arguments $Arguments }
    Mock Test-ChapterTwoRemotePort {
        $name = ("$Server" -split '\.')[0]
        if ($global:HVDownCheck.Leads[$name]) { $name = $global:HVDownCheck.Leads[$name] }
        [bool]$global:HVDownCheck.Servers[$name].On
    }
    Mock Get-ChapterTwoClusterNames { if ($global:HVDownCheck.KnownFails) { throw "$($global:HVDownCheck.KnownFails)" }; $global:HVDownCheck.Known }
    Mock Get-ChapterTwoClusterNodeGuesses { $global:HVDownCheck.Near["$Place"] }
    Mock Get-ChapterTwoClusterSystem { Get-HVDownCheckPart -Part 'System' -Node $Node }
    Mock Get-ChapterTwoClusterAzure { Get-HVDownCheckPart -Part 'Azure' -Node $Node }
    Mock Get-ChapterTwoClusterNetwork { Get-HVDownCheckPart -Part 'Network' -Node $Node }
    Mock Get-ChapterTwoClusterStorage { Get-HVDownCheckPart -Part 'Storage' -Node $Node }
    Mock Get-JoinStorage { Get-HVDownCheckPart -Part 'Pool' -Node $Node }
    Mock Get-JoinNetPorts { Get-HVDownCheckPart -Part 'Ports' -Node $Node }
    Mock Get-InstallImageFacts { $global:HVDownCheck.Image.Reads++; [ordered]@{ file = 'azl-ab.iso'; bytes = [long]1; sha256 = $global:HVDownCheck.Image.Sha } }
    Install-HVDownCheckSystemMocks
    Install-HVDownCheckHyperVMocks
    Install-HVDownCheckClusterMocks
}

# What Windows says of the server on which a script runs: who it is, its system, its addresses, its shares, its files and its drives.
function global:Install-HVDownCheckSystemMocks {
    Mock Get-CimInstance {
        $one = Get-HVDownCheckHere -Command 'Get-CimInstance'
        [pscustomobject]@{ SerialNumber = "$($one.Tag) "; OperatingSystemSKU = $one.Sku; InstallDate = $one.Installed }
    } -ParameterFilter { "$ClassName" -in 'Win32_BIOS', 'Win32_OperatingSystem' }
    Mock Get-ItemProperty { (Get-HVDownCheckHere -Command 'Get-ItemProperty').Windows } -ParameterFilter {
        "$LiteralPath" -like '*\Windows NT\CurrentVersion' }
    Mock Get-NetIPAddress { (Get-HVDownCheckHere -Command 'Get-NetIPAddress').Addresses | ForEach-Object { [pscustomobject]@{ IPAddress = $_ } } }
    Mock Get-SmbSession { (Get-HVDownCheckHere -Command 'Get-SmbSession').Sessions | ForEach-Object { [pscustomobject]$_ } }
    Mock Get-SmbOpenFile { (Get-HVDownCheckHere -Command 'Get-SmbOpenFile').Files | ForEach-Object { [pscustomobject]$_ } }
    Mock Get-Partition {
        $drives = (Get-HVDownCheckHere -Command 'Get-Partition').Drives
        [pscustomobject]@{ DriveLetter = [char]0; DiskNumber = 0 }
        foreach ($letter in $drives.Keys) { [pscustomobject]@{ DriveLetter = [char]$letter; DiskNumber = [array]::IndexOf(@($drives.Keys), $letter) } }
    }
    Mock Get-Disk { [pscustomobject]@{ BusType = @((Get-HVDownCheckHere).Drives.Values)[[int]$Number] } }
    Mock Get-Item {
        $w = $global:HVDownCheck
        $image = [pscustomobject]@{ Length = $w.Image.Bytes; LastWriteTimeUtc = [DateTime]'2026-12-17' }
        if ("$LiteralPath" -eq $w.Image.Path -and $w.Image.Bytes) { return $image }
        if ("$LiteralPath" -like 'V:\ISO\*') { throw (New-Object System.Management.Automation.ItemNotFoundException "Cannot find path '$LiteralPath'.") }
        if ($w.Bad["link $LiteralPath"]) { throw "$($w.Bad["link $LiteralPath"])" }
        [pscustomobject]@{ LinkType = $w.Links["$LiteralPath"] }
    } -ParameterFilter { "$LiteralPath" -match '\A[A-Za-z]:\\' -and "$LiteralPath" -notlike "$(Get-HVFolder)*" }
}

function global:Install-HVDownCheckHyperVMocks {
    Mock Get-Command { } -ParameterFilter { "$Name" -eq 'Get-VM' -and (Get-HVDownCheckHere).NoHyperV }
    Mock Get-Service { if ("$((Get-HVDownCheckHere).NoHyperV)" -eq 'role') { [pscustomobject]@{ Name = 'vmms' } } } -ParameterFilter { "$Name" -eq 'vmms' }
    Mock Get-VM { (Get-HVDownCheckHere -Command 'Get-VM').Vms | ForEach-Object { $_ } }
    Mock Get-VMSnapshot { if ($VM.Shots -is [string]) { throw "$($VM.Shots)" }; $VM.Shots }
    Mock Get-VMHardDiskDrive { @($VM, $VMSnapshot | Where-Object { $_ })[0].Disks }
    Mock Get-VMDvdDrive { @($VM, $VMSnapshot | Where-Object { $_ })[0].Dvds }
    Mock Get-VMFloppyDiskDrive { @($VM, $VMSnapshot | Where-Object { $_ })[0].Floppies }
    Mock Get-VHD {
        if ($global:HVDownCheck.Bad["$Path"]) { throw "$($global:HVDownCheck.Bad["$Path"])" }
        [pscustomobject]@{ Path = $Path; ParentPath = $global:HVDownCheck.Parents["$Path"] }
    }
}

function global:Install-HVDownCheckClusterMocks {
    Mock Get-Cluster {
        $one = Get-HVDownCheckHere -Command 'Get-Cluster'
        if (-not $one.Cluster) { throw 'The cluster service is not running. Make sure that it runs on all nodes in the cluster.' }
        [pscustomobject]@{ Name = $one.Cluster; Domain = 'corp.example' }
    }
    Mock Get-ClusterNode {
        $nodes = $global:HVDownCheck.Clusters[(Get-HVDownCheckHere -Command 'Get-ClusterNode').Cluster].Nodes
        foreach ($name in $nodes.Keys) {
            [pscustomobject]@{ Name = $name; State = $nodes[$name].State; Model = 'Server R1'; SerialNumber = $nodes[$name].Serial }
        }
    }
    Mock Get-ClusterQuorum { [pscustomobject]@{ QuorumResource = $null } }
    Mock Get-ClusterSharedVolume {
        foreach ($folder in $global:HVDownCheck.Clusters[(Get-HVDownCheckHere).Cluster].Volumes) {
            [pscustomobject]@{ Name = 'Cluster Virtual Disk'; SharedVolumeInfo = @([pscustomobject]@{ FriendlyVolumeName = $folder }) }
        }
    }
    Install-HVDownCheckRoleMocks
}

# The roles of a cluster and its resources, those of its VMs too. A kind is a word, or a number for which Windows has no word.
function global:Install-HVDownCheckRoleMocks {
    Mock Get-ClusterGroup {
        $role = { param($name, $kind, $on, $state)
            $owner = [pscustomobject]@{ Name = $on }
            $type = $kind -as [HVDownCheckKind]
            if ("$kind" -match '\A\d+\z') { $type = [enum]::ToObject([HVDownCheckKind], [int]$kind) }
            [pscustomobject]@{ Name = $name; GroupType = $type; State = $state; OwnerNode = $owner }
        }
        $cluster = (Get-HVDownCheckHere -Command 'Get-ClusterGroup').Cluster
        foreach ($one in $global:HVDownCheck.Clusters[$cluster].Roles) { & $role $one[0] $one[1] $one[2] 'Online' }
        foreach ($vm in @(Get-HVDownCheckClusterVms)) { & $role $vm.Name 'VirtualMachine' $vm.On $vm.State }
    }
    Mock Get-ClusterResource {
        $kind = { param($name) [pscustomobject]@{ Name = $name } }
        [pscustomobject]@{ Name = 'Cluster Name'; ResourceType = (& $kind 'Network Name'); OwnerGroup = (& $kind 'Cluster Group') }
        foreach ($vm in @(Get-HVDownCheckClusterVms)) {
            $of = @{ ResourceType = (& $kind 'Virtual Machine'); OwnerGroup = (& $kind $vm.Name) }
            [pscustomobject]($of + @{ Name = "Virtual Machine $($vm.Name)"; State = $vm.State; VmID = $vm.Id })
        }
    }
    Mock Get-ClusterParameter { [pscustomobject]@{ Name = $Name; Value = $InputObject.$Name } }
}
