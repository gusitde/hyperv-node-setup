# The stand-in world of phase 5, part 8: the record of the moves (HyperV-Node.moves.json) as a file in the temp folder of the test.
# The product reads and writes a real file there. A test writes a record (a proof, entries, any text, a broken file) and blocks a
# part of the file work (Set-HVMoveRecordBlock). ASCII only.

# The path of the record: next to the other files of the test (Get-OutputPath of the product points there).
function global:Get-HVMoveRecordPath {
    return (Join-Path (Get-HVFolder) 'HyperV-Node.moves.json')
}

# One entry of the record as the product writes it (every field). -Group: @{ name; priority; preferred; antiAffinity; failoverThreshold;
# failoverPeriod; autoFailback } or $null. The cards come from the VM: MAC, switch it is on, dynamic or not.
function global:New-HVMoveEntry {
    param($Vm, [string]$Way = 'to this server', [string]$Result = 'moved', [string]$From = '', [string]$To = '', [string]$Folder = '',
        [string]$FromFolder = '', [string]$At = '2026-12-08 10:30', [string]$Live = '', $Group = $null, [string]$Net = '', [string]$Note = '',
        [string]$Care = '', [string]$CareWhy = '', $Clustered = $null, [int]$Seconds = 60)
    $cards = @($Vm.TestNics | ForEach-Object { [ordered]@{ name = "$($_.Name)"; mac = "$($_.MacAddress)"; was = "$($_.SwitchName)"
            now = "$($_.SwitchName)"; dynamic = [bool]$_.DynamicMacAddressEnabled; vlan = '' } })
    return [ordered]@{ at = $At; vm = "$($Vm.Name)"; id = "$($Vm.VMId)"; way = $Way; from = $From; to = $To; folder = $Folder
        fromFolder = $FromFolder; state = "$($Vm.State)"; startAction = "$($Vm.AutomaticStartAction)"; live = $Live; group = $Group
        cards = $cards; result = $Result; note = $Note; seconds = $Seconds; net = $Net; care = $Care; careWhy = $CareWhy; clustered = $Clustered }
}

# The cluster role facts of an entry (what Get-ClusterGroup showed before the role was removed).
function global:New-HVMoveGroupEntry {
    param([string]$Name, [int]$Priority = 2000, [string[]]$Preferred = @(), [string[]]$AntiAffinity = @(), [string]$Threshold = '1',
        [string]$Period = '6', [string]$Failback = 'Prevent')
    return [ordered]@{ name = $Name; priority = $Priority; preferred = @($Preferred); antiAffinity = @($AntiAffinity)
        failoverThreshold = $Threshold; failoverPeriod = $Period; autoFailback = $Failback }
}

# Writes a text into the record (any text, also one that is no JSON), as bytes of ASCII. Returns the path.
function global:Set-HVMoveRecord {
    param([string]$Text)
    $path = Get-HVMoveRecordPath
    [System.IO.File]::WriteAllText($path, $Text, [System.Text.Encoding]::ASCII)
    return $path
}

# The record of phase 5 with a proof, as the product would have written it. -Care: 'proven', 'skipped' or 'failed' (-CareWhy says why);
# -Clustered: @{ ids = @(...); error = '' } (Hyper-V's answer for the clustered test VM) or $null; -NoProof: a record without a proof;
# -Repair: @{ cluster; node; at } (repairUnsafe); -Moves: entries (New-HVMoveEntry); -Computer: the computer that wrote it.
function global:Set-HVMoveProof {
    param([string]$Cluster = 'AZL-OLD', [string]$Node = 'azl-n1.corp.example', [string]$At = '2026-12-08 10:00:00', [string]$Care = 'proven',
        [string]$CareWhy = '', $Clustered = $null, $Moves = @(), [string]$Computer = '', [switch]$NoProof, $Repair = $null)
    if (-not $Computer) { $Computer = "$env:COMPUTERNAME" }
    $proof = $null
    if (-not $NoProof) { $proof = [ordered]@{ cluster = $Cluster; node = $Node; at = $At; care = $Care; careWhy = $CareWhy; clustered = $Clustered } }
    $record = [ordered]@{ _note = 'test record'; _computer = $Computer; proof = $proof; repairUnsafe = $Repair; moves = @($Moves) }
    return (Set-HVMoveRecord -Text (ConvertTo-Json -InputObject $record -Depth 6))
}

# A record with one open entry (a move that was left half done): -Vm is the VM of the entry, -Way and -Result say how far it got. For
# the way 'to this server' the entry holds the role facts. From and To default to the node the VM is on now and this server (or
# the other way round for 'to the cluster').
function global:Set-HVMoveLeft {
    param($Vm, [string]$Way = 'to this server', [string]$Result = 'role removed', [string]$Cluster = 'AZL-OLD',
        [string]$Node = 'azl-n1.corp.example', [string]$Care = 'proven', [string]$Folder = '', [string]$FromFolder = '', $Group = $null)
    $here = "$env:COMPUTERNAME"
    $now = @(Get-HVMoveWhere -Id "$($Vm.VMId)" | Where-Object { $_.Where -ne 'host' } | ForEach-Object { $_.Where }) | Select-Object -First 1
    if ($now) { $Node = "$now" }
    $from = $(if ($Way -eq 'to this server') { $Node } else { $here }); $to = $(if ($Way -eq 'to this server') { $here } else { $Node })
    if ($Way -eq 'to this server' -and -not $Group) { $Group = New-HVMoveGroupEntry -Name "$($Vm.Name)" }
    $entry = New-HVMoveEntry -Vm $Vm -Way $Way -Result $Result -From $from -To $to -Folder $Folder -FromFolder $FromFolder -Group $Group
    return (Set-HVMoveProof -Cluster $Cluster -Node $Node -Care $Care -Moves @($entry))
}

# Takes a part of the file work of the record away, on the file system of the test:
#   write    the temp file <record>.tmp cannot be written (a folder stands in its place): nothing can be saved
#   replace  the temp file is written but the record cannot be replaced (a folder stands in the place of <record>.bak)
#   read     the record exists but cannot be read (no permission; Unix only, the record must be there already)
#   none     everything back
function global:Set-HVMoveRecordBlock {
    param([ValidateSet('write', 'replace', 'read', 'none')][string]$Part)
    $path = Get-HVMoveRecordPath
    foreach ($extra in "$path.tmp", "$path.bak") {
        if ([System.IO.Directory]::Exists($extra)) { [System.IO.Directory]::Delete($extra, $true) }
    }
    if ([System.IO.File]::Exists($path) -and -not $IsWindows) { [System.IO.File]::SetUnixFileMode($path, [System.IO.UnixFileMode]'UserRead, UserWrite') }
    if ($Part -eq 'write') { $null = [System.IO.Directory]::CreateDirectory("$path.tmp") }
    if ($Part -eq 'replace') { $null = [System.IO.Directory]::CreateDirectory("$path.bak") }
    if ($Part -eq 'read') {
        if (-not [System.IO.File]::Exists($path) -or $IsWindows) { throw 'the record must exist (and this block works on Unix only)' }
        [System.IO.File]::SetUnixFileMode($path, [System.IO.UnixFileMode]::None)
    }
}
