# Phase 1, the checks: after a step the server is read again, and the result must be there.
# Each returns @{ Ok; Text } (New-StepCheck); a check that is not Ok fails its step.

function Test-SetupPorts {
    param($State)
    $names = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)" })
    $want = @($State.Ports | ForEach-Object { "$($_.Target)" })
    $gone = @($want | Where-Object { $names -notcontains $_ })
    return (New-StepCheck -Ok ($gone.Count -eq 0) -Good "the ports are named $($want -join ', ')" -Bad "no port is named $($gone -join ', ')")
}

function Test-SetupStorage {
    param($State)
    $volume = Get-DataVolumeState -Cfg $State.Cfg
    $bad = "no usable volume has the letter $($State.Cfg.DriveLetter): $($volume.Detail)"
    return (New-StepCheck -Ok ($volume.State -eq 'ready') -Good "the data volume is there: $($volume.Detail)" -Bad $bad)
}

function Test-SetupFirewall {
    $left = @(Get-MissingFirewallRules | ForEach-Object { $_.Name })
    $good = 'both inbound rules are there and on (TCP 6600 and TCP 445)'
    return (New-StepCheck -Ok ($left.Count -eq 0) -Good $good -Bad "not there or off: $($left -join ', ')")
}

# Reads step 1.4 back. A role that runs is a result only when the commands of Hyper-V load in this PowerShell window
# (the module is imported and Get-VMHost is found: Prereq/Show.ps1); when they do not, the result says what is needed.
function Test-SetupRole {
    $role = Get-HyperVRoleState
    $good = 'the Hyper-V role is installed and running, and its commands load in this PowerShell window'
    if ($role -eq 'RestartPending') { return (New-StepCheck -Ok $true -Good 'the Hyper-V role is installed; it runs after Windows has restarted' -Bad '') }
    $bad = "the state of the Hyper-V role is $role"
    if ($role -notin @('Running', 'NoModule')) { return (New-StepCheck -Ok $false -Good $good -Bad $bad) }
    $load = Test-PrereqLoads -Module 'Hyper-V' -Probe 'Get-VMHost'
    if (-not $load.Ok) { $bad = "$($load.Why), then choose phase 1 again" }
    return (New-StepCheck -Ok ($role -eq 'Running' -and $load.Ok) -Good $good -Bad $bad)
}

function Test-SetupHost {
    param($State)
    $left = @(Get-HostChanges -Cfg $State.Cfg -VMHost (Get-VMHost) -Networks @(Get-VMMigrationNetwork))
    $good = "Hyper-V's folders are in $($State.Cfg.Root); live migration is on, with Kerberos sign-in over SMB"
    return (New-StepCheck -Ok ($left.Count -eq 0) -Good $good -Bad "still to set: $($left -join '; ')")
}

# The switch is there as External, on ports of this server, and no driver of them still tags a VLAN
# (the switch carries the VLANs now).
function Test-SetupSwitch {
    param($State)
    $name = "$($State.Cfg.SwitchName)"
    $state = Get-SwitchState $State.Cfg
    if ($state -ne 'ready') { return (New-StepCheck -Ok $false -Bad "the switch '$name' is $state") }
    $bound = @(Get-PortPlan | Where-Object { $_.Bound -eq $name })
    if ($bound.Count -eq 0) { return (New-StepCheck -Ok $false -Bad "no port of this server is bound to the switch '$name'") }
    $tagged = @($bound | Where-Object { [int]$_.Vlan -gt 0 } | ForEach-Object { $_.Current })
    $good = "'$name' is an External switch on $(@($bound | ForEach-Object { $_.Current }) -join ' and '); no driver VLAN is left on its port(s)"
    return (New-StepCheck -Ok ($tagged.Count -eq 0) -Good $good -Bad "a VLAN is still set in the driver of $($tagged -join ', ')")
}

function Test-SetupIso {
    param($State)
    $size = Get-FileSize -Path "$($State.Iso)"
    $good = "the ISO is on the data volume: $($State.Iso) ($(Format-Number ($size / 1GB) 1) GB)"
    return (New-StepCheck -Ok ($size -gt 0) -Good $good -Bad "the ISO is not in $($State.Cfg.IsoDir)")
}

function Test-SetupVM {
    param($State)
    $cfg = $State.Cfg
    $vm = Get-VM -Name $cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $vm) { return (New-StepCheck -Ok $false -Bad "there is no VM named $($cfg.VMName)") }
    $ok = ([int]$vm.Generation -eq 2 -and "$($vm.Version)" -eq "$($cfg.TargetVersion)")
    $facts = "Generation $($vm.Generation), configuration version $($vm.Version), state $($vm.State)"
    return (New-StepCheck -Ok $ok -Good "$($cfg.VMName) is there: $facts" -Bad "$($cfg.VMName) is there, but not as planned: $facts")
}

# Step 1.10 reads the readiness list. A FAIL in it does not fail the step: right after the setup the
# ISO is still in the VM, and the cluster is linked in phase 2.
function Test-SetupReady {
    param($State)
    $rows = @($State.Ready)
    $count = { param($what) @($rows | Where-Object { $_.Result -eq $what }).Count }
    $text = "$($rows.Count) checks read: $(& $count 'PASS') PASS, $(& $count 'WARN') WARN, $(& $count 'FAIL') FAIL"
    return (New-StepCheck -Ok ($rows.Count -gt 0) -Good $text -Bad 'the readiness checks could not be read')
}
