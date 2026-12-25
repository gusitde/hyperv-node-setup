# What task 17.1 reads of the old cluster, of the new one and of this server: every server by a remote session of its own, with the
# scripts of Down/CheckScripts.ps1. Nothing here asks a question, and a read that fails does not end the others: the cluster, the server or
# the part stands with its reason (Why), and the lines that need it read NOT CHECKED. An answer is taken only from the server that was
# meant.

# Runs one of the scripts on a server and proves who answered: the computer of that name, as a server of that cluster. A server whose
# cluster service does not run names no cluster: it is taken only when it has the service tag that its cluster names for it ($Serial).
# Returns the answer. Throws when the server does not answer, or another one does.
function Get-DownCheckAnswer {
    param([string]$Cluster, [string]$Fqdn, [scriptblock]$Script, [string]$Serial)
    $answer = @(Get-ChapterTwoFromNode -Node $Fqdn -Script $Script | Where-Object { $_ -is [System.Collections.IDictionary] })[-1]
    $name = Get-CatchUpShort $Fqdn
    if (-not $answer) { throw "$name gave no answer" }
    if ("$($answer.Name)" -ne $name) { throw "the name $Fqdn leads to the server $($answer.Name)" }
    $of = "$($answer.Cluster)"
    if ($of -and $of -ne $Cluster) { throw "$name is a server of the cluster $of, and not of $Cluster" }
    $same = $Serial -and "$($answer.Tag)" -eq $Serial
    if (-not $of -and -not $same) { throw "$name answers without a cluster, and nothing proves that it is still the server of $Cluster" }
    return $answer
}

# Whether a server of a cluster can be asked: '' or why not. One that its cluster shows as down is asked only when it takes a
# connection: its cluster service can be stopped while its Windows runs.
function Get-DownCheckSilent {
    param([string]$Fqdn, [string]$State)
    if ($State -in 'Up', 'Paused' -or (Test-ChapterTwoRemotePort -Server $Fqdn)) { return '' }
    return "it is $("$State".ToLowerInvariant()) and does not answer"
}

# What a cluster itself names, read through one of its servers: its roles, its VMs and its volumes. Every cluster has a role of its own:
# an answer without any role is no answer, and throws.
function Get-DownCheckInside {
    param([string]$Door)
    $inside = Get-ChapterTwoFromNode -Node $Door -Script $script:DownCheckClusterRead
    if (@($inside.Roles | Where-Object { $_ }).Count -eq 0) { throw 'it named no role, and every cluster has one' }
    return $inside
}

# One server of the old cluster: @{ Name; Fqdn; State; Serial; Read; Why; Facts }. $Taken: the names of the servers of the new cluster. A
# server that kept its name when it was installed for the new cluster gets no session for the old one: its name leads to the new.
function Read-DownCheckOldServer {
    param($Old, $Node, [string[]]$Taken)
    $name = "$($Node.Name)"
    $one = @{ Name = $name; Fqdn = (Get-CatchUpFqdn -Cluster $Old -Name $name); State = "$($Node.State)"; Serial = "$($Node.Serial)"
        Read = $false; Why = ''; Facts = $null }
    if ($Taken -contains $name) { $one.Why = "its name is that of a server of the new cluster, so nothing was asked under it"; return $one }
    $one.Why = Get-DownCheckSilent -Fqdn $one.Fqdn -State $one.State
    if ($one.Why) { return $one }
    try {
        $one.Facts = Get-DownCheckAnswer -Cluster $Old.Name -Fqdn $one.Fqdn -Script $script:DownCheckServerRead -Serial $one.Serial
        $one.Read = $true
    }
    catch { $one.Why = Get-GuardProblem -Problem $_ }
    return $one
}

# The old cluster, read through one of its servers ($Door), which must name it: @{ Name; Door; Why; Base; System; SystemWhy; Inside;
# InsideWhy; Servers }. Name is then the name that the cluster itself says, and Door the full name of the server.
function Read-DownCheckOld {
    param([string]$Name, [string]$Door, [string[]]$Taken)
    $old = @{ Name = $Name; Door = $Door; Why = ''; Base = $null; System = $null; SystemWhy = ''; Inside = $null; InsideWhy = ''; Servers = @() }
    if (-not $Door) { $old.Why = 'no server of it answers'; return $old }
    try {
        $base = Get-ChapterTwoClusterBase -Node $Door
        if ("$($base.Name)" -ne $Name) { throw "$Door is a server of the cluster $($base.Name), and not of $Name" }
        $old.Base = $base
    }
    catch { $old.Why = Get-GuardProblem -Problem $_; return $old }
    $old.Name = "$($old.Base.Name)"
    $old.Door = Get-CatchUpFqdn -Cluster $old -Name $Door
    try { $old.System = Get-ChapterTwoClusterSystem -Node $old.Door } catch { $old.SystemWhy = Get-GuardProblem -Problem $_ }
    try { $old.Inside = Get-DownCheckInside -Door $old.Door } catch { $old.InsideWhy = Get-GuardProblem -Problem $_ }
    $old.Servers = @($old.Base.Nodes | ForEach-Object { Read-DownCheckOldServer -Old $old -Node $_ -Taken $Taken })
    return $old
}

