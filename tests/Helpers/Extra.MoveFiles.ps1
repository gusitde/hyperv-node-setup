# The stand-in world of phase 5, part 3: folders (through the administrative share of a node, and on this server) and the reads
# of the system (free memory, the service wssdagent, the cluster feature). ASCII only.
# A folder on a node is looked at as \\<node fqdn>\C$\<path>: Test-Path and Get-ChildItem answer from the folder list of the node
# ($W.Nodes[fqdn].Folders: folder key -> file names). A folder exists when it is in the list, when a folder below it is, or when
# it is a shared volume of the cluster or one of its parents. A node with ShareFails throws on both. A mock of Get-ChildItem or
# Test-Path that a test makes AFTER Install-HVMocksMove hides these answers.

# What a path names: @{ Where; Key } for \\host\C$\x (the node) and for X:\x (this server), $null for another path.
function global:Get-HVMovePathTarget {
    param([string]$Path)
    $unc = [regex]::Match($Path, '^\\\\([^\\]+)\\([A-Za-z])\$(.*)$')
    if ($unc.Success) {
        $key = ConvertTo-HVMoveKey ($unc.Groups[2].Value + ':' + $unc.Groups[3].Value)
        return @{ Where = (Resolve-HVMoveWhere $unc.Groups[1].Value); Key = $key; Unc = $true }
    }
    if ($Path -match '^[A-Za-z]:\\' -or $Path -match '^[A-Za-z]:$') { return @{ Where = 'host'; Key = (ConvertTo-HVMoveKey $Path); Unc = $false } }
    return $null
}

# The parents of a volume path and the volume itself exist on every node.
function global:Test-HVMoveVolumeFolder {
    param([string]$Key)
    if ($Key -eq 'c:' -or $Key -eq 'c:\clusterstorage') { return $true }
    foreach ($v in @($global:HVWorld.ClusterVolumes)) { if ((ConvertTo-HVMoveKey $v.Path) -eq $Key) { return $true } }
    return $false
}

