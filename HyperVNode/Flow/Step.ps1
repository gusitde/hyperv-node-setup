# One step of a phase, and how its head is shown.

$script:ChangeMarks = @{ server = 'CHANGES THIS SERVER'; directory = 'CHANGES ACTIVE DIRECTORY'; files = 'WRITES TEST FILES'
    vm = 'CHANGES THE TEST VM'; cluster = 'CHANGES THE CLUSTER'; move = 'MOVES A VM'; clustervm = 'CHANGES A VM OF THE CLUSTER' }

# A step knows what it is, whether it is needed, how to do its work and how to check its result.
#   Id, Name    1.6, Switch
#   Needed      $false when the server is already as the step would leave it
#   Changes     what it changes: '' (it only reads), server, directory, files, vm, cluster or move
#   Marks       further warnings for the head line, for example WINDOWS MUST RESTART
#   What, Why   the explanation shown before the question
#   Risk        what the step can cost: a restart, something that cannot be taken back (shown after Why)
#   Command     the command behind the step, shown for the record
#   Ask         the question before the change; Typed: the answer must be the typed word yes
#   OnNo        after a no: stop (the phase ends there) or skip (the next step goes on)
#   OnFail      when it fails: stop (the phase ends there) or continue (an extra the phase can do without)
#   Data        anything the step's own action and check need
#   Ready       { param($Ctx, $Step) } for a step that depends on what earlier steps of the same run
#               read: it runs when the step comes up, may complete the step's text, and returns ''
#               or the reason why the step is left out this time (it is then not asked and not done)
#   Action      { param($Ctx, $Step) } does the work; it throws when it fails
#   Check       { param($Ctx, $Step) } reads the result back; returns @{ Ok; Text } (New-StepCheck)
#   Again       the action can be repeated as it is: after a failure the step can be tried again in place
#               (Test-FlowStepAgain). A step that only reads always can.
#   Applies     $false for a step that does not apply this time (step I.2 for a VM without a cluster role):
#               it is not run, not shown in the results table and not counted. Needed $false is a step
#               whose result is there already: it is shown DONE.
function New-FlowStep {
    param([string]$Id, [string]$Name, [bool]$Needed = $true, [bool]$Applies = $true, [string]$Changes = '', [string[]]$Marks = @(),
        [string[]]$What = @(), [string[]]$Why = @(), [string]$Command = '', [string]$Ask = 'Run this step?',
        [switch]$Typed, [string]$OnNo = 'stop', [string]$OnFail = 'stop', $Data = $null, [scriptblock]$Ready, [scriptblock]$Action, [scriptblock]$Check,
        [switch]$Again, [string[]]$Risk = @(), [string]$Word = '', [string]$Hint = '')
    return [pscustomobject]@{
        Id = $Id; Name = $Name; Needed = $Needed; Applies = $Applies; Changes = $Changes; Marks = @($Marks); What = @($What); Why = @($Why)
        Command = $Command; Ask = $Ask; Typed = [bool]$Typed; Word = $Word; Hint = $Hint; OnNo = $OnNo; OnFail = $OnFail; Data = $Data
        Ready = $Ready; Action = $Action; Check = $Check; Again = [bool]$Again; Risk = @($Risk)
    }
}

# What a check answers: Ok, and one sentence about what it read ($Good when the result is there,
# $Bad when it is not). $Gaps: the step did its reading, and a line of what it read is missing or was
# not checked. Its row then reads GAPS, never OK, and the run goes on: a step that reads requirements
# reads all of them.
function New-StepCheck {
    param([bool]$Ok, [string]$Good, [string]$Bad, [switch]$Stops, [switch]$Gaps)
    $text = $Bad
    if ($Ok) { $text = $Good }
    return @{ Ok = $Ok; Text = $text; Stops = [bool]$Stops; Gaps = [bool]$Gaps }
}

# A bar of the steps done so far.
function Write-FlowStrip {
    param([int]$Done, [int]$Total, [int]$Width = 30)
    if ($Total -le 0) { return }
    $n = [int][math]::Round(($Done / [double]$Total) * $Width)
    $bar = ((Get-Glyph Full) * $n) + ((Get-Glyph Light) * ($Width - $n))
    Write-Host ("  [$bar]  $Done/$Total steps") -ForegroundColor DarkCyan
}

# Explanation lines of a step under one label: the first line carries the label.
function Write-StepText {
    param([string]$Label, [string[]]$Lines)
    $first = $true
    foreach ($line in @($Lines)) {
        $lead = '            '
        if ($first) { $lead = "      $Label " }
        Write-Host ($lead + (ConvertTo-ShownText "$line"))
        $first = $false
    }
    if (@($Lines).Count -gt 0) { Write-DetailLog -Kind 'LINE' -Text ("$Label " + (@($Lines) -join "`n")) }
}

# The head of a step: its place in the run, its id and name, what it changes, the explanation. A step
# that is left out after a check found what stops the work ($Short) shows no explanation: it does not run.
function Write-StepHead {
    param($Step, [int]$Number, [int]$Total, [switch]$Short)
    $text = '  STEP {0}/{1}  {2}  {3}' -f $Number, $Total, $Step.Id, $Step.Name
    if ($script:ChangeMarks.ContainsKey("$($Step.Changes)")) { $text += "  [$($script:ChangeMarks["$($Step.Changes)"])]" }
    foreach ($mark in @($Step.Marks)) { $text += "  [$mark]" }
    Write-Host ''
    Write-Host (ConvertTo-ShownText $text) -ForegroundColor White
    Write-DetailLog -Kind 'LINE' -Text $text.Trim()
    Write-FlowStrip -Done ($Number - 1) -Total $Total
    if ($Short) { return }
    Write-StepText -Label 'What:' -Lines $Step.What
    Write-StepText -Label 'Why: ' -Lines $Step.Why
    if (@($Step.Risk).Count -gt 0) { Write-StepText -Label 'Risk:' -Lines $Step.Risk }
    if ($Step.Command) { Write-Host ('      Command: ' + (ConvertTo-ShownText "$($Step.Command)")) -ForegroundColor DarkCyan }
    if ($Step.Command) { Write-DetailLog -Kind 'LINE' -Text "Command: $($Step.Command)" }
}
