# The stand-in for task 17.2 of chapter 2: the old cluster AZL-OLD, of which AZL-N1 and AZL-N2 answer while AZL-N3 is a node of the new cluster
# by now. What the servers say of their volumes, disks and file shares stands in tables, and so do the files on them. The script that walks a
# volume runs as it is: only its Get-ChildItem reads the table of the files. No test reaches a server. Fictional names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8 in Chapter2.DryRun.Tests.ps1): the wizard's own functions of task 17.2 with a changing verb, and that
# the task does its work for real.
$global:HVDownOwn += @('Invoke-DownFileStep')
$global:HVRealMore += @('17.2')

# What a server says of itself: one boot disk with the start partition, the drive C and the recovery partition, and one small partition that
# Windows keeps for itself. No file share, and nothing is encrypted.
function global:New-HVOldNode {
    param([string]$Name, [string]$Tag)
    $volume = { param($path, $letter, $label, $size, $type)
        @{ Path = "\\?\Volume{$path-$Name}\"; Letter = $letter; Label = $label; FileSystem = 'NTFS'; Removable = $false; Size = [long]$size; Type = $type
            Disk = '0' } }
    $volumes = @((& $volume 'efi' '' 'SYSTEM' 200MB '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'),
        (& $volume 'windows' 'C' 'OS' 400GB '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}'),
        (& $volume 'recovery' '' 'Recovery' 700MB '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}'))
    $disk = @{ Number = '0'; Name = 'Boot mirror'; Size = [long]480GB; Id = "{boot-$Name}"; Shared = $false; Offline = $false }
    return @{ Cluster = 'AZL-OLD'; Tag = $Tag; Windows = 'C:\Windows'; Disks = @($disk); Volumes = $volumes; Used = @('0')
        Parts = @(@{ Disk = '0'; Size = [long]16MB; Type = '{e3c9e316-0b5c-4db8-817d-f92df00215ae}' })
        Shares = @(); SharesWhy = ''; Locks = @(); LocksWhy = '' }
}

# Puts one more disk with one volume into what a server says of itself. $Shared: it is a disk of the cluster.
function global:Add-HVOldDisk {
    param([string]$Node, [string]$Number, [string]$Id, [string]$Letter = '', [string]$Label = 'Data', [bool]$Shared = $false, [string]$FileSystem = 'NTFS')
    $seen = $global:HVOldFiles.Nodes[$Node]
    $seen.Disks += @{ Number = $Number; Name = "Disk $Number"; Size = [long]2TB; Id = $Id; Shared = $Shared; Offline = $false }
    $seen.Volumes += @{ Path = "\\?\Volume{$Id}\"; Letter = $Letter; Label = $Label; FileSystem = $FileSystem; Removable = $false; Size = [long]2TB
        Type = '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}'; Disk = $Number }
    $seen.Used += $Number
}

# The files of a volume as rows of the table: 'path|bytes|written', and 'path|link' for a link to another folder. $On: the server, or * for a
# volume that every server reads the same.
function global:Set-HVOldFiles {
    param([string]$On, [string]$Root, [string[]]$Rows)
    $global:HVOldFiles.Files["$On|\\?\$Root"] = @($Rows)
}

