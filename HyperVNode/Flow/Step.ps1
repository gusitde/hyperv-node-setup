# One task of a step, and how its head is shown.

$script:ChangeMarks = @{ server = 'CHANGES THIS SERVER'; directory = 'CHANGES ACTIVE DIRECTORY'; files = 'WRITES TEST FILES'
    vm = 'CHANGES THE TEST VM'; cluster = 'CHANGES THE CLUSTER'; move = 'MOVES A VM'; clustervm = 'CHANGES A VM OF THE CLUSTER' }

# A task knows what it is, whether it is needed, how to do its work and how to check its result.
#   Id, Name    1.6, Switch
#   Needed      $false when the server is already as the task would leave it
#   Changes     what it changes: '' (it only reads), server, directory, files, vm, cluster or move
#   Marks       further warnings for the head line, for example WINDOWS MUST RESTART
#   What, Why   the explanation shown before the question
#   Risk        what the task can cost: a restart, something that cannot be taken back (shown after Why)
#   Command     the command behind the task, shown for the record
#   Ask         the question before the change; Typed: the answer must be the typed word yes
#   OnNo        after a no: stop (the step ends there) or skip (the next task goes on)
#   OnFail      when it fails: stop (the step ends there) or continue (an extra the step can do without)
#   Data        anything the task's own action and check need
#   Ready       { param($Ctx, $Step) } for a task that depends on what earlier tasks of the same run
#               read: it runs when the task comes up, may complete the task's text, and returns ''
#               or the reason why the task is left out this time (it is then not asked and not done)
#   Choose      { param($Ctx, $Step) } for a task whose own question names what a person chooses first: it runs after
#               the head and before that question, asks, and completes Ask, Word, Hint and Command. It returns the
#               same as Ready
#   Action      { param($Ctx, $Step) } does the work; it throws when it fails
#   Check       { param($Ctx, $Step) } reads the result back; returns @{ Ok; Text } (New-StepCheck)
#   Again       the action can be repeated as it is: after a failure the task can be tried again in place
#               (Test-FlowStepAgain). A task that only reads always can.
#   Applies     $false for a task that does not apply this time (task I.2 for a VM without a cluster role):
#               it is not run, not shown in the results table and not counted. Needed $false is a task
#               whose result is there already: it is shown DONE.
function New-FlowStep {
    param([string]$Id, [string]$Name, [bool]$Needed = $true, [bool]$Applies = $true, [string]$Changes = '', [string[]]$Marks = @(),
        [string[]]$What = @(), [string[]]$Why = @(), [string]$Command = '', [string]$Ask = 'Run this task?',
        [switch]$Typed, [string]$OnNo = 'stop', [string]$OnFail = 'stop', $Data = $null, [scriptblock]$Ready, [scriptblock]$Action, [scriptblock]$Check,
        [switch]$Again, [string[]]$Risk = @(), [string]$Word = '', [string]$Hint = '', [scriptblock]$Choose,
        [switch]$Covered)
    return [pscustomobject]@{
        Id = $Id; Name = $Name; Needed = $Needed; Applies = $Applies; Changes = $Changes; Marks = @($Marks); What = @($What); Why = @($Why)
        Command = $Command; Ask = $Ask; Typed = [bool]$Typed; Word = $Word; Hint = $Hint; OnNo = $OnNo; OnFail = $OnFail; Data = $Data
        Ready = $Ready; Choose = $Choose; Action = $Action; Check = $Check; Again = [bool]$Again; Risk = @($Risk); Covered = [bool]$Covered
    }
}

# What a check answers: Ok, and one sentence about what it read ($Good when the result is there,
# $Bad when it is not). $Gaps: the task did its reading, and a line of what it read is missing or was
# not checked. Its row then reads GAPS, never OK, and the run goes on: a task that reads requirements
# reads all of them.
function New-StepCheck {
    param([bool]$Ok, [string]$Good, [string]$Bad, [switch]$Stops, [switch]$Gaps)
    $text = $Bad
    if ($Ok) { $text = $Good }
    return @{ Ok = $Ok; Text = $text; Stops = [bool]$Stops; Gaps = [bool]$Gaps }
}

# A bar of the tasks done so far.
function Write-FlowStrip {
    param([int]$Done, [int]$Total, [int]$Width = 30)
    if ($Total -le 0) { return }
    $n = [int][math]::Round(($Done / [double]$Total) * $Width)
    $bar = ((Get-Glyph Full) * $n) + ((Get-Glyph Light) * ($Width - $n))
    Write-Host ("  [$bar]  $Done/$Total tasks") -ForegroundColor DarkCyan
}

# Explanation lines of a task under one label: the first line carries the label. In a window that is narrower than one of them, a sentence
# that the code keeps on several lines is one line again before it is broken (Core/Window.ps1).
function Write-StepText {
    param([string]$Label, [string[]]$Lines)
    $first = $true
    foreach ($line in @(Join-SentenceLines -Lines @($Lines) -Indent 12)) {
        $lead = '            '
        if ($first) { $lead = "      $Label " }
        Write-Host (Format-ScreenText -Text ($lead + (ConvertTo-ShownText "$line")) -Indent 12)
        $first = $false
    }
    if (@($Lines).Count -gt 0) { Write-DetailLog -Kind 'LINE' -Text ("$Label " + (@($Lines) -join "`n")) }
}

# The head of a task: its place in the run, its id and name, what it changes, the explanation. A task
# that is left out after a check found what stops the work ($Short) shows no explanation: it does not run.
function Write-StepHead {
    param($Step, [int]$Number, [int]$Total, [switch]$Short)
    $text = '  TASK {0}/{1}  {2}  {3}' -f $Number, $Total, $Step.Id, $Step.Name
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
