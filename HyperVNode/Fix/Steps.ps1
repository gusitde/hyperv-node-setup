# Entry 12, "Fix issues": one step per VM and helper. Each step says what it does, why, its risk
# (what stops, what cannot be taken back, whether the VM restarts) and the command behind it, asks,
# does it on the node that holds the VM (from this server), and reads the result back. A step that stops a running VM
# or deletes something asks for the typed word yes.

# What every helper step has in common.
function New-FixStepBase {
    param([string]$Id, $Row, [string]$What)
    return @{ Id = $Id; Name = "$What`: $($Row.Name)"; Changes = 'clustervm'; OnNo = 'skip'; OnFail = 'continue'; Again = $true; Data = $Row }
}

# 12.1 and 12.2: processor compatibility on, in the mode for moves to other servers.
function New-FixCompatStep {
    param([string]$Id, $Row)
    $step = New-FixStepBase -Id $Id -Row $Row -What 'Processor compatibility'
    $running = ("$($Row.State)" -eq 'Running')
    $step.What = @("turns processor compatibility on for the VM $($Row.Name) on $($Row.Node), in the mode for moves to other servers",
        '(MinimumFeatureSet, where the node has modes). Nothing else on the VM changes.')
    $step.Why = @('a VM moves while it runs only between servers whose processors it can use. With processor compatibility on, the VM uses',
        'only the features that every server of the same processor maker has. A move by copy shuts the VM down anyway and does not need it.')
    $step.Risk = @('The setting cannot change while the VM runs.')
    if ($running) {
        $step.Risk += 'THIS VM IS RUNNING: it is shut down by its own shut-down, changed, and started again. Its guest is down for some minutes.'
        $step.Risk += 'A guest that does not shut down fails the step: the VM is then started again as it was, and nothing is changed.'
        $step.Typed = $true
        $step.Marks = @('THE VM RESTARTS')
    }
    else { $step.Risk += "This VM is $($Row.State): it is not started and not stopped." }
    $step.Risk += 'Afterwards the guest sees fewer processor features: software that uses the newest instructions can run slower.'
    $step.Command = 'Stop-VM -Force; Set-VMProcessor -CompatibilityForMigrationEnabled $true -CompatibilityForMigrationMode MinimumFeatureSet; Start-VM'
    $step.Ask = "Turn processor compatibility on for $($Row.Name)?"
    $step.Action = { param($c, $s) $c.Said = "$(Invoke-FixOnNode -Fqdn $s.Data.Fqdn -Do $script:FixCompatDo -Arguments @($s.Data.Id))" }
    $step.Check = { param($c, $s) Test-FixCompat -Said $c.Said -Row $s.Data }
    return (New-FlowStep @step)
}

# Reads 12.1 and 12.2 back: compatibility is on, not in the cluster's own mode, and the VM is in the state it was in.
function Test-FixCompat {
    param([string]$Said, $Row)
    $f = @("$Said" -split '\|')
    $ok = ($f.Count -eq 3 -and $f[0] -eq 'True' -and $f[1] -ne 'CommonClusterFeatureSet' -and $f[2] -eq "$($Row.State)")
    $mode = "$($f[1])"
    if (-not $mode) { $mode = 'no modes on this node' }
    $text = "$($Row.Name): processor compatibility $(if ($f[0] -eq 'True') { 'on' } else { 'NOT on' }) ($mode), the VM is $($f[2])"
    return (New-StepCheck -Ok $ok -Good $text -Bad $text)
}

# 12.3: the attached ISO is taken out.
function New-FixIsoStep {
    param([string]$Id, $Row)
    $step = New-FixStepBase -Id $Id -Row $Row -What 'Eject the ISO'
    $step.What = @("takes the $($Row.Iso) attached ISO file(s) out of the drive(s) of the VM $($Row.Name) on $($Row.Node).",
        'The drive stays, and the ISO file itself is not touched.')
    $step.Why = @('an attached ISO stops a move unless the other server reaches the same path.')
    $step.Risk = @('No restart: the VM keeps running.', 'The guest loses the disc at once: a setup or a program that runs from it stops.')
    $step.Command = 'Get-VMDvdDrive | Set-VMDvdDrive -Path $null'
    $step.Ask = "Take the ISO out of $($Row.Name)?"
    $step.Action = { param($c, $s) $c.Said = "$(Invoke-FixOnNode -Fqdn $s.Data.Fqdn -Do $script:FixIsoDo -Arguments @($s.Data.Id))" }
    $step.Check = { param($c, $s) Test-FixIso -Ctx $c -Row $s.Data }
    return (New-FlowStep @step)
}