# The world: two shared volumes, one of them with a file that nobody explains and two that moves kept; one cluster disk that is no shared
# volume, E: on AZL-N1; and one file that somebody left on the system drive of AZL-N2. Fails: by 'server|root' (or '*|root'), or by 'server cluster'
# and 'server node', the reason why a read fails. Closed: the folders of a volume that cannot be opened. Asked: which script ran where.
function global:Set-HVOldWorld {
    $shared = { param($n) @{ Name = "Cluster Virtual Disk (UserStorage_$n)"; State = 'Online'; Owner = "AZL-N$n"
            Paths = @(@{ Path = "C:\ClusterStorage\Volume$n"; Volume = "\\?\Volume{shared-$n}\" }) } }
    $node = { param($name, $tag, $state, $new)
        @{ Name = $name; Fqdn = "$name.corp.example"; Tag = $tag; State = $state; VMs = 0; Read = ($state -eq 'Up'); Explained = ''; InNew = $new } }
    $vm = { param($name, $where) @{ Id = "id-$name"; Name = $name; From = @('the scan'); Where = $where; On = ''; Paths = @() } }
    $down = @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example'; Node = 'AZL-N1.corp.example'; Kind = '22H2'; Given = @{}; Lines = @(); New = $null
        FileLines = @(); Listed = $false
        Nodes = @((& $node 'AZL-N1' 'ABC1231' 'Up' $false), (& $node 'AZL-N2' 'ABC1232' 'Up' $false), (& $node 'AZL-N3' 'ABC1233' 'Down' $true))
        Vms = @((& $vm 'APP-VM-03' 'loaner'), (& $vm 'PAYROLL-01' 'new'), (& $vm 'WEB-01' 'new'), (& $vm 'LAB-09' 'given up')) }
    $global:HVOldFiles = @{ Down = $down; Files = @{}; Fails = @{}; Closed = @{}; Asked = [System.Collections.Generic.List[string]]::new()
        Cluster = @{ Name = 'AZL-OLD'; Lost = @(); Shared = @((& $shared 1), (& $shared 2))
            Disks = @(@{ Name = 'Cluster Disk 2'; State = 'Online'; Owner = 'AZL-N1'; Disk = '{disk-2}'; Witness = $false }) }
        Nodes = @{ 'AZL-N1' = (New-HVOldNode -Name 'AZL-N1' -Tag 'ABC1231'); 'AZL-N2' = (New-HVOldNode -Name 'AZL-N2' -Tag 'ABC1232') } }
    Add-HVOldDisk -Node 'AZL-N1' -Number '7' -Id '{disk-2}' -Letter 'E' -Label 'Scans' -Shared $true
    Set-HVOldFiles '*' 'C:\ClusterStorage\Volume1\' @('Exports\customers.bak|322122547200|2026-09-03',
        'VMs\APP-VM-03\APP-VM-03.vhdx|85899345920|2026-12-01', 'VMs\PAYROLL-01\PAYROLL-01.vhdx|128849018880|2026-12-02')
    Set-HVOldFiles '*' 'C:\ClusterStorage\Volume2\' @()
    Set-HVOldFiles 'AZL-N1' 'E:\' @('Scans\scan-2025.tar|5368709120|2025-06-01')
    foreach ($name in 'AZL-N1', 'AZL-N2') {
        Set-HVOldFiles $name 'C:\' @('Windows\System32\ntdll.dll|2000000|2026-05-01', 'Program Files\Agent\agent.exe|1048576|2026-05-01',
            'ClusterStorage\Volume1|link')
        Set-HVOldFiles $name "Volume{efi-$name}\" @('EFI\Microsoft\Boot\bootmgfw.efi|1500000|2026-05-01')
        Set-HVOldFiles $name "Volume{recovery-$name}\" @('Recovery\WindowsRE\Winre.wim|500000000|2026-05-01')
    }
    $global:HVOldFiles.Files['AZL-N2|\\?\C:\'] += 'Temp\notes.txt|2048|2026-08-14'
}

# The two records of moves: APP-VM-03 went to this server in step 5, PAYROLL-01 to the new cluster in step 16. Both left their disk behind.
function global:Set-HVOldRecords {
    param([string]$Kept = 'C:\ClusterStorage\Volume1\VMs\APP-VM-03\APP-VM-03.vhdx', [string]$From = 'AZL-N2')
    $entry = New-HVCatchUpMove -Name 'APP-VM-03' -Id '11111111-2222-3333-4444-000000000003' -From $From
    $entry.at = '2026-12-01 10:30 UTC+00:00'; $entry.method = 'copy'; $entry.kept = @($Kept); $entry.keptGone = ''
    $null = Set-HVMoveProof -NoProof -Moves @($entry)
    $file = 'C:\ClusterStorage\Volume1\VMs\PAYROLL-01\PAYROLL-01.vhdx'
    $move = [ordered]@{ id = '11111111-2222-3333-4444-000000000001'; name = 'PAYROLL-01'; fromCluster = 'AZL-OLD'; fromNode = 'AZL-N1'; fromFolder = ''
        toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = ''; startedAt = '2026-12-02T08:00:00Z'; endedAt = '2026-12-02T09:00:00Z'
        result = 'moved by copy; the old files are kept'; state = 'Running'; role = 'PAYROLL-01'; seconds = 3600
        disks = @($file); kept = @($file); group = $null }
    Save-AcrossRecord -Record @{ Path = (Get-AcrossRecordPath); Doubt = ''; Moves = @($move) }
}

# What a folder of a volume holds, from the rows of the table: the shape that Get-ChildItem gives, as far as the walk reads it.
function global:Get-HVOldItems {
    [CmdletBinding()] param([string]$LiteralPath, [switch]$Force)
    $volume = $global:HVOldVolume
    $folder = $LiteralPath.Substring($volume.Root.Length)
    if (@($volume.Closed) -contains $folder.TrimEnd('\')) {
        Write-Error -Category PermissionDenied -Message "Access to the path '$LiteralPath' is denied."
        return
    }
    $told = @{}
    foreach ($row in $volume.Rows) {
        $cells = "$row" -split '\|'
        if (-not $cells[0].StartsWith($folder, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
        $name = $cells[0].Substring($folder.Length)
        $isFolder = $name.Contains('\') -or $cells[1] -eq 'link'
        $name = ($name -split '\\')[0]
        if ($isFolder -and $told[$name]) { continue }
        $told[$name] = $true
        $bits = 16
        if ($cells[1] -eq 'link') { $bits = 1040 }
        if ($isFolder) { [pscustomobject]@{ Name = $name; PSIsContainer = $true; Attributes = $bits }; continue }
        $when = ([datetime]::Parse($cells[2], [cultureinfo]::InvariantCulture, 'AssumeUniversal, AdjustToUniversal'))
        [pscustomobject]@{ Name = $name; PSIsContainer = $false; Attributes = 32; Length = [long]$cells[1]; LastWriteTimeUtc = $when; CreationTimeUtc = $when }
    }
}

# The walk of one volume on one server, with the table of the files behind its Get-ChildItem.
function global:Get-HVOldWalk {
    param([string]$Server, $Ask)
    $world = $global:HVOldFiles
    $keys = @("$Server|$($Ask.Root)", "*|$($Ask.Root)")
    foreach ($key in $keys) { if ($world.Fails[$key]) { throw "$($world.Fails[$key])" } }
    $key = @($keys | Where-Object { $world.Files.ContainsKey($_) })[0]
    if (-not $key) { throw "test guard: $Server has no volume $($Ask.Root)" }
    $global:HVOldVolume = @{ Root = "$($Ask.Root)"; Rows = @($world.Files[$key]); Closed = @($world.Closed[$key]) }
    Set-Alias -Name Get-ChildItem -Value Get-HVOldItems -Scope Local
    return (& ([scriptblock]::Create("$script:DownFileWalk")) $Ask)
}

# What a server answers to a script of task 17.2. No other script may be sent to it.
function global:Get-HVOldAnswer {
    param([string]$Server, [string]$Text, [object[]]$Arguments)
    $world = $global:HVOldFiles; $name = ($Server -split '\.')[0]
    if (-not $world.Nodes.ContainsKey($name)) { throw "test guard: $Server was asked, and must not be" }
    if ($Text -eq "$script:DownFileWalk") {
        $world.Asked.Add("$name walk $($Arguments[0].Root)")
        return (Get-HVOldWalk -Server $name -Ask $Arguments[0])
    }
    $kind = @{ "$script:DownFileClusterRead" = 'cluster'; "$script:DownFileNodeRead" = 'node' }[$Text]
    if (-not $kind) { throw "test guard: a script that the stand-in does not know was sent to $Server" }
    $world.Asked.Add("$name $kind")
    if ($world.Fails["$name $kind"]) { throw "$($world.Fails["$name $kind"])" }
    if ($kind -eq 'cluster') { return $world.Cluster }
    return $world.Nodes[$name]
}

# The mocks of that world. Every other command is the stand-in of Install-HVMocks.
function global:Install-HVOldFilesMocks {
    Mock Get-DownRun { $global:HVOldFiles.Down }
    Mock Invoke-ChapterTwoOnServer { Get-HVOldAnswer -Server $Server -Text "$Script" -Arguments $Arguments }
}
