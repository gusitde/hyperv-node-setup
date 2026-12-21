# Task 10.5 for real: the plan page. Where task 10.3 placed each VM of the old cluster in this run, and in which wave
# it moves (Plan/Waves.ps1), as one page next to the script, HyperV-Node.plan.html: for the people who own the VMs.
# The page carries every line that tasks 10.2 to 10.4 read in this run, and one line NOT CHECKED for a task that did
# not read: as the page of task 7.8, it never reads as ready on less than the step. A VM has a wave only when what
# the waves stand on is there: line GB-4 of task 10.3 reads OK (every VM placed whole, with disks that were read), a
# place was kept for every VM, and the directory of the domain named its domain controllers. Else no VM has a wave:
# each reads NOT CHECKED and names the line that must be set right first. As tasks 7.8 and 9.4 do, the row of the
# task says whether the page was written: a line that another task read is judged in the row of that task. The row
# reads GAPS for what no other row says: a task of the step that did not read, and what this task itself could not
# read. The task changes nothing, on no server.

# The name of the page.
$script:PlanPageName = 'HyperV-Node.plan.html'

# The tasks of the step whose lines the page carries, each with the ids of its lines.
$script:PlanPageTasks = @(@{ Task = '10.2'; Ids = @('GA-1') }, @{ Task = '10.3'; Ids = @('GB-1', 'GB-2', 'GB-3', 'GB-4') }
    @{ Task = '10.4'; Ids = @('FS-1', 'FS-2') })

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep10x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Page = ''; Lines = @(); Vms = 0; Waves = 0; Unread = @() }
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
    try { $names = @(Get-PlanNameOrder -Names @(Get-ChapterTwoPlanControllers)) }
    catch { return @{ Names = @(); Why = (Get-PlanWhy -Problem $_) } }
    if ($names.Count -eq 0) { return @{ Names = @(); Why = 'the directory named no domain controller' } }
    return @{ Names = $names; Why = '' }
}

# The lines that tasks 10.2 to 10.4 read in this run, in their order. A task that did not read stands as one line
# NOT CHECKED.
function Get-PlanStepLines {
    param($Plan)
    foreach ($task in $script:PlanPageTasks) {
        $read = @($Plan.Lines | Where-Object { $_ -and $task.Ids -contains "$($_.Id)" })
        if ($read.Count -gt 0) { $read; continue }
        $ask = @{ Id = "T-$($task.Task)"; Text = "Task $($task.Task) has read its lines"; Found = 'it did not read in this run' }
        New-ChapterTwoLine @ask -Result 'NOT CHECKED' -Do "Choose step 10 again, with task $($task.Task)."
    }
}

# The servers whose VMs task 10.1 could not read: nodes of the old cluster that did not answer, and the server that
# starts the new cluster when it was not read (it may be no node of the old cluster, with VMs of its own).
function Get-PlanUnreadServers {
    param($Plan)
    $names = @($Plan.Problems.Keys | ForEach-Object { "$_" })
    $first = $Plan.First
    if ($first -and $first.Facts) { return @(Get-PlanNameOrder -Names $names) }
    $name = 'the server that starts the new cluster'
    if ($first -and "$($first.Name)") { $name = "$($first.Name)" }
    if ($names -notcontains $name) { $names += $name }
    return @(Get-PlanNameOrder -Names $names)
}

# The domain controllers as one line. OK: the names that the directory gives, the VMs that have one of them, and the
# names that no VM has (a VM that runs such a controller under another name is not told). NOT CHECKED when the
# directory could not be read or named none (no VM is then taken for a domain controller, and none gets a wave),
# and when the VMs of a server were not read: a domain controller may be among them, so no name is said to have no VM.
function Get-PlanControllerLine {
    param($Plan, $Read, [object[]]$Rows)
    $text = 'The domain controllers of the domain are read, and told among the VMs by their names'
    if ("$($Read.Why)") {
        $found = "the domain controllers of the domain could not be read ($($Read.Why)): no VM is taken for one, and none gets a wave"
        $do = 'Choose step 10 again where the directory of the domain answers: domain controllers move one at a time, and last.'
        return (New-ChapterTwoLine -Id 'DC-1' -Text $text -Result 'NOT CHECKED' -Found $found -Do $do)
    }
    $names = @($Read.Names)
    $all = @($Rows | Where-Object { $_ } | ForEach-Object { "$($_.name)" })
    $vms = @(Get-PlanNameOrder -Names @($all | Where-Object { Test-PlanController -Name $_ -Controllers $names }))
    $found = "the directory names $($names.Count): $($names -join ', ')"
    if ($vms.Count -gt 0) { $found += "; VMs with such a name, each alone in a wave of its own, last: $($vms -join ', ')" }
    $unread = @(Get-PlanUnreadServers -Plan $Plan)
    if ($unread.Count -gt 0) {
        $found += "; the VMs of $($unread -join ', ') were not read: a domain controller may be among them"
        $do = 'Run step 10 again when every server of the plan is read: a domain controller may run on one that was not.'
        return (New-ChapterTwoLine -Id 'DC-1' -Text $text -Result 'NOT CHECKED' -Found $found -Do $do)
    }
    $other = @($names | Where-Object { -not (Test-PlanController -Name "$_" -Controllers $all) })
    $told = 'a VM that runs one of them under another name is not told: move it alone and last all the same'
    if ($other.Count -gt 0) { $found += "; no VM has the name of $($other -join ', ') ($told)" }
    return (New-ChapterTwoLine -Id 'DC-1' -Text $text -Result 'OK' -Found $found)
}

