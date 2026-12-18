# Task 13.2 for real: the hardware. It reads, on the server that task 13.1 named, what a node of an Azure Local
# system must have before anything is installed: UEFI, Secure Boot on, a TPM 2.0 that is ready, and virtualization.
# Memory, processors and the network ports are shown as they are read: they are not judged here, Microsoft's own
# checker judges them in task 13.3. It changes nothing and asks nothing. A line that is not OK does not stop the
# step: the row of this task then reads GAPS. In this version what a port is cabled to is not read.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep13x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Facts = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-HardwareStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-HardwareStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-HardwareStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': task 13.1 of this run has not named the server.
function Get-HardwareStepLeftOut {
    param($Ctx)
    if ($Ctx.Server -and "$($Ctx.Server.Name)") { return '' }
    return 'task 13.1 has not named the server in this run: it says which server is read here'
}

# One judged line: OK with what was read, or MISSING with what was read and what sets it right.
function Get-HardwareLine {
    param([string]$Id, [string]$Text, [bool]$Ok, [string]$Good, [string]$Bad, [string]$Do)
    if ($Ok) { return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'OK' -Found $Good) }
    return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'MISSING' -Found $Bad -Do $Do)
}

# The four lines that are judged, from what the server reports. A server on which the hypervisor runs reports
# virtualization as off in its firmware, because the hypervisor holds it: the running hypervisor counts.
function Get-HardwareLines {
    param($Facts)
    $bios = 'in the BIOS of the server'
    $uefi = ("$($Facts.SecureBoot)" -ne 'no UEFI')
    $none = 'the firmware is not UEFI'
    Get-HardwareLine -Id 'H-1' -Text 'The server starts with UEFI' -Ok $uefi -Good 'the firmware is UEFI' -Bad $none -Do "Set the boot mode to UEFI $bios."
    $secure = ("$($Facts.SecureBoot)" -eq 'on')
    Get-HardwareLine -Id 'H-2' -Text 'Secure Boot is on' -Ok $secure -Good 'Secure Boot is on' -Bad 'Secure Boot is not on' -Do "Turn Secure Boot on $bios."
    $tpm = ([bool]$Facts.TpmPresent -and [bool]$Facts.TpmReady -and "$($Facts.TpmSpec)" -eq '2.0')
    $reads = "the TPM reads present: $([bool]$Facts.TpmPresent), ready: $([bool]$Facts.TpmReady), version: $($Facts.TpmSpec)"
    Get-HardwareLine -Id 'H-3' -Text 'A TPM 2.0 is there and ready' -Ok $tpm -Good 'a TPM 2.0 is there and ready' -Bad $reads -Do "Turn the TPM 2.0 on $bios."
    $on = ([bool]$Facts.Hypervisor -or [bool]$Facts.VirtualizationInFirmware)
    $off = 'virtualization is off in the firmware'
    Get-HardwareLine -Id 'H-4' -Text 'Virtualization is on' -Ok $on -Good 'virtualization is on' -Bad $off -Do "Turn virtualization on $bios."
}

# Memory, processors and the ports as rows: shown, not judged.
function Get-HardwareRows {
    param($Facts)
    $rows = @([pscustomobject]@{ Read = 'Memory'; Value = "$($Facts.MemoryGB) GB" },
        [pscustomobject]@{ Read = 'Processors'; Value = "$($Facts.Processors) x $($Facts.Processor)" })
    foreach ($port in @($Facts.Ports)) {
        $what = "$($port.Description)"
        if ($what.Length -gt 56) { $what = $what.Substring(0, 53) + '...' }
        $rows += [pscustomobject]@{ Read = "Port $($port.Name)"; Value = "$($port.Status), $($port.Speed), $what" }
    }
    return $rows
}

# The work of the task: the read, the lines that are judged, and the facts that are only shown.
function Invoke-HardwareStep {
    param($Ctx, $Step)
    $name = "$($Ctx.Server.Name)"
    Write-Line 'INFO' "The hardware of $name is read through a remote session."
    $Step.Data.Facts = Get-ChapterTwoServerHardware -Server $name
    $Step.Data.Lines = @(Get-HardwareLines -Facts $Step.Data.Facts)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Write-Table (Get-HardwareRows -Facts $Step.Data.Facts)
    Write-Line 'INFO' 'Memory, processors and ports are shown as read: Microsoft''s checker judges them in task 13.3.'
    $note = 'What the server is: how it starts, Secure Boot, its TPM and virtualization are judged; memory, processors and ports are shown as read.'
    Add-ServerReportPart -Ctx $Ctx -Key 'hardware' -Title 'Hardware' -Lines $Step.Data.Lines -Rows (Get-HardwareRows -Facts $Step.Data.Facts) -Note $note
}

# Reads the task back: every judged line is OK, or the task has gaps and says which lines.
function Test-HardwareStep {
    param($Step)
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $facts = $Step.Data.Facts
    $up = @($facts.Ports | Where-Object { "$($_.Status)" -eq 'Up' }).Count
    $good = "$(Get-ChapterTwoLinesText -Lines $lines); $($facts.MemoryGB) GB, $($facts.Processors) processor(s), $up of $(@($facts.Ports).Count) port(s) up"
    return (New-StepCheck -Ok $true -Good $good -Gaps:(@($lines | Where-Object { $_.Result -ne 'OK' }).Count -gt 0))
}
