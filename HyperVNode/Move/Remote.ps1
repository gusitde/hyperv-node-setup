# The cluster as this server sees it in step 5. The cluster commands (the PowerShell module
# FailoverClusters) run ON THIS SERVER with -Cluster <the cluster's name>, never inside a remote
# session on a node: there Add-ClusterVirtualMachineRole is refused. Step 5 opens no remote session
# at all. A folder on a node is looked at through the node's administrative share. Every name, id
# and path goes to a command as the value of a parameter and is never part of a command text.

# True when the cluster commands are on this server (the Windows feature RSAT-Clustering-PowerShell).
function Test-ClusterTools {
    return [bool](Get-Command -Name Get-ClusterGroup -ErrorAction SilentlyContinue)
}

# Installs the cluster commands: the feature RSAT-Clustering-PowerShell, which brings the commands
# only; or, by its name, Hyper-V-PowerShell, the commands of Hyper-V without its role (step 16 on a
# server that is no Hyper-V host). Throws when Windows does not install it. Returns $true when Windows
# asks for a restart, which these features are not expected to do.
function Install-ClusterTools {
    param([string]$Feature = 'RSAT-Clustering-PowerShell')
    Reset-WindowContext
    $result = Install-WindowsFeature -Name $Feature -ErrorAction Stop
    if (-not $result.Success) { throw "Install-WindowsFeature $Feature did not succeed." }
    return ("$($result.RestartNeeded)" -ne 'No')
}

# The name of a thing of the cluster (a node, a group, a resource type): its Name, or its text when
# it has no such property.
function Get-ClusterObjectName {
    param($Thing)
    if ($null -eq $Thing) { return '' }
    if ($Thing -isnot [string] -and $Thing.PSObject.Properties['Name']) { return "$($Thing.Name)" }
    return "$Thing"
}

# The cluster resources of the type Virtual Machine: one for each VM that the cluster cares for. An
# error goes to the caller.
function Get-ClusterVMResources {
    param([string]$Cluster)
    return @(Get-ClusterResource -Cluster $Cluster -ErrorAction Stop | Where-Object { (Get-ClusterObjectName $_.ResourceType) -eq 'Virtual Machine' })
}

# The cluster resource of a VM: the resource of type Virtual Machine whose VmID is the VM's id, or
# $null when the cluster has none (then it has no role for the VM). The cluster's own list is read
# and compared. Asking by the id (Get-ClusterGroup -VMId) is not used for it: for a VM without a
# role, and for an id of no VM at all, that command throws an error of the kind InvalidArgument
# with a text in the language of Windows, which cannot be told from a real fault (seen on a real
# cluster: it made a role that was removed look like a failed task). An error of the read goes to
# the caller: a role that could not be read is never taken as "no role".
function Get-ClusterVMResource {
    param([string]$Cluster, [string]$Id)
    $want = "$([guid]$Id)"
    foreach ($res in @(Get-ClusterVMResources -Cluster $Cluster)) {
        $has = "$((Get-ClusterParameter -InputObject $res -Name VmID -ErrorAction Stop).Value)"
        if ($has -ieq $want) { return $res }
    }
    return $null
}

# The roles whose VM no node of the cluster shows: @{ Role; State; Owner } each. $Seen: the ids of the
# VMs that its nodes showed. A role that was stopped as a whole takes its VM out of Hyper-V (measured
# on a real Azure Local system): its files are there, and in use again once the role is started, and
# no list of VMs names it. An error goes to the caller: roles that could not be read are never "none".
function Get-ClusterHiddenVMs {
    param([string]$Cluster, [string[]]$Seen)
    foreach ($res in @(Get-ClusterVMResources -Cluster $Cluster)) {
        $id = "$((Get-ClusterParameter -InputObject $res -Name VmID -ErrorAction Stop).Value)"
        if (@($Seen) -contains $id) { continue }
        @{ Role = (Get-ClusterObjectName $res.OwnerGroup); State = "$($res.State)"; Owner = (Get-ClusterObjectName $res.OwnerNode) }
    }
}