# One server of the new cluster: @{ Name; Fqdn; State; Read; Why; Tag; Installed; Vms }. Tag: its service tag, as its own BIOS says it.
function Read-DownCheckNewServer {
    param($Facts, $Node)
    $name = "$($Node.Name)"
    $one = @{ Name = $name; Fqdn = (Get-CatchUpFqdn -Cluster $Facts -Name $name); State = "$($Node.State)"; Read = $false; Why = ''; Tag = ''
        Installed = ''; Vms = @() }
    $one.Why = Get-DownCheckSilent -Fqdn $one.Fqdn -State $one.State
    if ($one.Why) { return $one }
    try {
        $answer = Get-DownCheckAnswer -Cluster "$($Facts.Name)" -Fqdn $one.Fqdn -Script $script:DownCheckVmRead -Serial "$($Node.Serial)"
        $one.Tag = "$($answer.Tag)"; $one.Installed = "$($answer.Installed)"; $one.Vms = @($answer.Vms | Where-Object { $_ })
        $one.Read = $true
    }
    catch { $one.Why = Get-GuardProblem -Problem $_ }
    return $one
}

# The new cluster, read through one of its servers ($Door): @{ Name; Door; Why; Facts; Inside; InsideWhy; Servers; Ports; PortsWhy; Storage;
# StorageWhy }. Facts: what task 18.1 reads of a cluster, with its lines (Lines). Ports: those of a cluster of one server that has no
# storage network yet; task 18.4 gives it one when two of them are free.
function Read-DownCheckNew {
    param([string]$Name, [string]$Door)
    $new = @{ Name = $Name; Door = $Door; Why = ''; Facts = $null; Inside = $null; InsideWhy = ''; Servers = @(); Ports = @(); PortsWhy = ''
        Storage = $null; StorageWhy = '' }
    if (-not $Door) { $new.Why = 'no server of it answers'; return $new }
    try { $new.Facts = Get-ChapterTwoClusterFacts -Name $Name -Node $Door } catch { $new.Why = Get-GuardProblem -Problem $_; return $new }
    $new.Name = "$($new.Facts.Name)"
    $new.Facts.Lines = @(Get-ClusterLines -Cluster $new.Facts)
    try { $new.Inside = Get-DownCheckInside -Door $Door } catch { $new.InsideWhy = Get-GuardProblem -Problem $_ }
    try { $new.Storage = Get-JoinStorage -Node $Door } catch { $new.StorageWhy = Get-GuardProblem -Problem $_ }
    if (Test-JoinNoStorageNetwork -Cluster $new.Facts) {
        try { $new.Ports = @(Get-JoinNetPorts -Node $Door) } catch { $new.PortsWhy = Get-GuardProblem -Problem $_ }
    }
    $new.Servers = @($new.Facts.Base.Nodes | ForEach-Object { Read-DownCheckNewServer -Facts $new.Facts -Node $_ })
    return $new
}

# The drives of this server that have a letter, each as @{ Letter; Bus }: Bus is how Windows reaches the disk under it (NVMe, SAS, iSCSI).
# A share that is mapped to a letter is no such drive. Throws when Windows names none: every server has one.
function Get-DownCheckDrives {
    $drives = @()
    foreach ($part in @(Get-Partition -ErrorAction Stop | Where-Object { "$($_.DriveLetter)" -match '\A[A-Za-z]\z' })) {
        $drives += @{ Letter = "$($part.DriveLetter)".ToUpperInvariant(); Bus = "$((Get-Disk -Number $part.DiskNumber -ErrorAction Stop).BusType)" }
    }
    if ($drives.Count -eq 0) { throw 'Windows named no drive with a letter' }
    return $drives
}

# This server: its VMs with every path that they use, its drives, and its addresses, by which its own sessions on the old servers are told. Without
# them such a session is shown as that of any other computer.
function Read-DownCheckHere {
    $here = @{ Name = "$env:COMPUTERNAME"; Read = $false; Why = ''; Vms = @(); Drives = @(); DrivesWhy = ''; Addresses = @() }
    try {
        $here.Vms = @((& $script:DownCheckVmRead).Vms | Where-Object { $_ })
        $here.Read = $true
    }
    catch { $here.Why = Get-GuardProblem -Problem $_ }
    try { $here.Drives = @(Get-DownCheckDrives) } catch { $here.DrivesWhy = Get-GuardProblem -Problem $_ }
    try { $here.Addresses = @(Get-NetIPAddress -ErrorAction Stop | ForEach-Object { "$($_.IPAddress)" }) } catch { $here.Addresses = @() }
    return $here
}
