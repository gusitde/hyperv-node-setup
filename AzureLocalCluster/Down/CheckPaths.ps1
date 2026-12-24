# Task 17.1: the line T-7. A VM can run on the new cluster, or on this server, and still have a file on the old one: a disk that another disk
# stands on, a checkpoint, an image in its DVD drive. So every path of every VM there is judged, also of a VM that no list names. A file
# counts as safe on a volume of the new cluster and on a drive of this server itself, and nowhere else.

# A path without the sign that Windows sometimes puts before a drive.
function Get-DownCheckPlainPath {
    param([string]$Path)
    return ($Path -replace '\A\\\\\?\\(?=[A-Za-z]:\\)', '')
}

# What speaks against a path on this server, as @{ State; Why }; nothing when it lies on a drive of this server itself. A disk that is reached
# over the network, or that is a file itself, looks like a drive here and can lie anywhere.
function Get-DownCheckHerePath {
    param($Look, [string]$Path)
    $letter = $Path.Substring(0, 2)
    if ($Path -match '\A[A-Za-z]:\\ClusterStorage(\\|\z)') { return @{ State = 'open'; Why = 'it lies on a volume of a cluster that was not read' } }
    if ($Look.Here.DrivesWhy) { return @{ State = 'open'; Why = "the drives of this server could not be read ($($Look.Here.DrivesWhy))" } }
    $drive = @($Look.Here.Drives | Where-Object { "$($_.Letter):" -eq $letter })[0]
    if (-not $drive) { return @{ State = 'wrong'; Why = "$letter is no drive of this server itself" } }
    if ($drive.Bus -eq 'iSCSI') { return @{ State = 'open'; Why = "$letter is reached over the network (iSCSI), and whose disk it is was not read" } }
    if ($drive.Bus -eq 'File Backed Virtual') { return @{ State = 'open'; Why = "$letter is a disk in a file, and where that lies was not read" } }
}

# The same for a path on a server of the new cluster: nothing when it lies on a volume that the cluster names now.
function Get-DownCheckNewPath {
    param($Look, [string]$Path)
    if ($Look.New.InsideWhy) { return @{ State = 'open'; Why = "the volumes of $($Look.New.Name) could not be read" } }
    if (Test-AcrossPathIn -Path $Path -Places @($Look.New.Inside.Volumes)) { return }
    return @{ State = 'wrong'; Why = "it lies on no volume of $($Look.New.Name)" }
}

# What speaks against a share: whether its server is one of the old cluster, by the name or the address in the path. Of any other share nobody
# read whose files they are: a second name of an old server looks like another server.
function Get-DownCheckShare {
    param($Look, [string]$Path)
    $at = ("$Path".TrimStart('\') -split '\\')[0]
    $names = @($Look.Old.Name) + @($Look.Old.Servers | ForEach-Object { $_.Name })
    $own = @($Look.Old.Servers | ForEach-Object { $_.Facts.Addresses } | Where-Object { $_ } | ForEach-Object { ConvertTo-DownCheckAddress $_ })
    $mine = $names -contains (Get-CatchUpShort $at) -or $own -contains (ConvertTo-DownCheckAddress $at)
    if ($mine) { return @{ State = 'wrong'; Why = "it lies on $($Look.Old.Name)" } }
    return @{ State = 'open'; Why = "it lies on a share of $at, and whose files these are was not read" }
}

# What speaks against one path of a VM, or nothing. $Where: loaner or new. The name of a folder in which no file has to lie yet (Setting)
# counts only when it leads to another computer.
function Get-DownCheckPathWhy {
    param($Look, [string]$Where, $Path)
    $at = Get-DownCheckPlainPath -Path "$($Path.Path)"
    if ($at -match '\A\\\\[^?.]') { return (Get-DownCheckShare -Look $Look -Path $at) }
    if ("$($Path.Why)") { return @{ State = 'open'; Why = "$($Path.Why)" } }
    if ($Path.Setting) { return }
    if ($at -notmatch '\A[A-Za-z]:\\') { return @{ State = 'open'; Why = 'it is no path on a drive' } }
    if ($Where -eq 'loaner') { return (Get-DownCheckHerePath -Look $Look -Path $at) }
    return (Get-DownCheckNewPath -Look $Look -Path $at)
}

# The paths of one VM that are not safe, as @{ Wrong; Open }: '' or a sentence with the VM and the first of them. Every VM is named; of its paths
# as many as somebody can read.
function Get-DownCheckVmPaths {
    param($Look, $Vm)
    $found = @{ wrong = @(); open = @() }
    foreach ($path in @($Vm.Paths)) {
        $why = Get-DownCheckPathWhy -Look $Look -Where $Vm.Where -Path $path
        if ($why) { $found[$why.State] += "$("$($path.Kind) $($path.Path)".Trim()): $($why.Why)" }
    }
    if (@($Vm.Paths).Count -eq 0) { $found.open += 'no path of it was read' }
    $say = @{ Wrong = ''; Open = '' }
    if ($found.wrong.Count -gt 0) { $say.Wrong = "$($Vm.Name) on $($Vm.On): $(Get-FirewallFew -Items $found.wrong -Show 4)" }
    if ($found.open.Count -gt 0) { $say.Open = "$($Vm.Name) on $($Vm.On), not read: $(Get-FirewallFew -Items $found.open -Show 4)" }
    return $say
}

# T-7. A VM of the new cluster whose role was stopped is not shown by Hyper-V, and nobody can say where its files lie.
function Get-DownCheckPathsLine {
    param($Look)
    $wrong = @(); $open = @(Get-DownCheckNewDark -Look $Look)
    $vms = @($Look.Seen | Where-Object { $_.Where -ne 'old' })
    foreach ($vm in $vms) {
        $off = "$($vm.Name) on $($Look.New.Name): its role is $("$($vm.State)".ToLowerInvariant()), so Hyper-V does not show where its files lie"
        if ($vm.Hidden) { $open += $off; continue }
        $say = Get-DownCheckVmPaths -Look $Look -Vm $vm
        $wrong += $say.Wrong
        $open += $say.Open
    }
    $do = 'Bring each file to a volume of the new cluster or a drive of this server (Move-VMStorage, or Failover Cluster Manager), or take the image ' +
        'out of the drive of the VM. For a role that is stopped, bring its resource Virtual Machine Configuration online: the VM itself stays off.'
    $good = "$($vms.Count) VM(s) on $($Look.New.Name) and on this server were read, with every disk, checkpoint and image: all lie on volumes of " +
        "$($Look.New.Name) or on drives of this server"
    return (Get-DownCheckLine -Id 'T-7' -Wrong $wrong -Open $open -Good $good -Do $do)
}
