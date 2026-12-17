# Task 14.2 for real: the settings of the server, read through its iDRAC. What a node needs in the server's own
# settings (UEFI, Secure Boot, a TPM 2.0 that is on, virtualization), and the drive that the system is installed on:
# the mirror of the boot card (Idrac/Boot.ps1). The iDRAC answers also when the server has no system, so this is
# the read that holds for a server that was erased. It also reads the firmware of every part and keeps it in a
# file next to the script (Idrac/Firmware.ps1). In this version the task reads and judges, and sets nothing on the
# server: a line that is not OK says where it is set. A read that fails is NOT CHECKED with the reason, never OK.

$script:SettingsTexts = [ordered]@{ 'B-1' = 'The server starts in UEFI mode'
    'B-2' = 'Secure Boot is on'
    'B-3' = 'The TPM is of version 2.0, and on'
    'B-4' = 'Virtualization is on'
    'B-5' = 'The server has one boot card (BOSS), with two healthy drives'
    'B-6' = 'The system drive is a mirror (RAID 1) of both drives of the card, and whole'
    'B-7' = 'The firmware of every part of the server is read, and kept'
    'B-8' = 'The servers that start the cluster together carry the same firmware on the same parts' }

# The task, from its texts in the data file.
function New-ChapterTwoRealStep14x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-SettingsStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-SettingsStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or '': it reads through the sign-in of task 14.1 of this run.
function Get-SettingsStepLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Idrac -and $Ctx.Idrac.Session) { return '' }
    return 'task 14.1 has not signed in to the iDRAC in this run: this task reads through that sign-in'
}

# One line with its result.
function Get-SettingsLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:SettingsTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# One setting of the BIOS against the value that a node needs. $Label: the setting in words; $Where: where it is
# set. A setting that the iDRAC does not name for this server is NOT CHECKED.
function Get-SettingsBiosLine {
    param([string]$Id, $Bios, [string]$Name, [string]$Want, [string]$Label, [string]$Where)
    $unnamed = @{ Result = 'NOT CHECKED'; Found = "the iDRAC names no setting $Name for this server" }
    if (-not $Bios -or -not $Bios.PSObject.Properties[$Name]) { return (Get-SettingsLine -Id $Id @unnamed -Do 'Read it in System Setup.') }
    $now = "$($Bios.$Name)"
    if ($now -eq $Want) { return (Get-SettingsLine -Id $Id -Result 'OK' -Found "$Label is $now") }
    return (Get-SettingsLine -Id $Id -Result 'MISSING' -Found "$Label is $now" -Do "Set it to $Want in System Setup ($Where).")
}

# B-3: the TPM. The BIOS names its kind (TpmInfo, as in "Type: 2.0-NTC") and whether it is on (TpmSecurity). A TPM
# that is on, of a kind that the iDRAC does not name, is NOT CHECKED: the line asks for version 2.0, and that was
# not read.
function Get-SettingsTpmLine {
    param($Bios)
    $unnamed = @{ Result = 'NOT CHECKED'; Found = 'the iDRAC names no TPM setting for this server' }
    if (-not $Bios -or -not $Bios.PSObject.Properties['TpmSecurity']) { return (Get-SettingsLine -Id 'B-3' @unnamed -Do 'Read it in System Setup.') }
    $kind = "$($Bios.TpmInfo)".Trim()
    $old = @{ Result = 'MISSING'; Found = "the TPM is not of version 2.0 ($kind)" }
    if ($kind -and $kind -notmatch '2\.0') { return (Get-SettingsLine -Id 'B-3' @old -Do 'Azure Local needs a TPM 2.0 module in the server.') }
    $off = @{ Result = 'MISSING'; Found = "the TPM is switched off (TpmSecurity is $($Bios.TpmSecurity))" }
    $where = 'Switch it on in System Setup (System BIOS, System Security, TPM Security).'
    if ("$($Bios.TpmSecurity)" -notmatch '\AOn') { return (Get-SettingsLine -Id 'B-3' @off -Do $where) }
    $unknown = @{ Result = 'NOT CHECKED'; Found = 'the TPM is on, and the iDRAC does not name its version (TpmInfo is empty)' }
    if (-not $kind) { return (Get-SettingsLine -Id 'B-3' @unknown -Do 'Read it in System Setup (System BIOS, System Security): it must be a TPM 2.0.') }
    return (Get-SettingsLine -Id 'B-3' -Result 'OK' -Found "the TPM is on ($kind)")
}

# The four lines of the BIOS.
function Get-SettingsBiosLines {
    param($Bios)
    Get-SettingsBiosLine -Id 'B-1' -Bios $Bios -Name 'BootMode' -Want 'Uefi' -Label 'the boot mode' -Where 'System BIOS, Boot Settings'
    Get-SettingsBiosLine -Id 'B-2' -Bios $Bios -Name 'SecureBoot' -Want 'Enabled' -Label 'Secure Boot' -Where 'System BIOS, System Security'
    Get-SettingsTpmLine -Bios $Bios
    $virtual = @{ Name = 'ProcVirtualization'; Want = 'Enabled'; Label = 'Virtualization Technology'; Where = 'System BIOS, Processor Settings' }
    Get-SettingsBiosLine -Id 'B-4' -Bios $Bios @virtual
}

# Every line of the task. The BIOS and the boot card are two reads: one that fails leaves the other standing.
function Get-SettingsLines {
    param($Session)
    try { $lines = @(Get-SettingsBiosLines -Bios (Get-IdracJson -Session $Session -Path "$($Session.SystemPath)/Bios").Attributes) }
    catch { $lines = @(foreach ($id in 'B-1', 'B-2', 'B-3', 'B-4') { New-ChapterTwoLineUnread -Id $id -Text $script:SettingsTexts[$id] -Problem $_ }) }
    try {
        $cards = @(Get-ChapterTwoBootCards -Session $Session)
        $lines += @((Get-BootCardLine -Cards $cards), (Get-BootMirrorLine -Cards $cards))
    }
    catch { $lines += @(foreach ($id in 'B-5', 'B-6') { New-ChapterTwoLineUnread -Id $id -Text $script:SettingsTexts[$id] -Problem $_ }) }
    return $lines
}

# The work of the task: the lines, shown.
function Invoke-SettingsStep {
    param($Ctx, $Step)
    Write-Line 'INFO' "The settings of $($Ctx.Idrac.Plan.name) are read through its iDRAC. In this version nothing is set."
    $lines = @(Get-SettingsLines -Session $Ctx.Idrac.Session)
    $Step.Data.Lines = $lines + @(Get-FirmwareLines -Idrac $Ctx.Idrac -File (Read-ChapterTwoParameters))
    Write-ChapterTwoLines -Lines $Step.Data.Lines
}
