# The day-0 validation, the versions: does the Windows of this server run the VMs of the cluster?
# A VM has a configuration version, and a server runs the versions its Windows knows. A version is
# never lowered: a VM whose version this server does not run cannot come here at all, not even shut
# down. So this is validated first, before anything is set up. It only reads, and it needs no
# Hyper-V command on this server: the nodes are asked over a session that demands Kerberos.

# The VM configuration versions that a Windows Server runs, by its build, for a server that has no
# Hyper-V yet. Only what was read on real servers is listed here; another build is not known.
$script:BuildVMVersions = @{
    '20348' = @('8.0', '8.1', '8.2', '8.3', '9.0', '9.1', '9.2', '9.3', '10.0')
    '26100' = @('8.0', '8.1', '8.2', '8.3', '9.0', '9.1', '9.2', '9.3', '10.0', '10.5', '11.0', '11.1', '11.2', '12.0')
}

# The oldest Windows Server the wizard is made for, as a build, and its name.
$script:OldestBuild = 20348
$script:OldestName = 'Windows Server 2022'

# The build of the Windows on this server, as a number (0 when it cannot be read).
function Get-HostBuild {
    try { return [int]"$((Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).BuildNumber)" }
    catch { return 0 }
}

# The VM configuration versions this server runs. With Hyper-V on this server, Hyper-V says it; before
# phase 1 they are taken from the build of Windows. Returns @{ Versions; How }: no versions when
# neither is known.
function Get-HostVMVersions {
    $out = @{ Versions = @(); How = '' }
    if (Get-Command -Name Get-VMHostSupportedVersion -ErrorAction SilentlyContinue) {
        try { $out.Versions = @(Get-VMHostSupportedVersion -ErrorAction Stop | ForEach-Object { "$($_.Version)" }) } catch { $out.Versions = @() }
        if ($out.Versions.Count -gt 0) { $out.How = 'Hyper-V on this server says so'; return $out }
    }
    $build = "$(Get-HostBuild)"
    if ($script:BuildVMVersions.ContainsKey($build)) { $out.Versions = @($script:BuildVMVersions[$build]); $out.How = "by the build of its Windows ($build)" }
    return $out
}

# The configuration version of each VM on one node, read over a session that demands Kerberos (no
# Hyper-V command of this server is needed). Returns one version per VM. Throws when the node cannot
# be read. A function of its own so that the tests can stand in for the node.
function Get-NodeVMVersions {
    param([string]$Fqdn)
    $session = New-CimSession -ComputerName $Fqdn -Authentication Kerberos -OperationTimeoutSec 60 -ErrorAction Stop
    try {
        $ask = @{ CimSession = $session; Namespace = 'root\virtualization\v2'; ClassName = 'Msvm_VirtualSystemSettingData'
            Filter = "VirtualSystemType='Microsoft:Hyper-V:System:Realized'" }
        return @(Get-CimInstance @ask -ErrorAction Stop | ForEach-Object { "$($_.Version)" })
    }
    finally { try { Remove-CimSession -CimSession $session -ErrorAction Stop } catch { $null = $_ } }
}

# The highest of a list of versions, as text ('' for none).
function Get-HighestVersion {
    param([string[]]$Versions)
    $sorted = @($Versions | Where-Object { $_ -match '\A\d+\.\d+\z' } | Sort-Object { [version]$_ } -Descending)
    if ($sorted.Count -eq 0) { return '' }
    return "$($sorted[0])"
}

# The Windows of this server is one the wizard is made for.
function Get-RightsOsRow {
    $build = Get-HostBuild
    if ($build -eq 0) { return (New-RightsRow -Key 'Os' -Result 'NOT KNOWN' -Found 'the build of Windows could not be read' -Do 'Read it with winver.') }
    if ($build -ge $script:OldestBuild) { return (New-RightsRow -Key 'Os' -Result 'PASS' -Found "build $build") }
    $do = "Install $($script:OldestName) or a newer Windows Server on this server first."
    return (New-RightsRow -Key 'Os' -Result 'FAIL' -Found "build $build is older than $($script:OldestName) (build $($script:OldestBuild))" -Do $do)
}

# What was read on the nodes: @{ Versions (one per VM); Unread (the nodes that could not be read) }.
function Read-ClusterVMVersions {
    param($Link)
    $out = @{ Versions = @(); Unread = @() }
    foreach ($node in @($Link.Nodes)) {
        if ($node.State -ne 'Up' -or $node.Unasked) { $out.Unread += "$($node.Name)"; continue }
        try { $out.Versions += @(Get-NodeVMVersions -Fqdn "$($node.Fqdn)") }
        catch { $out.Unread += "$($node.Name)" }
    }
    return $out
}

# What to do when VMs have a version this server does not run.
function Get-RightsVersionsDo {
    param([string]$Needed)
    return ("A version is never lowered, so these VMs cannot come to this server as it is, not even shut down. Before anything else, " +
        "put a Windows Server on this server that runs version $Needed (Get-VMHostSupportedVersion on a server lists what it runs), " +
        'or plan to build each of these VMs anew around copies of its disks. Phases 1 to 4 would run all the same, and phase 5 would refuse these VMs.')
}

# This server runs the configuration versions of the VMs on the cluster. FAIL when a VM has a version
# that this server does not run; NOT KNOWN when the server's versions or a node could not be read.
function Get-RightsVersionsRow {
    param($Link)
    $here = Get-HostVMVersions
    $there = Read-ClusterVMVersions -Link $Link
    $top = Get-HighestVersion -Versions $here.Versions
    if ($here.Versions.Count -eq 0) {
        $do = 'Phase 1 puts Hyper-V on this server: validate again after it. Until then compare by hand: Get-VMHostSupportedVersion.'
        return (New-RightsRow -Key 'Versions' -Result 'NOT KNOWN' -Found 'the versions this server runs are not known for its Windows' -Do $do)
    }
    $bad = @($there.Versions | Where-Object { $here.Versions -notcontains $_ })
    if ($bad.Count -gt 0) {
        $which = @($bad | Sort-Object { [version]$_ } -Unique) -join ', '
        $found = "$($bad.Count) of $(@($there.Versions).Count) VM(s) have a version this server does not run ($which); " +
            "this server runs up to $top ($($here.How))"
        return (New-RightsRow -Key 'Versions' -Result 'FAIL' -Found $found -Do (Get-RightsVersionsDo -Needed (Get-HighestVersion -Versions $bad)))
    }
    if (@($there.Unread).Count -gt 0) {
        $found = "the VMs of $($there.Unread -join ', ') could not be read; the $(@($there.Versions).Count) VM(s) that were read run here"
        return (New-RightsRow -Key 'Versions' -Result 'NOT KNOWN' -Found $found -Do 'Validate again when every node is up and answers.')
    }
    $seen = @($there.Versions | Sort-Object { [version]$_ } -Unique) -join ', '
    if (-not $seen) { $seen = 'none' }
    $found = "$(@($there.Versions).Count) VM(s), version(s) $seen; this server runs up to $top ($($here.How))"
    return (New-RightsRow -Key 'Versions' -Result 'PASS' -Found $found)
}