# True when the folder exists on that computer. Throws when the share of the node cannot be read.
function global:Test-HVMoveFolderExists {
    param($Target)
    $W = $global:HVWorld
    $where = $Target.Where; $key = $Target.Key
    if ($where -ne 'host' -and -not $W.Nodes.ContainsKey($where)) { return $false }
    if ($where -ne 'host' -and $W.Nodes[$where].ShareFails) { throw "$($W.Nodes[$where].ShareFails)" }
    $folders = Get-HVMoveFolders -Where $where
    if ($folders.ContainsKey($key)) { return $true }
    foreach ($k in @($folders.Keys)) { if ($k.StartsWith($key + '\')) { return $true } }
    if ($where -ne 'host') { return (Test-HVMoveVolumeFolder -Key $key) }
    return ($key -match '^[a-z]:$' -and ($key -eq 'c:' -or $W.Volumes.ContainsKey($key.Substring(0, 1).ToUpper())))
}

# A file and a folder as Get-ChildItem shows them.
function global:New-HVMoveFileItem {
    param([string]$Path, [string]$Name)
    return [pscustomobject]@{ Name = $Name; FullName = "$Path\$Name"; PSIsContainer = $false; Length = [int64]1048576
        Attributes = [System.IO.FileAttributes]::Archive }
}
function global:New-HVMoveDirItem {
    param([string]$Path, [string]$Name, $Attributes)
    return [pscustomobject]@{ Name = $Name; FullName = "$Path\$Name"; PSIsContainer = $true; Length = $null; Attributes = $Attributes }
}

# What Get-ChildItem returns for a folder: its files and its folders directly below it. Throws when it is not there.
function global:Get-HVMoveChildren {
    param([string]$Path)
    $target = Get-HVMovePathTarget -Path $Path
    if (-not (Test-HVMoveFolderExists -Target $target)) { throw "Cannot find path '$Path' because it does not exist." }
    $folders = Get-HVMoveFolders -Where $target.Where
    $key = $target.Key
    foreach ($f in @($folders[$key])) { if ($f) { New-HVMoveFileItem -Path $Path -Name "$f" } }
    $seen = @{}
    foreach ($k in @($folders.Keys | Sort-Object)) {
        if (-not $k.StartsWith($key + '\')) { continue }
        $child = ($k.Substring($key.Length + 1) -split '\\')[0]
        if ($seen.ContainsKey($child)) { continue }
        $seen[$child] = $true
        New-HVMoveDirItem -Path $Path -Name $child -Attributes (Get-HVMoveFolderAttributes -Where $target.Where -Key "$key\$child")
    }
}

# The attributes of a folder: Directory, and ReparsePoint when the node lists it in Links.
function global:Get-HVMoveFolderAttributes {
    param([string]$Where, [string]$Key)
    $attr = [System.IO.FileAttributes]::Directory
    $links = @()
    if ($Where -ne 'host') { $links = @($global:HVWorld.Nodes[$Where].Links) }
    if ($links -contains $Key) { $attr = $attr -bor [System.IO.FileAttributes]::ReparsePoint }
    return $attr
}

# A folder of a computer is gone with everything below it.
function global:Remove-HVMoveFolder {
    param([string]$Where, [string]$Path)
    $folders = Get-HVMoveFolders -Where $Where
    $key = ConvertTo-HVMoveKey $Path
    foreach ($k in @($folders.Keys)) { if ($k -eq $key -or $k.StartsWith($key + '\')) { $folders.Remove($k) } }
}

# One disk file goes to the destination folder: the file of the VM itself is moved (gone from its folder), a parent disk is copied and
# stays where it is. Returns the new path.
function global:Move-HVMoveVhd {
    param([string]$Where, [string]$Path, [string]$Folder, [bool]$Own)
    $W = $global:HVWorld
    $new = "$Folder\$(Get-HVMoveLeafOf $Path)"
    $vhd = $W.Vhds[$Path]
    if (-not $vhd) { return $new }
    if ($Own) {
        $W.Vhds.Remove($Path)
        $folders = Get-HVMoveFolders -Where $Where
        $dir = ConvertTo-HVMoveKey (Get-HVMoveDirOf $Path)
        if ($folders.ContainsKey($dir)) { $folders[$dir] = @($folders[$dir] | Where-Object { $_ -ne (Get-HVMoveLeafOf $Path) }) }
    }
    else { $vhd = $vhd.PSObject.Copy() }
    $W.Vhds[$new] = $vhd
    return $new
}

# A disk of the VM and the chain of its parents go to the destination folder. Returns the file names there.
function global:Move-HVMoveDisk {
    param([string]$Where, $Disk, [string]$Own, [string]$Folder)
    $W = $global:HVWorld
    $leafs = @(); $path = "$($Disk.Path)"; $child = $null
    for ($level = 0; $path -and $level -lt 64; $level++) {
        $next = $(if ($W.Vhds[$path]) { "$($W.Vhds[$path].ParentPath)" } else { '' })
        $isOwn = ($level -eq 0) -or ((ConvertTo-HVMoveKey (Get-HVMoveDirOf $path)) -eq $Own)
        $new = Move-HVMoveVhd -Where $Where -Path $path -Folder $Folder -Own $isOwn
        if ($child) { $child.ParentPath = $new } else { $Disk.Path = $new }
        $child = $W.Vhds[$new]
        $leafs += Get-HVMoveLeafOf $new
        $path = $next
    }
    return $leafs
}

# The files of a VM go to the destination folder: Path, the disk paths, the parents, the folder lists. The folder it left is gone,
# except for the files that the world key MoveLeftBehind (VM name -> file names) keeps there.
function global:Move-HVMoveFiles {
    param($Vm, [string]$From, [string]$To, [string]$Folder)
    $own = ConvertTo-HVMoveKey $Vm.Path
    $leafs = @()
    foreach ($d in @($Vm.TestDrives | Where-Object { $_.Path })) { $leafs += Move-HVMoveDisk -Where $From -Disk $d -Own $own -Folder $Folder }
    Remove-HVMoveFolder -Where $From -Path "$($Vm.Path)"
    $left = $global:HVWorld.MoveLeftBehind
    if ($left -and $left.ContainsKey("$($Vm.Name)")) { (Get-HVMoveFolders -Where $From)[$own] = @($left["$($Vm.Name)"]) }
    $Vm.Path = $Folder
    (Get-HVMoveFolders -Where $To)[(ConvertTo-HVMoveKey $Folder)] = @($leafs | Select-Object -Unique)
}

# Install-WindowsFeature RSAT-Clustering-PowerShell: the cluster commands exist afterwards (no restart unless the world says so).
function global:Set-HVMoveClusterTools {
    $W = $global:HVWorld
    if ($W.ClusterToolsFail) { throw "$($W.ClusterToolsFail)" }
    $W.ClusterTools = $true
    $restart = 'No'
    if ($W.ClusterToolsRestart) { $restart = "$($W.ClusterToolsRestart)" }
    return [pscustomobject]@{ Success = $true; RestartNeeded = $restart; ExitCode = 'Success' }
}

# A read that the world makes fail: CimThrow of a node (Win32_OperatingSystem and Win32_Service), CimFails of a node or HostCimFails of
# this server (class name -> text). '' = the read works.
function global:Get-HVMoveCimFault {
    param([string]$ClassName, $Node)
    $W = $global:HVWorld
    $table = $W.HostCimFails
    if ($Node) {
        $table = $Node.CimFails
        if ($Node.CimThrow -and @('Win32_OperatingSystem', 'Win32_Service') -contains $ClassName) { return "$($Node.CimThrow)" }
    }
    if ($table -and $table.ContainsKey($ClassName)) { return "$($table[$ClassName])" }
    return ''
}

# The reads of Get-CimInstance that phase 5 adds: the service wssdagent of a node, the free memory and the build of this server, the
# storage of a node, a read that fails. $null = nothing special, the old answer of the world stands.
function global:Get-HVMoveCim {
    param([string]$ClassName, [string]$ComputerName, [string]$Filter)
    $W = $global:HVWorld
    $node = Get-HVNodeOf -ComputerName $ComputerName
    $fault = Get-HVMoveCimFault -ClassName $ClassName -Node $node
    if ($fault) { throw $fault }
    if ($ClassName -eq 'Win32_Service' -and "$Filter" -match 'wssdagent') {
        $rows = @()
        if ($node -and $node.Wssd) { $rows = @([pscustomobject]@{ Name = 'wssdagent'; State = 'Running'; StartMode = 'Auto' }) }
        return @{ Rows = $rows }
    }
    if ($ClassName -eq 'Win32_OperatingSystem' -and -not $node -and $null -ne $W.HostFreeMemGB) {
        $os = Get-HVCimOs -Node $null
        $os.FreePhysicalMemory = [int64]([double]$W.HostFreeMemGB * 1MB)
        if ($W.HostBuild) { $os.BuildNumber = "$($W.HostBuild)"; $os.Caption = Get-HVCaptionOf -Build "$($W.HostBuild)" }
        return @{ Rows = @($os) }
    }
    return (Get-HVMoveStorageCim -ClassName $ClassName -ComputerName $ComputerName)
}

function global:Install-HVMocksMoveFiles {
    $unc = { "$LiteralPath$Path" -match '^\\\\[^\\]+\\[A-Za-z]\$' }
    Mock Test-Path { Test-HVMoveFolderExists -Target (Get-HVMovePathTarget -Path "$LiteralPath$Path") } -ParameterFilter $unc
    Mock Get-ChildItem { Get-HVMoveChildren -Path "$LiteralPath$Path" } -ParameterFilter $unc
    # The folder of the test itself holds real files (the record, the answers, the pages): on Windows it has a drive letter too, and
    # it is never answered from the world.
    $local = { $global:HVWorld.ContainsKey('HostFolders') -and "$LiteralPath$Path" -match '^[A-Za-z]:\\' -and "$LiteralPath$Path" -notmatch '\.vhdx$' -and
        -not ("$global:HVTempFolder" -and "$LiteralPath$Path".StartsWith("$global:HVTempFolder", [System.StringComparison]::OrdinalIgnoreCase)) }
    Mock Test-Path { Test-HVMoveFolderExists -Target (Get-HVMovePathTarget -Path "$LiteralPath$Path") } -ParameterFilter $local
    Mock Get-ChildItem { Get-HVMoveChildren -Path "$LiteralPath$Path" } -ParameterFilter $local
}

function global:Install-HVMocksMoveSystem {
    Mock Get-CimInstance {
        Add-HVCall 'Get-CimInstance'
        $cn = Get-HVCimTarget -ComputerName $ComputerName -CimSession $CimSession -ClassName $ClassName
        $r = Get-HVMoveCim -ClassName $ClassName -ComputerName $cn -Filter $Filter
        if ($null -ne $r) { return @($r.Rows) }
        Get-HVCim -ClassName $ClassName -ComputerName $cn -Filter $Filter
    }
    Mock Install-WindowsFeature {
        Add-HVMoveCall 'Install-WindowsFeature' @{ Name = (@($Name) -join ',') }
        if (@($Name) -contains 'RSAT-Clustering-PowerShell') { return (Set-HVMoveClusterTools) }
        Set-HVFeatureInstalled -Name $Name
        [pscustomobject]@{ Success = $true; RestartNeeded = $global:HVWorld.RestartNeeded }
    }
}