# Why no VM has a wave in this run, as @{ Kind; Found; Do }, or $null when the waves stand. Kind: task (task 10.3 did
# not read), gate (its line GB-4 does not read OK), kept (it kept no place for every VM) or directory (the domain
# controllers are not known). Do says what to do: to set right what a line of the page says, or, when no place was
# kept, to choose the step again.
function Get-PlanNoWave {
    param($Plan, $Gate, $Read, [object[]]$Rows)
    $see = "Set right what line $($Gate.Id) says; then choose step 10 again."
    if ("$($Gate.Id)" -ne 'GB-4') { return @{ Kind = 'task'; Found = 'task 10.3 did not place the VMs'; Do = $see } }
    if ("$($Gate.Result)" -ne 'OK') { return @{ Kind = 'gate'; Found = "line GB-4 of task 10.3 reads $($Gate.Result)"; Do = $see } }
    $kept = @($Plan.Placed | Where-Object { $_ }).Count
    $vms = @($Rows | Where-Object { $_ }).Count
    if ($kept -ne $vms) { return @{ Kind = 'kept'; Found = "task 10.3 kept a place for $kept of the $vms VM(s)"; Do = 'Choose step 10 again.' } }
    $controllers = 'Set right what line DC-1 says; then choose step 10 again.'
    if ("$($Read.Why)") { return @{ Kind = 'directory'; Found = 'the domain controllers are not known (line DC-1)'; Do = $controllers } }
    return $null
}

# One VM on the page as a line, by its place on the page ($K): with its wave, OK, with where it goes and when;
# without one, NOT CHECKED, with why no VM has a wave and what to do.
function Get-PlanVmLine {
    param([int]$K, $Row, $Entry, $NoWave)
    $text = "$($Row.name) has a place and a wave"
    if (-not $Entry) {
        return (New-ChapterTwoLine -Id "V-$K" -Text $text -Result 'NOT CHECKED' -Found "no wave in this run: $($NoWave.Found)" -Do "$($NoWave.Do)")
    }
    $found = "wave $($Entry.Wave), $($Entry.Order) of $($Entry.Count): to $($Entry.Goes); it runs on $($Row.node) now"
    if ($Entry.Controller) { $found += '; a domain controller: alone in its wave, after every other VM' }
    return (New-ChapterTwoLine -Id "V-$K" -Text $text -Result 'OK' -Found $found)
}

