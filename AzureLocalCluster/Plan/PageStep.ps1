# Task 10.5 for real: the plan page. Where task 10.3 placed each VM of the old cluster in this run, and in which wave
# it moves (Plan/Waves.ps1), as one page next to the script, HyperV-Node.plan.html: for the people who own the VMs.
# A VM has a wave only when line GB-4 of task 10.3 read OK in this run: every VM placed whole, with disks that were
# read. Else no VM has one, and each says so with the result of that line and what sets it right, or that task 10.3
# did not place the VMs in this run. The domain controllers are read from the directory of the domain: when it does
# not answer, their line reads NOT CHECKED and no VM is taken for one. The page never reads as ready on a VM without
# a wave. As tasks 7.8 and 9.4 do, the row of the task says whether the page was written: a line that task 10.3 read
# is judged in its own row. The task changes nothing, on no server.

# The name of the page.
$script:PlanPageName = 'HyperV-Node.plan.html'

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep10x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Page = ''; Lines = @(); Vms = 0; Waves = 0; Unread = '' }
        Again = $true }
    $step.Ready = { param($c, $s) Get-PlanPageLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-PlanPageStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-PlanPageStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or '': the page is made from what task 10.1 read in this run.
function Get-PlanPageLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Plan) { return '' }
    return 'task 10.1 has not read both sides in this run: the page is made from what it reads'
}

# The domain controllers of the domain, as @{ Names; Why }: Why says what stopped the read of the directory, or that
# it named none.
function Get-PlanControllerRead {
    try { $names = @(Get-ChapterTwoPlanControllers) }
    catch { return @{ Names = @(); Why = (Get-PlanWhy -Problem $_) } }
    if ($names.Count -eq 0) { return @{ Names = @(); Why = 'the directory named no domain controller' } }
    return @{ Names = $names; Why = '' }
}

# The line of task 10.3 that the page stands on: GB-4 of this run; or, when task 10.3 did not run, one line NOT
# CHECKED that says so.
function Get-PlanPageGate {
    param($Plan)
    $gate = @($Plan.Lines | Where-Object { "$($_.Id)" -eq 'GB-4' })
    if ($gate.Count -gt 0) { return $gate[0] }
    $found = 'task 10.3 did not place the VMs in this run: it was left out, or it stopped before its sums'
    $do = 'Choose step 10 again, with task 10.3.'
    return (New-ChapterTwoLine -Id 'GB-0' -Text 'Task 10.3 has placed the VMs' -Result 'NOT CHECKED' -Found $found -Do $do)
}

# The domain controllers as one line: OK, with the names that the directory gives and the VMs that have one of them;
# NOT CHECKED when the directory could not be read, and no VM is then taken for one.
function Get-PlanControllerLine {
    param($Read, [object[]]$Rows)
    $text = 'The domain controllers of the domain are known'
    if ("$($Read.Why)") {
        $found = "the domain controllers of the domain could not be read ($($Read.Why)): no VM is taken for one"
        $do = 'Choose step 10 again where the directory of the domain answers: domain controllers move one at a time, and last.'
        return (New-ChapterTwoLine -Id 'DC-1' -Text $text -Result 'NOT CHECKED' -Found $found -Do $do)
    }
    $names = @($Read.Names)
    $vms = @($Rows | Where-Object { Test-PlanController -Name "$($_.name)" -Controllers $names } | ForEach-Object { "$($_.name)" } | Sort-Object)
    $found = "the directory names $($names.Count): $($names -join ', '); "
    if ($vms.Count -eq 0) { $found += 'no VM on this page has such a name' }
    else { $found += "$($vms.Count) VM(s) on this page have such a name, and move alone, last: $($vms -join ', ')" }
    return (New-ChapterTwoLine -Id 'DC-1' -Text $text -Result 'OK' -Found $found)
}

# One VM on the page as a line, by its place on the page ($K): with its wave, OK, with where it goes and when;
# without one, the result of the line of task 10.3 that the page stands on, with what sets it right.
function Get-PlanVmLine {
    param([int]$K, $Row, $Entry, $Gate)
    $text = "$($Row.name) has a place and a wave"
    if (-not $Entry) {
        $found = "no wave in this run: line $($Gate.Id) of task 10.3 reads $($Gate.Result)"
        if ("$($Gate.Id)" -eq 'GB-0') { $found = 'no wave in this run: task 10.3 did not place the VMs' }
        return (New-ChapterTwoLine -Id "V-$K" -Text $text -Result "$($Gate.Result)" -Found $found -Do "$($Gate.Do)")
    }
    $found = "wave $($Entry.Wave), $($Entry.Order) of $($Entry.Count): from $($Row.node) to $($Entry.Goes)"
    if ($Entry.Controller) { $found += '; a domain controller: alone in its wave, after every other VM' }
    return (New-ChapterTwoLine -Id "V-$K" -Text $text -Result 'OK' -Found $found)
}