# The cluster role (group) of a VM, found by the VM's id (Get-ClusterVMResource). Returns $null when
# the cluster has no role for it, else @{ Name; State; Owner; Priority; Preferred;
# Types; AntiAffinity; FailoverThreshold; FailoverPeriod; AutoFailback }: Owner is the node the role
# is on, Types the resource types in the role (a role that holds more than the VM and its
# configuration is not removed by this wizard). An error goes to the caller: a role that
# could not be read is never taken as "no role".
function Get-ClusterVMGroup {
    param([string]$Cluster, [string]$Id)
    $mine = Get-ClusterVMResource -Cluster $Cluster -Id $Id
    if (-not $mine) { return $null }
    $group = $mine.OwnerGroup
    if (-not $group) { return $null }
    $name = "$($group.Name)"
    $inRole = @(Get-ClusterResource -Cluster $Cluster -ErrorAction Stop | Where-Object { (Get-ClusterObjectName $_.OwnerGroup) -eq $name })
    $owners = @((Get-ClusterOwnerNode -Cluster $Cluster -Group $name -ErrorAction Stop).OwnerNodes)
    return @{ Name = $name; State = "$($group.State)"; Owner = (Get-ClusterObjectName $group.OwnerNode); Priority = [int]$group.Priority
        Preferred = @($owners | ForEach-Object { Get-ClusterObjectName $_ } | Where-Object { $_ })
        Types = @($inRole | ForEach-Object { Get-ClusterObjectName $_.ResourceType } | Where-Object { $_ })
        AntiAffinity = @($group.AntiAffinityClassNames | Where-Object { "$_" } | ForEach-Object { "$_" })
        FailoverThreshold = "$($group.FailoverThreshold)"; FailoverPeriod = "$($group.FailoverPeriod)"; AutoFailback = "$($group.AutoFailbackType)" }
}

# Takes a VM out of the cluster's care: removes its cluster role with the resources in it. The VM
# itself is not removed. Throws when the cluster refuses.
function Remove-ClusterVMGroup {
    param([string]$Cluster, [string]$Id)
    $null = Remove-ClusterGroup -Cluster $Cluster -VMId ([guid]$Id) -RemoveResources -Force -ErrorAction Stop
}

# Puts a VM under the cluster's care: the cluster makes a role for it, named $Name when one is given
# (without it the cluster gives a name of its own). Throws when the cluster refuses.
function Add-ClusterVMRole {
    param([string]$Cluster, [string]$Id, [string]$Name = '')
    $params = @{ Cluster = $Cluster; VMId = ([guid]$Id); ErrorAction = 'Stop' }
    if ($Name) { $params['Name'] = $Name }
    $null = Add-ClusterVirtualMachineRole @params
}

