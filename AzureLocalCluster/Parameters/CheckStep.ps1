# Step 22.3 for real: check the values. It reads every parameter of the new cluster against what is there today:
# each value through its rule once more; the names in Active Directory and in DNS; the addresses on the network and
# in DNS; the unit and the deployment account in Active Directory; the names of the vault and of the witness in
# Azure; the install image on this server. It changes nothing and asks nothing. A line that is not OK does not stop
# the entry: the row of this step then reads GAPS. In this version the service tags are not read from the iDRACs
# here: entry 26 reads the tag of a server when it signs in to its iDRAC.

# The step, from its texts in the data file.
function New-ChapterTwoRealStep22x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-CheckStepLeftOut }
    $step.Action = { param($c, $s) Invoke-CheckStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-CheckStep -Step $s }
    return (New-FlowStep @step)
}

# Why the step is left out this time, or '': the commands for Active Directory are not on this server, or step 22.2
# has not written the parameters yet.
function Get-CheckStepLeftOut {
    $tool = @(Get-ChapterTwoToolState | Where-Object { $_.Tool.Name -eq 'RSAT-AD-PowerShell' -and $_.State -ne 'there' })
    if ($tool.Count -gt 0) { return 'a tool for it is not on this server (RSAT-AD-PowerShell): step 20.1 installs it' }
    if ("$((Read-ChapterTwoParameters).cluster.name)") { return '' }
    return 'step 22.2 has not written the parameters of the new cluster yet: they are what this step reads'
}

# The work of the step: the lines, shown. The steps after it find them with the step.
function Invoke-CheckStep {
    param($Ctx, $Step)
    $file = Read-ChapterTwoParameters
    Write-Line 'INFO' "The parameters of $($file.cluster.name) are read against Active Directory, DNS, the network and Azure."
    $Step.Data.Lines = @(Get-CheckLines -File $file)
    $Ctx.Checked = $Step.Data.Lines
    Write-ChapterTwoLines -Lines $Step.Data.Lines
}

# Reads the step back: every line is OK, or the step has gaps and says which lines.
function Test-CheckStep {
    param($Step)
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good (Get-ChapterTwoLinesText -Lines $lines) -Gaps:($open -gt 0))
}
