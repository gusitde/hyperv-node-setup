# This host's side of the report: what is read from it, and how its own VMs look from the cluster.

# The letter of this host's data volume for the report: the one of the settings when a volume has
# it; else the drive where Hyper-V keeps its virtual disks, unless that is the Windows drive.
function Get-ReportDataLetter {
    param($Cfg, $VMHost)
    $letter = "$($Cfg.DriveLetter)"
    if (Get-Volume -DriveLetter $letter -ErrorAction SilentlyContinue) { return $letter }
    $path = "$($VMHost.VirtualHardDiskPath)"
    if ($path -notmatch '^([A-Za-z]):' -or "$($Matches[1]):" -ieq "$env:SystemDrive") { return $letter }
    $found = $Matches[1].ToUpperInvariant()
    Write-Line 'INFO' "No volume has the letter $($letter): of the settings: the scan takes $($found):, where Hyper-V keeps its virtual disks."
    return $found
}

# The data volume of this host as the report shows it. Says so when the volume is not there: the
# fit is then not judged.
function Get-ReportHostVolume {
    param([string]$Letter)
    $vol = Get-Volume -DriveLetter $Letter -ErrorAction SilentlyContinue
    $volume = [ordered]@{ letter = $Letter; label = ''; sizeGB = 0; freeGB = 0 }
    if ($vol) {
        $volume.label = "$($vol.FileSystemLabel)"
        $volume.sizeGB = [math]::Round([double]$vol.Size / 1GB, 1)
        $volume.freeGB = [math]::Round([double]$vol.SizeRemaining / 1GB, 1)
    }
    else { Write-Line 'WARN' "The data volume $($Letter): was not found: the disk of this host cannot be judged." }
    return $volume
}

# What a move INTO this host needs of it: live migration on, the networks it listens on, and the
# two inbound ports open in the firewall.
function Get-HostInboundFacts {
    param($Cfg, $VMHost)
    return [ordered]@{
        migrationOn = [bool]$VMHost.VirtualMachineMigrationEnabled; anyNetwork = [bool]$VMHost.UseAnyNetworkForMigration
        networks = @(Get-VMMigrationNetwork -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Subnet)" })
        port6600 = "$(Test-InboundPortOpen -Port 6600 -Cfg $Cfg)"; port445 = "$(Test-InboundPortOpen -Port 445 -Cfg $Cfg)"
    }
}

# Reads this host for the report: its hardware, its Hyper-V settings, its data volume and its own VMs.
# Returns @{ Name; Cap; VMHost; Versions; Switches; Volume; Inbound; Rows }.
function Read-ReportHost {
    param($Cfg)
    $side = @{ Name = "$env:COMPUTERNAME".ToUpperInvariant() }
    Write-Line 'INFO' "Reading this host ($($side.Name)) ..."
    $side.Cap = Get-ComputerCapacity
    $side.VMHost = Get-VMHost
    $side.Versions = @(Get-VMHostSupportedVersion | ForEach-Object { "$($_.Version)" })
    $side.Switches = @(Get-VMSwitch -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)" })
    $side.Volume = Get-ReportHostVolume -Letter (Get-ReportDataLetter -Cfg $Cfg -VMHost $side.VMHost)
    $side.Inbound = Get-HostInboundFacts -Cfg $Cfg -VMHost $side.VMHost
    $side.Rows = @(Get-VMRows -Side 'host' -Label $side.Name)
    return $side
}

# Marks this host's own VMs against the cluster (the other direction), as a note only: a version
# or a switch that not every scanned node has. Without a scanned node the note is a dash.
function Set-ReportHostNotes {
    param($HostRows, $Nodes)
    $nodeVersions = $null; $nodeSwitches = $null
    foreach ($n in @($Nodes | Where-Object { $_.scanned -and @($_.versions).Count -gt 0 })) {
        if ($null -eq $nodeVersions) { $nodeVersions = @($n.versions); $nodeSwitches = @($n.switches) }
        else {
            $nodeVersions = @($nodeVersions | Where-Object { @($n.versions) -contains $_ })
            $nodeSwitches = @($nodeSwitches | Where-Object { @($n.switches) -contains $_ })
        }
    }
    foreach ($r in $HostRows) {
        if ($null -eq $nodeVersions) { $r.otherSide = '-'; continue }
        $notes = @()
        if (@($nodeVersions) -notcontains "$($r.version)") { $notes += "version $($r.version) does not run on every node" }
        foreach ($s in @("$($r.switches)" -split '; ' | Where-Object { $_ })) {
            if (@($nodeSwitches) -notcontains $s) { $notes += "no switch '$s' on every node" }
        }
        if ($notes.Count -eq 0) { $r.otherSide = 'ok' } else { $r.otherSide = ($notes -join '; ') }
    }
}