# One line for each VM: in the order of the waves, or in the order of the read when no VM has a wave.
function Get-PlanVmLines {
    param([object[]]$Rows, [object[]]$Entries, $NoWave)
    $k = 0
    if ($NoWave) {
        foreach ($row in @($Rows | Where-Object { $_ })) { $k++; Get-PlanVmLine -K $k -Row $row -NoWave $NoWave }
        return
    }
    foreach ($entry in @($Entries | Where-Object { $_ })) { $k++; Get-PlanVmLine -K $k -Row $entry.Row -Entry $entry }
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

# The note over the waves: the rule, with the waves that hold no VM in this plan; or why no VM has a wave, and what
# to do.
function Get-PlanWavesNote {
    param($Plan, [object[]]$Entries, $NoWave)
    if ($NoWave) { return "No VM has a wave in this run: $($NoWave.Found). $($NoWave.Do)" }
    $note = "Wave 1 holds the VMs that go to the new cluster ($($Plan.First.Name)), wave 2 the VMs that go to the loaner ($($Plan.Here.Name)), "
    $note += 'each wave the largest first (by the memory that a VM takes there, none while it is off; then by what its disks hold). From '
    $note += 'wave 3 on, each domain controller alone, one at a time, last. A domain controller is told by its name, as the directory of '
    $note += 'the domain names its controllers: move a VM that runs one under another name alone and last all the same.'
    $used = @($Entries | Where-Object { $_ } | ForEach-Object { [int]$_.Wave })
    $empty = @(1, 2 | Where-Object { $used -notcontains $_ })
    if ($empty.Count -gt 0) { $note += " No VM is in wave $($empty -join ' or ') in this plan." }
    return $note
}

# The line under the title of the page: when, by which version, and that the page changed nothing.
function Get-PlanPageMeta {
    $meta = "Made on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion, from what step 10 read and "
    return $meta + 'placed in this run. Nothing was changed by this page: the step that moves a VM judges its place again before it changes anything.'
}

# The page as a file: the waves as a table, then every line. Returns its path.
function Write-PlanPage {
    param($Plan, $Lines, [object[]]$Entries, $NoWave)
    $note = 'What tasks 10.2 to 10.4 read in this run, the domain controllers as the directory of the domain names them, and each VM.'
    $waves = @{ Title = 'The waves'; Note = (Get-PlanWavesNote -Plan $Plan -Entries $Entries -NoWave $NoWave); Lines = @()
        Rows = @(Get-PlanWaveRows -Entries $Entries) }
    $parts = @($waves, @{ Title = 'What was checked'; Note = $note; Lines = $Lines; Rows = @() })
    $head = @{ Kind = 'PLAN OF THE MOVE'; Title = "The plan of the move from $($Plan.Cluster.Name): where each VM goes, and when"
        Meta = (Get-PlanPageMeta) }
    return (Write-ReportPage -Name $script:PlanPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts))
}

# What this task itself could not stand on, in words, for its row: no other row says it.
function Get-PlanPageUnread {
    param($Read, $NoWave)
    if ("$($Read.Why)") { 'the domain controllers of the domain' }
    if ($NoWave -and "$($NoWave.Kind)" -eq 'kept') { 'the places that task 10.3 kept' }
}

# The work of the task: the lines of the step, the waves when they stand, and one line for each VM, as one page,
# written and shown.
function Invoke-PlanPageStep {
    param($Ctx, $Step)
    $plan = $Ctx.Plan
    $read = Get-PlanControllerRead
    $rows = @(Get-PlanVmRows -Plan $plan)
    $checked = @(Get-PlanStepLines -Plan $plan)
    $gate = @($checked | Where-Object { "$($_.Id)" -in 'GB-4', 'T-10.3' })[0]
    $none = Get-PlanNoWave -Plan $plan -Gate $gate -Read $read -Rows $rows
    $entries = @()
    if (-not $none) { $entries = @(Get-PlanWaves -Placed @($plan.Placed) -Controllers @($read.Names)) }
    $lines = @($checked + @(Get-PlanControllerLine -Plan $plan -Read $read -Rows $rows) + @(Get-PlanVmLines -Rows $rows -Entries $entries -NoWave $none))
    $Step.Data.Page = Write-PlanPage -Plan $plan -Lines $lines -Entries $entries -NoWave $none
    $Step.Data.Lines = $lines
    $Step.Data.Vms = $rows.Count
    $Step.Data.Waves = @($entries | ForEach-Object { $_.Wave } | Sort-Object -Unique).Count
    $Step.Data.Unread = @(Get-PlanPageUnread -Read $read -NoWave $none)
    Write-Line 'OK' "The page is in $($Step.Data.Page)"
    Write-Line 'INFO' 'Hand it to the people who own the VMs: it says where each VM goes, and when.'
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, with its VMs, its waves and its lines counted. As tasks 7.8 and 9.4 do, the
# row says whether the page was written: a line of tasks 10.2 to 10.4 that is not OK is judged in the row of the task
# that read it. What no other row says makes the row of this task read GAPS: a task of the step that did not read in
# this run, the directory of the domain when it could not be read, and places that task 10.3 did not keep.
function Test-PlanPageStep {
    param($Step)
    $data = $Step.Data
    if (-not "$($data.Page)" -or -not (Test-Path -LiteralPath "$($data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page was not written') }
    $lines = @($data.Lines)
    $ok = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $text = "the plan page is there: $($data.Vms) VM(s) in $($data.Waves) wave(s); $($lines.Count) lines, $ok OK, $missing MISSING, "
    $text += "$($lines.Count - $ok - $missing) NOT CHECKED"
    $tasks = @($lines | Where-Object { "$($_.Id)" -like 'T-*' } | ForEach-Object { "$($_.Id)".Substring(2) })
    if ($tasks.Count -gt 0) { $text += "; not read in this run: task $($tasks -join ', ')" }
    $unread = @($data.Unread | Where-Object { $_ })
    if ($unread.Count -gt 0) { $text += "; not read: $($unread -join ', ')" }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($tasks.Count -gt 0 -or $unread.Count -gt 0))
}
