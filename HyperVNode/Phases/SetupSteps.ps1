# Phase 1, the steps 1.1 to 1.4: what is done before Hyper-V runs. Each step says what it does and
# why, is asked, done by its function in Setup/Apply, and checked by reading the server again
# (Setup/Checks). $c is the state of the phase (New-SetupState); $c.Cfg holds the settings.

# Step 1.1: the ports get their short names.
function New-SetupStepPorts {
    param($State)
    $renames = @($State.Renames | ForEach-Object { "  '$($_.Current)' -> $($_.Target)" })
    $step = @{ Id = '1.1'; Name = 'Ports'; Needed = ($renames.Count -gt 0); Changes = 'server'; Command = 'Rename-NetAdapter, once per port'
        What = @('gives every physical network port a short name, in hardware order:') + $renames
        Why = 'the names then have no spaces and are the same on every server, so the ports of the switch are chosen by number.',
        'Addresses and VLANs do not change. The iDRAC USB card keeps its name.' }
    $step.Action = { param($c) Invoke-SetupStepPorts -Cfg $c.Cfg -State $c }
    $step.Check = { param($c) Test-SetupPorts -State $c }
    return (New-FlowStep @step)
}

# What step 1.2 does to the place for the VMs, in words: what is erased, what gets the drive letter.
function Get-SetupStorageNotes {
    param($Cfg, $Pick, $Target)
    $made = "as one NTFS volume $($Cfg.DriveLetter): '$($Cfg.VolumeLabel)' (GPT, 64 KB clusters)"
    if ($Pick) { return @("disk $($Pick.Row.Number) ($($Pick.Row.Name), $($Pick.Row.Size)) is ERASED and set up $made.") }
    if (-not $Target) { return @() }
    $size = Format-Size $Target.SizeBytes
    if ($Target.Kind -eq 'free') {
        return @("a new NTFS volume $($Cfg.DriveLetter): '$($Cfg.VolumeLabel)' is made in the $size of free space on $($Target.Disk).",
            'The other partitions of that disk stay as they are.')
    }
    if ($Target.Kind -eq 'disk') {
        return @("the RAW $($Target.Disk) is ERASED and set up $made.",
            'RAW means that Windows reads no partitions on it: make sure no other system uses it.')
    }
    return @("the volume $($Target.Key) on $($Target.Disk) gets the drive letter $($Cfg.DriveLetter):. Nothing on it is erased.",
        "No share, service, AD DS, SYSVOL, SQL Server, DHCP, WSUS, IIS, DFS Replication, search index, page file, crash dump or VM",
        "setting was found on $($Target.Key). What other programs keep there is not checked: change their paths to $($Cfg.DriveLetter):.")
}

# The commands behind step 1.2, for the place it works on.
function Get-SetupStorageCommand {
    param($Cfg, $Pick, $Target)
    $new = "New-Partition -UseMaximumSize -DriveLetter $($Cfg.DriveLetter); Format-Volume -FileSystem NTFS -AllocationUnitSize 65536"
    if ($Pick) { return "Initialize-Disk -Number $($Pick.Row.Number) -PartitionStyle GPT; $new" }
    if (-not $Target) { return '' }
    switch ($Target.Kind) {
        'free' { return "on disk $($Target.DiskNumber): $new" }
        'disk' { return "Initialize-Disk -Number $($Target.DiskNumber) -PartitionStyle GPT; $new" }
    }
    return "Set-Partition -DiskNumber $($Target.DiskNumber) -PartitionNumber $($Target.PartitionNumber) -NewDriveLetter $($Cfg.DriveLetter)"
}

