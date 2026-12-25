# Task 16.3 for real: the report. It writes what task 16.2 read in this run as one page next to the script,
# HyperV-Node.cluster-move.html: the two systems and the place with the lines X-1 to X-9, and every VM of the
# cluster that the VMs leave with one line that says whether it can move and what is held against it. The page is
# for the people who own the VMs and for the person who moves them. It reads no server and changes none.

$script:AcrossPageName = 'HyperV-Node.cluster-move.html'

# Task 16.3, from its texts in the data file.
function New-ChapterTwoRealStep16x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Page = ''; Lines = @(); Vms = 0 }; Again = $true }
    $step.Ready = { param($c, $s) Get-AcrossScanLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-AcrossPageStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-AcrossPageStep -Step $s }
    return (New-FlowStep @step)
}

# The VMs as a table: each with its node, its state, what it needs there, the time that its move takes (Across/Pace.ps1), and the
# verdict of its line.
function Get-AcrossVmRows {
    param($Scan)
    $stopped = @($Scan.List.Cannot | Where-Object { $_ } | ForEach-Object { "$($_.Row.id)" })
    $warned = @($Scan.List.Warn | Where-Object { $_ } | ForEach-Object { "$($_.Row.id)" })
    $pace = Get-AcrossPace -Scan $Scan
    foreach ($row in @($Scan.Rows | Where-Object { $_ })) {
        $can = 'yes'
        $time = Get-AcrossTimeText -Pace $pace -GB $row.usedGB
        if ($warned -contains "$($row.id)") { $can = 'yes, with a warning' }
        if ($stopped -contains "$($row.id)") { $can = 'no' }
        if (Test-AcrossOwnVm -Row $row) { $can = "it stays: Azure Local's own"; $time = '-' }
        $role = 'no'
        if ($row.clustered) { $role = 'yes' }
        [pscustomobject][ordered]@{ VM = "$($row.name)"; 'Now on' = "$($row.computer)"; State = "$($row.state)"; Memory = (Format-GB $row.memNeedGB)
            Disks = (Format-GB $row.usedGB); 'Time for its move' = $time; 'Cluster role' = $role; 'Can move' = $can }
    }
}

# The line under the title of the page: when, by which version, and that the page changed nothing.
function Get-AcrossPageMeta {
    $meta = "Made on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion, from what step 16 read in this run. "
    return $meta + 'Nothing was changed by this page: each VM is read again right before it is moved.'
}

# The page as a file: the two systems and the place, then the VMs. Returns its path.
function Write-AcrossPage {
    param($Scan, [object[]]$Lines, [object[]]$VmLines, [object[]]$Left)
    $place = "$($Scan.Node.Name), volume $($Scan.Volume.Path)"
    $systems = @{ Title = 'The two systems and the place'; Lines = $Lines; Rows = @(Get-AcrossNodeRows -Scan $Scan)
        Note = "The VMs leave $($Scan.From.Name) and go to $($Scan.To.Name): to $place. A VM moves by copy, shut down, one at a time." }
    $vms = @{ Title = 'The VMs'; Lines = $VmLines; Rows = @(Get-AcrossVmRows -Scan $Scan)
        Note = ('Every VM is judged alone against the place. A line that reads MISSING keeps its VM out of the list until it is set right; ' +
            'a line that reads NOT CHECKED is settled when the VM is moved, or stops its move then. A VM is off for the time of its own move; ' +
            'the time is told from the VMs that this step has moved on this way before.') }
    $parts = @($systems, $vms)
    $note = 'An earlier run of step 16 was cut off while it moved these VMs. This is how each of them is now, and what can be done.'
    if ($Scan.Doubt) { $note = 'A move that an earlier run of step 16 began and did not end stands in its record. That record could not be read.' }
    if (@($Left).Count -gt 0) { $parts = @(@{ Title = 'Moves that did not end'; Lines = $Left; Rows = @(); Note = $note }) + $parts }
    $head = @{ Kind = 'MOVE BETWEEN TWO SYSTEMS'; Title = "The move from $($Scan.From.Name) to $($Scan.To.Name): which VMs can move"
        Meta = (Get-AcrossPageMeta); Open = 'has a warning, or could not be read' }
    return (Write-ReportPage -Name $script:AcrossPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts))
}

# The work of the task: the lines of the scan and one line for each VM, as one page, written and shown.
function Invoke-AcrossPageStep {
    param($Ctx, $Step)
    $scan = $Ctx.Across
    $lines = @(Get-AcrossLines -Scan $scan)
    $vmLines = @(Get-AcrossVmLines -Scan $scan)
    $left = @(Get-AcrossLeftLines -Scan $scan)
    $Step.Data.Page = Write-AcrossPage -Scan $scan -Lines $lines -VmLines $vmLines -Left $left
    $Step.Data.Lines = @($left + $lines + $vmLines)
    $Step.Data.Vms = @($scan.Rows).Count
    Write-Line 'OK' "The page is in $($Step.Data.Page)"
    Write-Line 'INFO' 'Hand it to the people who own the VMs: it says which VMs can move, and what is held against the others.'
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, with its VMs and its lines counted. As the other pages of chapter 2, the
# row says whether the page was written: a line that is not OK is judged in the row of the scan.
function Test-AcrossPageStep {
    param($Step)
    $data = $Step.Data
    if (-not "$($data.Page)" -or -not (Test-Path -LiteralPath "$($data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page was not written') }
    $lines = @($data.Lines)
    $ok = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $text = "the report page is there: $($data.Vms) VM(s); $($lines.Count) lines, $ok OK, $missing MISSING, $($lines.Count - $ok - $missing) NOT CHECKED"
    return (New-StepCheck -Ok $true -Good $text)
}
