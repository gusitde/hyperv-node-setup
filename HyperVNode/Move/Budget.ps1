# What the marked VMs take of this server, added up as they are marked: their disks, the memory of
# the ones that run, and their virtual processors, against what this server has free. A mark that
# would overfill it is refused, with the figures. The rules are those of the check of each VM (its
# disks plus 5 percent, plus 10 GB; its memory plus 2 GB), so a set that fits here is not stopped
# for room later, one VM after the other. It only reads.

# The processors of this server for the sums: its logical processors, and the virtual processors
# of the VMs that run on it now. A function of its own so that the tests can stand in. An error
# goes to the caller.
function Get-MoveHostCpu {
    $logical = [int](Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).NumberOfLogicalProcessors
    $now = 0
    foreach ($vm in @(Get-VM -ErrorAction Stop | Where-Object { "$($_.State)" -eq 'Running' })) { $now += [int]$vm.ProcessorCount }
    return @{ Logical = $logical; Now = $now }
}

# What this server has for the VMs that come in: the free space of its data volume and its free
# memory (the target read them), its logical processors, the virtual processors that run on it
# now, and how many virtual processors it takes for each logical one (the report's figure). A
# figure that could not be read is $null: that resource is not added up, and the line says so.
function New-MoveBudget {
    param($Target)
    $b = @{ FreeGB = $Target.FreeGB; FreeMemoryGB = $Target.FreeMemoryGB; Logical = $null; CpuNow = $null; CpuWhy = ''
        Ratio = [double]$script:FitPolicy.CpuRatio }
    try {
        $cpu = Get-MoveHostCpu
        if ([int]$cpu.Logical -gt 0) { $b.Logical = [int]$cpu.Logical; $b.CpuNow = [int]$cpu.Now }
        else { $b.CpuWhy = 'Windows named no logical processors' }
    }
    catch { $b.CpuWhy = Get-MoveErrorLine $_ }
    return $b
}

# What a set of VMs takes: Count; DiskGB (what their disks hold now plus 5 percent each, plus 10 GB
# once); MemoryGB (what each running VM needs, plus 2 GB once); Cpu (the virtual processors of the
# running ones); NoSize (VMs whose disk size is not known: they are not in the disk sum).
function Get-MoveBudgetSum {
    param([object[]]$Rows)
    $s = @{ Count = 0; DiskGB = 0.0; MemoryGB = 0.0; Cpu = 0; NoSize = 0 }
    $sized = 0; $running = 0
    foreach ($r in @($Rows | Where-Object { $_ })) {
        $s.Count++
        if ($null -eq $r.usedGB) { $s.NoSize++ } else { $sized++; $s.DiskGB += [double]$r.usedGB * 1.05 }
        if ($r.running) { $running++; $s.MemoryGB += [double]$r.memNeedGB; $s.Cpu += [int]$r.cpu }
    }
    if ($sized -gt 0) { $s.DiskGB = [math]::Round($s.DiskGB + 10, 1) }
    if ($running -gt 0) { $s.MemoryGB = [math]::Round($s.MemoryGB + 2, 1) }
    return $s
}

# The most virtual processors that may run on this server: its logical processors times the
# figure of the report. $null when its processors are not known.
function Get-MoveBudgetCpuLimit {
    param($Budget)
    if (-not $Budget.Logical) { return $null }
    return [int][math]::Floor([double]$Budget.Logical * [double]$Budget.Ratio)
}

# Why a set does not fit: one sentence for each resource that it would overfill. Nothing when it
# fits, and nothing for a resource whose free amount is not known. The processors are judged only
# when the set adds some: a server that already runs more than it takes still takes VMs that are off.
function Get-MoveBudgetOver {
    param($Budget, $Sum)
    $over = @()
    if ($null -ne $Budget.FreeGB -and [double]$Sum.DiskGB -gt [double]$Budget.FreeGB) {
        $over += "the disks of the marked VMs need $(Format-Number $Sum.DiskGB 1) GB and the data volume has $(Format-Number $Budget.FreeGB 1) GB free"
    }
    if ($null -ne $Budget.FreeMemoryGB -and [double]$Sum.MemoryGB -gt [double]$Budget.FreeMemoryGB) {
        $over += "the marked VMs that run need $(Format-Number $Sum.MemoryGB 1) GB of memory and $(Format-Number $Budget.FreeMemoryGB 1) GB are free"
    }
    $limit = Get-MoveBudgetCpuLimit -Budget $Budget
    if ($null -ne $limit -and [int]$Sum.Cpu -gt 0 -and ([int]$Budget.CpuNow + [int]$Sum.Cpu) -gt $limit) {
        $over += ("the marked VMs that run have $($Sum.Cpu) virtual processors, $($Budget.CpuNow) run here already, and this server takes " +
            "$limit ($($Budget.Ratio) for each of its $($Budget.Logical) logical processors)")
    }
    return $over
}