# One shared volume of the cluster as step 5 uses it. Disk: the name in the parentheses of the
# resource name ("Cluster Virtual Disk (UserStorage_1)" gives UserStorage_1). A volume that is not
# Online is listed without touching SharedVolumeInfo: it may have none.
function ConvertTo-ClusterVolume {
    param($Volume)
    $name = "$($Volume.Name)"
    $disk = ''
    if ($name -match '\(([^()]+)\)\s*\z') { $disk = $Matches[1] }
    $out = @{ Name = $name; Disk = $disk; Path = ''; State = "$($Volume.State)"; FreeGB = $null; SizeGB = $null; Infra = $false }
    if ($out.State -eq 'Online') {
        $info = @($Volume.SharedVolumeInfo) | Select-Object -First 1
        if ($info) {
            $out.Path = "$($info.FriendlyVolumeName)".TrimEnd('\')
            $out.FreeGB = [math]::Round([double]$info.Partition.FreeSpace / 1GB, 1)
            $out.SizeGB = [math]::Round([double]$info.Partition.Size / 1GB, 1)
        }
    }
    $leaf = ($out.Path -split '\\')[-1]
    $out.Infra = ($leaf -match '(?i)\AInfrastructure_\d+\z') -or ($name -match '(?i)\(Infrastructure_\d+\)\s*\z')
    return $out
}

# The shared volumes of the cluster: @{ Name; Disk; Path; State; FreeGB; SizeGB; Infra } each. Path is
# the folder under which every node shows the volume (C:\ClusterStorage\Volume1). Infra: a volume
# that Azure Local keeps for itself. An error goes to the caller.
function Get-ClusterVolumes {
    param([string]$Cluster)
    return @(Get-ClusterSharedVolume -Cluster $Cluster -ErrorAction Stop | ForEach-Object { ConvertTo-ClusterVolume -Volume $_ })
}

# A folder of a node as this server reaches it, through the node's administrative share:
# C:\ClusterStorage\Volume1\x on azl-n1.corp.example is \\azl-n1.corp.example\C$\ClusterStorage\Volume1\x.
# '' when the name is no computer name or the path is no drive path.
function ConvertTo-NodeSharePath {
    param([string]$Fqdn, [string]$Path)
    if (-not (Test-MoveComputer -Name $Fqdn) -or "$Path" -cnotmatch '\A[A-Za-z]:(\\|\z)') { return '' }
    return ('\\{0}\{1}${2}' -f $Fqdn, "$Path".Substring(0, 1), "$Path".Substring(2).TrimEnd('\'))
}

# The names of the files in a folder, at any depth, at most $Max. Returns @{ Files; Cut }: Cut is
# $true when the walk stopped after 200 folders (what could not be looked through is not called
# empty). Folders alone do not count: Hyper-V leaves empty folders behind when a VM moves away. A
# folder that leads elsewhere (a junction, a link) is not entered. An error goes to the caller.
function Find-MoveFolderFiles {
    param([string]$Path, [int]$Max = 5)
    $files = New-Object System.Collections.ArrayList
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue($Path)
    for ($seen = 0; $queue.Count -gt 0 -and $files.Count -lt $Max; $seen++) {
        if ($seen -ge 200) { return @{ Files = @($files); Cut = $true } }
        foreach ($item in @(Get-ChildItem -LiteralPath $queue.Dequeue() -Force -ErrorAction Stop)) {
            $leads = (([int]$item.Attributes) -band [int][System.IO.FileAttributes]::ReparsePoint) -ne 0
            if (-not $item.PSIsContainer) { if ($files.Count -lt $Max) { $null = $files.Add("$($item.Name)") } }
            elseif (-not $leads) { $queue.Enqueue("$($item.FullName)") }
        }
    }
    return @{ Files = @($files); Cut = $false }
}

# True when a folder holds a file, at any depth (Find-MoveFolderFiles). An error goes to the caller.
function Test-FolderHoldsFile {
    param([string]$Path)
    $found = Find-MoveFolderFiles -Path $Path -Max 1
    return (@($found.Files).Count -gt 0 -or $found.Cut)
}

# What a folder is now, on a node ($Fqdn, looked at through its administrative share) or on this
# server ($Fqdn ''), with the names of up to $Max files in it. Returns @{ State; Files }: State is
# none (it is not there), empty (it holds no file), files, or unread. The drive of the folder, and
# the cluster volume that it is on (Test-MoveVolumeThere), must answer before "none" is said: a share
# that cannot be reached, or a volume that is offline, must never look like a folder that is not there.
function Get-NodeFolderFiles {
    param([string]$Fqdn, [string]$Path, [int]$Max = 5)
    $out = @{ State = 'unread'; Files = @() }
    if (-not (Test-MoveFolderPath -Path $Path)) { return $out }
    $look = "$Path".TrimEnd('\')
    $drive = "$Path".Substring(0, 3)
    if ($Fqdn) { $look = ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $Path; $drive = ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $drive }
    if (-not $look -or -not $drive) { return $out }
    try {
        if (-not (Test-Path -LiteralPath $drive -ErrorAction Stop)) { return $out }
        if (-not (Test-Path -LiteralPath $look -ErrorAction Stop)) { if (Test-MoveVolumeThere -Open $look) { $out.State = 'none' }; return $out }
        $found = Find-MoveFolderFiles -Path $look -Max $Max
        $out.Files = @($found.Files)
        $out.State = 'empty'
        if ($out.Files.Count -gt 0 -or $found.Cut) { $out.State = 'files' }
    }
    catch { $out.State = 'unread'; $out.Files = @() }
    return $out
}

# What a folder is now: none, empty, files or unread (see Get-NodeFolderFiles).
function Get-NodeFolderState {
    param([string]$Fqdn, [string]$Path)
    return (Get-NodeFolderFiles -Fqdn $Fqdn -Path $Path -Max 1).State
}

# One folder as it is now, looked up in the folder above it, on a node ($Fqdn) through its
# administrative share: @{ State; Leads; Why }. State: none (it, or the folder above it, is not
# there), there, or unread (Why: the first line of the error). Leads: it leads elsewhere (a junction
# or a link: Windows follows it, so what is put into it lands where it points). The folder above is
# listed, not the folder itself asked: a link whose target is gone is listed too.
function Get-MoveFolderItem {
    param([string]$Fqdn, [string]$Path)
    $above = Get-MoveParentPath -Path $Path
    if ($Fqdn) { $above = ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $above }
    $leaf = ("$Path".TrimEnd('\') -split '\\')[-1]
    $out = @{ State = 'none'; Leads = $false; Why = '' }
    try {
        if (-not (Test-Path -LiteralPath $above -ErrorAction Stop)) { return $out }
        $item = @(Get-ChildItem -LiteralPath $above -Force -ErrorAction Stop | Where-Object { "$($_.Name)" -ieq $leaf }) | Select-Object -First 1
    }
    catch { $out.State = 'unread'; $out.Why = Get-MoveErrorLine $_; return $out }
    if (-not $item) { return $out }
    $out.State = 'there'
    $out.Leads = (([int]$item.Attributes) -band [int][System.IO.FileAttributes]::ReparsePoint) -ne 0
    return $out
}

# The folders directly below a folder ($Path as the node names it; on a node looked at through its
# administrative share). Returns @{ Items; Why }: Items holds @{ Path; State; Leads; Why } for each,
# Path as the node names it, Leads for a junction or a link; Why is the first line of the error when
# the folder cannot be listed.
function Get-MoveSubfolders {
    param([string]$Fqdn, [string]$Path)
    $look = $Path
    if ($Fqdn) { $look = ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $Path }
    try { $all = @(Get-ChildItem -LiteralPath $look -Force -ErrorAction Stop | Where-Object { $_.PSIsContainer }) }
    catch { return @{ Items = @(); Why = (Get-MoveErrorLine $_) } }
    $items = @($all | ForEach-Object {
            $leads = (([int]$_.Attributes) -band [int][System.IO.FileAttributes]::ReparsePoint) -ne 0
            @{ Path = "$Path\$($_.Name)"; State = 'there'; Leads = $leads; Why = '' } })
    return @{ Items = $items; Why = '' }
}

# The owner of a file or folder ($Path; on a node its administrative share path): @{ Sid; Name; Why }.
# Why says what kept it from being read: the first line of the error, or that Windows named none.
function Get-MoveFolderOwner {
    param([string]$Path)
    $owner = Get-ItemOwner -Path $Path
    if ($owner -and "$($owner.Sid)") { return @{ Sid = "$($owner.Sid)"; Name = "$($owner.Name)"; Why = '' } }
    $why = 'Windows named no owner of it'
    try { $null = Get-Acl -LiteralPath $Path -ErrorAction Stop } catch { $why = Get-MoveErrorLine $_ }
    return @{ Sid = ''; Name = ''; Why = $why }
}

# The free memory of a computer ('' = this server). Returns @{ GB; Why }: GB in GB, or $null with the
# first line of the error in Why when it cannot be read. Win32_OperatingSystem gives it in KB.
function Get-NodeFreeMemoryGB {
    param([string]$Fqdn)
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    try {
        $os = @(Get-CimInstance @where -ClassName Win32_OperatingSystem -ErrorAction Stop) | Select-Object -First 1
        if ($null -eq $os -or $null -eq $os.FreePhysicalMemory) { return @{ GB = $null; Why = 'Windows gave no figure' } }
        return @{ GB = [math]::Round([double]$os.FreePhysicalMemory / 1MB, 1); Why = '' }
    }
    catch { return @{ GB = $null; Why = (Get-MoveErrorLine $_) } }
}

# Whether a node has the service wssdagent, the node agent of Azure Local's cloud layer (MOC).
# Returns @{ State; Why }: State yes, no, or unread (Why: the first line of the error). The service
# is looked up by its name among all services: no name goes into a query text.
function Get-NodeArcAgent {
    param([string]$Fqdn)
    try { $all = @(Get-CimInstance -ComputerName $Fqdn -ClassName Win32_Service -Filter "Name='wssdagent'" -ErrorAction Stop) }
    catch { return @{ State = 'unread'; Why = (Get-MoveErrorLine $_) } }
    if (@($all | Where-Object { "$($_.Name)" -eq 'wssdagent' }).Count -gt 0) { return @{ State = 'yes'; Why = '' } }
    return @{ State = 'no'; Why = '' }
}

# Whether the cluster shows a node fit to take part in a move now: '' when it is Up and not being
# drained, else the reason in a sentence.
function Get-ClusterNodeNow {
    param([string]$Cluster, [string]$Name)
    try { $node = @(Get-ClusterNode -Cluster $Cluster -Name $Name -ErrorAction Stop) | Select-Object -First 1 }
    catch { return "the state of $Name could not be read now: $(Get-MoveErrorLine $_)" }
    if (-not $node) { return "the state of $Name could not be read now: the cluster did not name it" }
    if ("$($node.State)" -ne 'Up') { return "$Name is $($node.State) now" }
    if ("$($node.DrainStatus)" -eq 'InProgress') { return "$Name is being drained now" }
    return ''
}