# Step 1.2: the place for the VMs becomes the data volume. Erasing a disk needs the typed yes.
function New-SetupStepStorage {
    param($Cfg, $State)
    $erases = [bool]($State.Pick -or ($State.Target -and $State.Target.Kind -eq 'disk'))
    $step = @{ Id = '1.2'; Name = 'Storage'; Needed = [bool]($State.Target -or $State.Pick); Changes = 'server'; Typed = $erases
        What = @(Get-SetupStorageNotes -Cfg $Cfg -Pick $State.Pick -Target $State.Target)
        Why = 'the VMs get a volume of their own, never C:: their files stay together there, and a full volume cannot stop Windows.'
        Command = (Get-SetupStorageCommand -Cfg $Cfg -Pick $State.Pick -Target $State.Target) }
    if ($erases) { $step.Marks = @('ERASES A DISK'); $step.Ask = 'Erase that disk and make it the data volume?' }
    $step.Action = { param($c) Invoke-SetupStepStorage -Cfg $c.Cfg -State $c }
    $step.Check = { param($c) Test-SetupStorage -State $c }
    return (New-FlowStep @step)
}

# Step 1.3: the two inbound firewall rules.
function New-SetupStepFirewall {
    param($State)
    $rules = @($State.FwMissing | ForEach-Object { "  $($_.Name)  (TCP $($_.Port))" })
    $any = 'The rules allow their ports from any address in the Domain and Private profiles: the wizard does not know your networks.'
    $step = @{ Id = '1.3'; Name = 'Firewall'; Needed = ($rules.Count -gt 0); Changes = 'server'
        What = @('adds or turns on the inbound rule(s) of this wizard, for the Domain and Private profiles:') + $rules + @($any)
        Why = 'a move into this host connects to it on TCP 6600 (live migration) and TCP 445 (SMB, for the disks).'
        Command = 'New-NetFirewallRule -Direction Inbound -Protocol TCP -Action Allow (Enable-NetFirewallRule for a rule that exists)' }
    $step.Action = { param($c) Add-FirewallRules -Rules $c.FwMissing; Write-Line 'OK' '1.3 Firewall done' }
    $step.Check = { Test-SetupFirewall }
    return (New-FlowStep @step)
}

# What step 1.4 says, by the state of the role: to install, only its commands missing, or
# installed and waiting for the restart (then the step changes nothing and ends the phase there).
function Get-SetupRoleText {
    param([string]$Role)
    if ($Role -eq 'NoModule') {
        return @{ Changes = 'server'; Command = 'Install-WindowsFeature Hyper-V-PowerShell'
            What = 'adds the PowerShell commands of Hyper-V (the role itself is installed and running).'
            Why = 'the steps 1.5 to 1.8 are made with these commands. No restart is needed for them.' }
    }
    if ($Role -eq 'RestartPending') {
        return @{ Changes = ''; Command = ''
            What = 'the Hyper-V role is installed, but Windows has not restarted since: the phase ends here until it has.'
            Why = 'the hypervisor starts with Windows. The steps 1.5 to 1.10 need it running.' }
    }
    return @{ Changes = 'server'; Command = 'Install-WindowsFeature Hyper-V -IncludeManagementTools'; Marks = @('WINDOWS MUST RESTART')
        What = 'installs the Hyper-V role with its management tools. The phase ends after this step: Windows must restart.'
        Why = 'without the role this server can neither run nor receive VMs.' }
}

# Step 1.4: the Hyper-V role. It ends the phase when Windows must restart (exit code 10). With the
# setting RestartIfNeeded, Windows restarts by itself only after the pass that installed the role;
# when the role was installed earlier, the restart is asked with the typed yes.
function New-SetupStepRole {
    param($Cfg, $State)
    $step = Get-SetupRoleText -Role "$($State.Role)"
    $step.Id = '1.4'; $step.Name = 'Hyper-V role'; $step.Needed = ($State.Role -ne 'Running')
    if ($Cfg.RestartIfNeeded -and $State.Role -eq 'Available') {
        $step.What = @($step.What) + @('Windows then RESTARTS by itself 15 seconds after the results table, as the setting RestartIfNeeded says.')
    }
    if ($Cfg.RestartIfNeeded -and $State.Role -eq 'RestartPending') {
        $step.What = @($step.What) + @('After the results table you are asked whether Windows restarts now: only the typed word yes restarts it.')
    }
    $step.Action = { param($c) Invoke-SetupStepRole -State $c }
    $step.Check = { Test-SetupRole }
    return (New-FlowStep @step)
}