# The line under the list: what is marked, and what it takes of this server.
function Get-MoveBudgetText {
    param($Budget, $Sum)
    $disk = 'Disks: not added up (the free space of the data volume could not be read).'
    if ($null -ne $Budget.FreeGB) { $disk = "Disks: $(Format-Number $Sum.DiskGB 1) of $(Format-Number $Budget.FreeGB 1) GB free." }
    $memory = 'Memory: not added up (the free memory could not be read).'
    if ($null -ne $Budget.FreeMemoryGB) {
        $memory = "Memory of the running ones: $(Format-Number $Sum.MemoryGB 1) of $(Format-Number $Budget.FreeMemoryGB 1) GB free."
    }
    $cpu = "Processors: not added up ($($Budget.CpuWhy))."
    $limit = Get-MoveBudgetCpuLimit -Budget $Budget
    if ($null -ne $limit) { $cpu = "Virtual processors: $($Sum.Cpu) marked and $($Budget.CpuNow) that run here, of at most $limit." }
    $text = "Marked: $($Sum.Count). $disk $memory $cpu"
    if ($Sum.NoSize -gt 0) { $text += " $($Sum.NoSize) marked VM(s) have no known disk size and are not in the disk sum." }
    return $text
}

# Adds one VM to the list to mark: its row, its line (with the note in brackets) and its note.
function Add-MoveMarkRow {
    param($Guard, $Row, [string]$Note)
    $line = Format-MoveLine -Row $Row
    if ($Note) { $line = "$line   [$Note]" }
    $Guard.Rows += $Row
    $Guard.Lines += $line
    $Guard.Notes += $Note
}

# The list to mark, with its rules: the VMs that can be marked first ($Can, a warned one with its
# first warning as its note), then the VMs with a critical finding ($Blocked: @{ Row; Why } each),
# which cannot be marked. Returns @{ Rows; Lines; Notes; Off; Budget; CanCount }: Off maps the
# number of a line that cannot be marked to its reason; Budget is $null where nothing is added up.
function New-MoveMarkGuard {
    param([object[]]$Can, [object[]]$Blocked = @(), [object[]]$Warn = @(), $Budget = $null)
    $guard = @{ Rows = @(); Lines = @(); Notes = @(); Off = @{}; Budget = $Budget; CanCount = @($Can | Where-Object { $_ }).Count }
    $warned = @{}
    foreach ($w in @($Warn | Where-Object { $_ })) { $warned["$($w.Row.id)|$($w.Row.name)"] = "$(@($w.Why)[0])" }
    foreach ($row in @($Can | Where-Object { $_ })) {
        $note = ''
        $key = "$($row.id)|$($row.name)"
        if ($warned.ContainsKey($key)) { $note = "warning: $($warned[$key])" }
        Add-MoveMarkRow -Guard $guard -Row $row -Note $note
    }
    foreach ($b in @($Blocked | Where-Object { $_ })) {
        $why = "$(@($b.Why)[0])"
        $guard.Off[[int]$guard.Rows.Count] = $why
        Add-MoveMarkRow -Guard $guard -Row $b.Row -Note "cannot be marked: $why"
    }
    return $guard
}

# The answer to one mark: may line $Index be marked on top of the lines $Marked? Returns
# @{ Allow; Text }: Text says why not. A line with a critical finding is never marked; a line that
# would overfill this server is not marked while the others stay marked.
function Get-MoveMarkAnswer {
    param($Guard, [int]$Index, [int[]]$Marked = @())
    $name = "$($Guard.Rows[$Index].name)"
    if ($Guard.Off.ContainsKey($Index)) { return @{ Allow = $false; Text = "$name cannot be marked: $($Guard.Off[$Index])" } }
    if (-not $Guard.Budget) { return @{ Allow = $true; Text = '' } }
    $rows = @(@($Marked) + @($Index) | Sort-Object -Unique | ForEach-Object { $Guard.Rows[[int]$_] })
    $over = @(Get-MoveBudgetOver -Budget $Guard.Budget -Sum (Get-MoveBudgetSum -Rows $rows))
    if ($over.Count -eq 0) { return @{ Allow = $true; Text = '' } }
    return @{ Allow = $false; Text = "$name is not marked: with it, $($over -join '; '). Unmark another VM first, or move it in a second run." }
}

# The line under the list for the lines $Marked: the sums where this server is the destination,
# else only how many are marked.
function Get-MoveMarkStatus {
    param($Guard, [int[]]$Marked = @())
    $rows = @(@($Marked) | Sort-Object -Unique | ForEach-Object { $Guard.Rows[[int]$_] })
    if (-not $Guard.Budget) { return "Marked: $($rows.Count) of $($Guard.CanCount) that can be marked." }
    return (Get-MoveBudgetText -Budget $Guard.Budget -Sum (Get-MoveBudgetSum -Rows $rows))
}
