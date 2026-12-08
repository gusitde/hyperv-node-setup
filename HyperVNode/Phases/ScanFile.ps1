# The saved scan: phase 3 writes it, phase 4 makes the report from it. So the report can be made
# again at any time without reading the cluster again.

function Get-ScanFilePath {
    return (Get-OutputPath -Name 'HyperV-Node.scan.json')
}

# Puts a value read from JSON into $Into[$Key] ($Into: an ordered table and a name, or a list and
# an index): an object becomes an ordered table with its values treated the same way, a list stays
# a list, the VM rows (objects with a "side") stay objects, as the scan made them.
# Nothing is handed back through the pipeline, and that is the point: Windows PowerShell 5.1 wraps a
# list that a function returns as one object, and ConvertTo-Json there writes a wrapped list as
# {"value":[...],"Count":n}, which the report page cannot read.
function Set-RecordValue {
    param($Into, $Key, $Value)
    if ($Value -is [System.Array]) {
        $list = [object[]]::new($Value.Count)
        for ($i = 0; $i -lt $Value.Count; $i++) { Set-RecordValue -Into $list -Key $i -Value $Value[$i] }
        $Into[$Key] = $list
        return
    }
    $isRecord = ($Value -is [System.Management.Automation.PSCustomObject] -and $null -eq $Value.PSObject.Properties['side'])
    if (-not $isRecord) { $Into[$Key] = $Value; return }
    $table = [ordered]@{}
    foreach ($p in $Value.PSObject.Properties) { Set-RecordValue -Into $table -Key "$($p.Name)" -Value $p.Value }
    $Into[$Key] = $table
}

# A record read from JSON (one object) as an ordered table again, with the records and lists inside it.
function ConvertTo-Record {
    param($Value)
    $holder = @{}
    Set-RecordValue -Into $holder -Key 'record' -Value $Value
    return $holder['record']
}

# What a scan holds, as one object: who scanned what and when, this host's side, the cluster's
# side and the path between them.
function New-ScanRecord {
    param($HostSide, $Scan, $Path)
    return [ordered]@{
        meta = [ordered]@{ script = $script:ScriptVersion; scannedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm'); account = (Get-CurrentAccount)
            accountBlock = "$(Get-AccountDelegationBlock)" }
        host = [ordered]@{
            name = $HostSide.Name; versions = @($HostSide.Versions); switches = @($HostSide.Switches)
            volume = $HostSide.Volume; cap = $HostSide.Cap; inbound = $HostSide.Inbound; vms = @($HostSide.Rows)
        }
        cluster = $Scan.Cluster; nodes = @($Scan.Nodes); volumes = @($Scan.Volumes); vms = @($Scan.Rows)
        path = $Path
    }
}

# Writes the scan next to the script. Returns its path, or '' when it could not be written.
function Save-ScanFile {
    param($Record)
    $path = Get-ScanFilePath
    try {
        ConvertTo-Json -InputObject $Record -Depth 8 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
        return $path
    }
    catch {
        Write-Line 'FAIL' "The scan could not be saved in $path ($(("$($_.Exception.Message)" -split "`r?`n")[0]))."
        return ''
    }
}

# Reads the saved scan. Returns @{ Error; Meta; HostSide; Scan; Path } in the shapes the sizing
# works with. Error says why there is no usable scan.
function Read-ScanFile {
    $path = Get-ScanFilePath
    $out = @{ Error = ''; File = $path }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $out.Error = 'there is no saved scan yet: choose phase 3 first'; return $out }
    try { $r = ConvertTo-Record -Value (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json) }
    catch { $out.Error = "the saved scan $path cannot be read: choose phase 3 again"; return $out }
    if (-not ($r.meta -and $r.host -and $r.path)) { $out.Error = "the saved scan $path is not complete: choose phase 3 again"; return $out }
    $out.Meta = $r.meta
    $out.Path = $r.path
    $out.HostSide = @{
        Name = $r.host.name; Versions = @($r.host.versions); Switches = @($r.host.switches); Volume = $r.host.volume
        Cap = $r.host.cap; Inbound = $r.host.inbound; Rows = @($r.host.vms)
    }
    $out.Scan = @{ Code = 0; Cluster = $r.cluster; Nodes = @($r.nodes); Volumes = @($r.volumes); Rows = @($r.vms) }
    return $out
}
