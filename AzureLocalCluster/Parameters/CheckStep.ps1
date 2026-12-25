# Task 9.3 for real: check the values. It reads every parameter of the new cluster against what is there today:
# each value through its rule once more; the names in Active Directory and in DNS; the addresses on the network and
# in DNS; the unit and the deployment account in Active Directory; the names of the vault and of the witness in
# Azure; the install image on this server. It changes nothing and asks nothing. A line that is not OK does not stop
# the step: the row of this task then reads GAPS. The service tags are not read here: task 13.1 reads the tag of a
# server from its BIOS, through a remote session to its Windows.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep9x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-CheckStepLeftOut }
    $step.Action = { param($c, $s) Invoke-CheckStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-CheckStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': the cluster of the parameters is formed, the commands for Active Directory
# are not on this server, or task 9.2 has not written the parameters yet. The names and addresses of a cluster that is
# formed are taken by itself: this task would advise to choose others.
function Get-CheckStepLeftOut {
    $file = Read-ChapterTwoParameters
    $name = "$($file.cluster.name)"
    if ($name -and "$($file.formed.cluster)" -eq $name) {
        return "$name is formed: its names and its addresses are taken by itself. Task 18.2 checks a server that joins it"
    }
    $tool = @(Get-ChapterTwoToolState | Where-Object { $_.Tool.Name -eq 'RSAT-AD-PowerShell' -and $_.State -ne 'there' })
    if ($tool.Count -gt 0) { return 'a tool for it is not on this server (RSAT-AD-PowerShell): task 7.1 installs it' }
    if ($name) { return '' }
    return 'task 9.2 has not written the parameters of the new cluster yet: they are what this task reads'
}

# The work of the task: the lines, shown. The tasks after it find them with the task.
function Invoke-CheckStep {
    param($Ctx, $Step)
    $file = Read-ChapterTwoParameters
    Write-Line 'INFO' "The parameters of $($file.cluster.name) are read against Active Directory, DNS, the network and Azure."
    $Step.Data.Lines = @(Get-CheckLines -File $file)
    $Ctx.Checked = $Step.Data.Lines
    Write-ChapterTwoLines -Lines $Step.Data.Lines
}

# Reads the task back: every line is OK, or the task has gaps and says which lines.
function Test-CheckStep {
    param($Step)
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good (Get-ChapterTwoLinesText -Lines $lines) -Gaps:($open -gt 0))
}