# Every line of the page: the line of task 10.3 that it stands on, the domain controllers, and each VM, in the order
# of the waves; in the order of the read when no VM has a wave.
function Get-PlanPageLines {
    param($Plan, $Gate, $Read, [object[]]$Entries)
    $rows = @(Get-PlanVmRows -Plan $Plan)
    $lines = @($Gate, (Get-PlanControllerLine -Read $Read -Rows $rows))
    $k = 0
    foreach ($entry in @($Entries | Where-Object { $_ })) { $k++; $lines += Get-PlanVmLine -K $k -Row $entry.Row -Entry $entry -Gate $Gate }
    if ($k -gt 0) { return $lines }
    foreach ($row in $rows) { $k++; $lines += Get-PlanVmLine -K $k -Row $row -Entry $null -Gate $Gate }
    return $lines
}

# The waves as the rows of a table, one VM each, in their order: what the people who own the VMs read.
function Get-PlanWaveRows {
    param([object[]]$Entries)
    foreach ($entry in @($Entries | Where-Object { $_ })) {
        $vm = "$($entry.Row.name)"
        if ($entry.Controller) { $vm += ' (domain controller)' }
        $memory = 'off'
        if ($entry.Row.running) { $memory = "$($entry.Row.memNeedGB) GB" }
        [pscustomobject][ordered]@{ Wave = "$($entry.Wave)"; Order = "$($entry.Order) of $($entry.Count)"; VM = $vm
            'Now on' = "$($entry.Row.node)"; 'Goes to' = "$($entry.Goes)"; Memory = $memory; Disks = "$($entry.Row.usedGB) GB" }
    }
}

# The note over the waves: the rule, or that no VM has a wave in this run.
function Get-PlanWavesNote {
    param($Plan, [bool]$Placed)
    if (-not $Placed) { return 'No VM has a wave in this run. What was checked, below, says why, and what sets it right.' }
    $note = "First the VMs that go to the new cluster ($($Plan.First.Name)), then the VMs that go to the loaner ($($Plan.Here.Name)), "
    $note += 'each wave the largest first (by the memory that a VM takes there, none while it is off, then by what its disks hold); '
    $note += 'then each domain controller alone, in a wave of its own, one at a time, last. A domain controller is told by its name, '
    return $note + 'as the directory of the domain names its controllers: move a VM that runs one under another name alone and last all the same.'
}

# The line under the title of the page: when, by which version, and that the page changed nothing.
function Get-PlanPageMeta {
    $meta = "Made on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion, from what step 10 read and "
    return $meta + 'placed in this run. Nothing was changed by this page: the step that moves a VM judges its place again before it changes anything.'
}

# The work of the task: the waves and the lines, as one page, written and shown.
function Invoke-PlanPageStep {
    param($Ctx, $Step)
    $plan = $Ctx.Plan
    $read = Get-PlanControllerRead
    $gate = Get-PlanPageGate -Plan $plan
    $placed = ("$($gate.Result)" -eq 'OK')
    $entries = @()
    if ($placed) { $entries = @(Get-PlanWaves -Placed @($plan.Placed) -Controllers @($read.Names)) }
    $lines = @(Get-PlanPageLines -Plan $plan -Gate $gate -Read $read -Entries $entries)
    $note = 'Where task 10.3 placed the VMs in this run, the domain controllers as the directory of the domain names them, and each VM.'
    $waves = @{ Title = 'The waves'; Note = (Get-PlanWavesNote -Plan $plan -Placed $placed); Lines = @(); Rows = @(Get-PlanWaveRows -Entries $entries) }
    $parts = @($waves, @{ Title = 'What was checked'; Note = $note; Lines = $lines; Rows = @() })
    $head = @{ Kind = 'PLAN OF THE MOVE'; Title = "The VMs of $($plan.Cluster.Name): where each goes, and when"; Meta = (Get-PlanPageMeta) }
    $Step.Data.Page = Write-ReportPage -Name $script:PlanPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts)
    $Step.Data.Lines = $lines
    $Step.Data.Vms = @(Get-PlanVmRows -Plan $plan).Count
    $Step.Data.Waves = @($entries | ForEach-Object { $_.Wave } | Sort-Object -Unique).Count
    $Step.Data.Unread = "$($read.Why)"
    Write-Line 'OK' "The page is in $($Step.Data.Page)"
    Write-Line 'INFO' 'Hand it to the people who own the VMs: it says where each VM goes, and when.'
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, with its VMs, its waves and its lines counted. As tasks 7.8 and 9.4 do, the
# row says whether the page was written: a line of task 10.3 that is not OK is judged in the row of task 10.3, which
# read it. When task 10.3 did not place the VMs in this run, or the directory of the domain could not be read, no
# other row says so: the row of this task then reads GAPS.
function Test-PlanPageStep {
    param($Step)
    $data = $Step.Data
    if (-not "$($data.Page)" -or -not (Test-Path -LiteralPath "$($data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page was not written') }
    $lines = @($data.Lines)
    $ok = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $text = "the plan page is there: $($data.Vms) VM(s) in $($data.Waves) wave(s); $($lines.Count) lines, $ok OK, $missing MISSING, "
    $text += "$($lines.Count - $ok - $missing) NOT CHECKED"
    $gate = (@($lines | Where-Object { "$($_.Id)" -eq 'GB-0' }).Count -gt 0)
    if ($gate) { $text += '; not read in this run: task 10.3' }
    if ("$($data.Unread)") { $text += '; not read: the domain controllers of the domain' }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($gate -or "$($data.Unread)" -ne ''))
}