# Reads 12.3 back: no ISO is attached any more. The drives are read until they are empty, for at
# most the seconds of the setting SettleSeconds: Hyper-V lets go of the media a moment after the
# command returns (seen on real machines: still shown right after it, gone seconds later).
function Test-FixIso {
    param($Ctx, $Row)
    $left = "$($Ctx.Said)"
    if ($left -ne '0') {
        $wait = @{ Read = { "$(Invoke-FixOnNode -Fqdn $Row.Fqdn -Do $script:FixIsoLeftDo -Arguments @($Row.Id))" }; Done = { param($l) "$($l[0])" -eq '0' }
            Seconds = [int]$Ctx.Cfg.SettleSeconds; PollSeconds = [int]$Ctx.Cfg.PollSeconds }
        $left = "$(@(Wait-ForValue @wait)[0])"
    }
    return (New-StepCheck -Ok ($left -eq '0') -Good "$($Row.Name): no ISO is attached" -Bad "$($Row.Name): $left ISO file(s) still attached")
}

# 12.4: the checkpoints that a person made are deleted, and Hyper-V merges them.
function New-FixCheckpointStep {
    param([string]$Id, $Row)
    $step = New-FixStepBase -Id $Id -Row $Row -What 'Delete the checkpoints'
    $step.What = @("deletes the $($Row.Checkpoints) checkpoint(s) of the VM $($Row.Name) on $($Row.Node) that a person made.",
        'Hyper-V then merges their files into the disks by itself, while the VM keeps running.')
    if ([int]$Row.OtherCheckpoints -gt 0) {
        $step.What += "$($Row.OtherCheckpoints) checkpoint(s) of a backup or of Hyper-V Replica are left alone: what made them removes them."
    }
    $step.Why = @('checkpoints move with the VM and make a move longer, and a VM on a checkpoint cannot change some of its settings.')
    $step.Risk = @('IT CANNOT BE TAKEN BACK: the states that the checkpoints hold are gone. The VM keeps the state it has now.',
        'The merge needs free room on the volume of the disks and loads the storage while it runs. No restart.',
        'Check first that no backup and nobody still needs a checkpoint.')
    $step.Typed = $true
    $step.Command = 'Get-VMSnapshot | Where-Object SnapshotType -eq Standard | Remove-VMSnapshot'
    $step.Ask = "Delete the checkpoint(s) of $($Row.Name)?"
    $step.Action = { param($c, $s) $c.Said = "$(Invoke-FixOnNode -Fqdn $s.Data.Fqdn -Do $script:FixCheckpointDo -Arguments @($s.Data.Id))" }
    $step.Check = { param($c, $s) Test-FixCheckpoint -Said $c.Said -Row $s.Data }
    return (New-FlowStep @step)
}

# Reads 12.4 back: no checkpoint of a person is left.
function Test-FixCheckpoint {
    param([string]$Said, $Row)
    $f = @("$Said" -split '\|')
    $text = "$($Row.Name): $($f[0]) checkpoint(s) of a person left, $($f[1]) other(s) left alone; Hyper-V merges the files now"
    return (New-StepCheck -Ok ($f.Count -eq 2 -and $f[0] -eq '0') -Good $text -Bad $text)
}

# The step of one helper for one VM.
function New-FixStep {
    param([string]$Id, $Row)
    $key = "$($script:FixKinds[$Id].Key)"
    if ($key -eq 'iso') { return (New-FixIsoStep -Id $Id -Row $Row) }
    if ($key -eq 'checkpoint') { return (New-FixCheckpointStep -Id $Id -Row $Row) }
    return (New-FixCompatStep -Id $Id -Row $Row)
}
