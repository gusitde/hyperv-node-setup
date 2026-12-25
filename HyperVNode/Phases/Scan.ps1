# Step 3: scan both sides. It reads. The one task that writes is the transfer test (two test
# files, deleted again), and that task is asked. What is found is saved next to the script, and
# step 4 makes the report from that file.

# Task 3.1: this host.
function Read-ScanHost {
    param($Ctx)
    $Ctx.HostSide = Read-ReportHost -Cfg $Ctx.Cfg
}

function Test-ScanHost {
    param($Ctx)
    $h = $Ctx.HostSide
    if (-not $h.Cap.known) { return (New-StepCheck -Ok $false -Bad "this host's hardware could not be read ($($h.Cap.error))") }
    $facts = @($h.Name, $h.Cap.logical, (Format-Number $h.Cap.memoryGB), $h.Volume.letter)
    $facts += @((Format-GB $h.Volume.sizeGB), (Format-GB $h.Volume.freeGB), $h.Rows.Count)
    return (New-StepCheck -Ok $true -Good ('{0}: {1} logical processors, {2} GB memory, {3}: {4} ({5} free), {6} VM(s)' -f $facts))
}

# Task 3.2: the cluster, every node that is up, and how this host's own VMs look from there.
function Read-ScanCluster {
    param($Ctx)
    Read-ReportCluster -Scan $Ctx.Scan -Cfg $Ctx.Cfg -HostSide $Ctx.HostSide
    Set-ReportHostNotes -HostRows $Ctx.HostSide.Rows -Nodes $Ctx.Scan.Nodes
}

function Test-ScanCluster {
    param($Ctx)
    $cluster = $Ctx.Scan.Cluster
    if ($cluster.error) { return (New-StepCheck -Ok $false -Bad "the cluster could not be read: $($cluster.error)") }
    $nodes = @($Ctx.Scan.Nodes)
    $scanned = @($nodes | Where-Object { $_.scanned }).Count
    $text = "$($cluster.name): $scanned of $($nodes.Count) node(s) scanned, $(@($Ctx.Scan.Rows).Count) VM(s)"
    if ($scanned -lt $nodes.Count) { $text += '; the VMs of the other node(s) are missing' }
    return (New-StepCheck -Ok ($scanned -gt 0) -Good $text -Bad $text)
}

# Task 3.3: the path between the two sides: the slowest link, and this host's live-migration settings.
function Read-ScanPath {
    param($Ctx)
    $Ctx.Path = New-ReportPath -HostSide $Ctx.HostSide -Nodes $Ctx.Scan.Nodes
}

# The check of 3.3 says what was read. It cannot fail the task: an unknown link speed is a fact
# for the report (it then gives no estimate), not a failed reading.
function Test-ScanPath {
    param($Ctx)
    $gbps = [double]$Ctx.Path.linkGbps
    if ($gbps -le 0) { return (New-StepCheck -Ok $true -Good 'the link speed of the two sides could not be read') }
    return (New-StepCheck -Ok $true -Good "the slowest link between the two sides: $(Format-Number $gbps 1) Gbps")
}

# The node the transfer test runs against: the first scanned node that answers on TCP 445.
function Get-ScanTransferTarget {
    param($Ctx)
    return (@($Ctx.Scan.Nodes | Where-Object { $_.scanned -and $_.port445 }) | Select-Object -First 1)
}

# When task 3.4 comes up: names the node in the task's text, or returns why there is no test this
# time: no node to test against, nobody to ask, or a place the test does not write to (too little
# free space, the Windows drive). The question is asked only for a test that can run.
function Initialize-ScanTransfer {
    param($Ctx, $Step)
    $target = Get-ScanTransferTarget -Ctx $Ctx
    if (-not $target) { return 'no scanned node answers on TCP 445 from this host' }
    if (-not (Test-CanAsk)) { return 'this session cannot ask, and the test writes files only after a yes' }
    $letter = "$($Ctx.HostSide.Volume.letter)"
    $block = Get-TransferBlock -Cfg @{ DriveLetter = $letter } -NodeFqdn "$($target.fqdn)" -SizeMB $script:TransferSizeMB
    if ($block) { return $block }
    $Step.What = @("writes a 1 GB test file to $($letter): on this host and one to the temp folder of $($target.name) (ADMIN`$\Temp),",
        'reads it back from the node and deletes both. Nothing else on the node is touched.')
    return ''
}

# Task 3.4: the transfer test. It writes test files, so it is a task of its own and is asked. A
# test that does not work fails this task only: the scan is saved all the same.
function Invoke-ScanTransfer {
    param($Ctx)
    $target = Get-ScanTransferTarget -Ctx $Ctx
    $cfg = @{ DriveLetter = "$($Ctx.HostSide.Volume.letter)" }
    $m = Measure-TransferPath -Cfg $cfg -NodeName $target.name -NodeFqdn $target.fqdn -LinkGbps ([double]$Ctx.Path.linkGbps)
    foreach ($key in @($m.Keys | Where-Object { $_ -ne 'left' })) { $Ctx.Path[$key] = $m[$key] }
    $Ctx.TestFilesLeft = @($m.left | Where-Object { $_ })
    if (-not $m.measured) { throw "$($m.error)" }
}

function Test-ScanTransfer {
    param($Ctx)
    $p = $Ctx.Path
    $rates = "$(Format-Number $p.downloadMBps) MB/s from the node, $(Format-Number $p.uploadMBps) MB/s to it"
    $good = "measured with $($p.node): $rates; this host's data volume takes $(Format-Number $p.diskWriteMBps) MB/s"
    return (New-StepCheck -Ok ([bool]$p.measured) -Good $good -Bad 'no transfer rate was measured')
}

# Task 3.5: the two VM lists on the console, the saved scan and the VM list for Excel.
function Save-Scan {
    param($Ctx)
    Write-ReportVMTables -HostSide $Ctx.HostSide -Scan $Ctx.Scan
    $Ctx.ScanFile = Save-ScanFile -Record (New-ScanRecord -HostSide $Ctx.HostSide -Scan $Ctx.Scan -Path $Ctx.Path)
    $Ctx.ListFile = Save-VMList -Rows (@($Ctx.Scan.Rows) + @($Ctx.HostSide.Rows))
}

function Test-ScanSaved {
    param($Ctx)
    if (-not $Ctx.ScanFile) { return (New-StepCheck -Ok $false -Bad 'the scan was not saved') }
    $text = "the scan is saved in $($Ctx.ScanFile)"
    if ($Ctx.ListFile) { $text += "; the VM list is in $($Ctx.ListFile) (opens in Excel)" }
    return (New-StepCheck -Ok $true -Good $text)
}

# The transfer test as a task. Its text names the node when the task comes up (Initialize-ScanTransfer).
function New-ScanTransferStep {
    $step = @{ Id = '3.4'; Name = 'Transfer test'; Changes = 'files'; OnNo = 'skip'; OnFail = 'continue'; Ask = 'Measure the transfer rate?'
        What = 'writes a 1 GB test file to the data volume of this host and one to the temp folder of a cluster node,',
        'reads it back from the node and deletes both. Nothing else on the node is touched.'
        Why = 'the move time in the report then rests on a measured rate, not on an assumption.'
        Command = 'HVNode-speedtest-<8 characters>.tmp written and read with [System.IO.FileStream], then Remove-Item' }
    $step.Ready = { param($c, $s) Initialize-ScanTransfer -Ctx $c -Step $s }
    $step.Action = { param($c) Invoke-ScanTransfer -Ctx $c }
    $step.Check = { param($c) Test-ScanTransfer -Ctx $c }
    return (New-FlowStep @step)
}

# The tasks of step 3. Without a cluster name the cluster task and the transfer test are left out.
function Get-ScanSteps {
    param($Cfg)
    $steps = @()
    $one = @{ Id = '3.1'; Name = 'This host'; What = 'reads the processors, the memory, the data volume and the VMs of this host.'
        Why = "the cluster's VMs are sized against what this host can give." }
    $steps += New-FlowStep @one -Action { param($c) Read-ScanHost -Ctx $c } -Check { param($c) Test-ScanHost -Ctx $c }
    $two = @{ Id = '3.2'; Name = 'The cluster'; What = 'reads every node that is up: its hardware, its VMs with their sizes, the health of the storage.'
        Why = 'these are the VMs that would move; what stops one of them is found here.' }
    if ($Cfg.ClusterName) { $steps += New-FlowStep @two -Action { param($c) Read-ScanCluster -Ctx $c } -Check { param($c) Test-ScanCluster -Ctx $c } }
    $three = @{ Id = '3.3'; Name = 'The path'; What = "reads the link speed of both sides and this host's live-migration settings."
        Why = 'the time a move takes depends on the slowest part of this path.' }
    $steps += New-FlowStep @three -Action { param($c) Read-ScanPath -Ctx $c } -Check { param($c) Test-ScanPath -Ctx $c }
    if ($Cfg.ClusterName) { $steps += New-ScanTransferStep }
    $five = @{ Id = '3.5'; Name = 'Save'; What = 'shows the VMs of both sides and saves the scan and the VM list next to the script.'
        Why = 'step 4 makes the report from the saved scan, as often as you like.' }
    $steps += New-FlowStep @five -Action { param($c) Save-Scan -Ctx $c } -Check { param($c) Test-ScanSaved -Ctx $c }
    return $steps
}

# The closing lines of step 3, after its tasks ran to the end. Returns the exit code: 0, or 1 when
# a part of the cluster could not be read (the scan is saved, but it is not the whole picture).
function Complete-PhaseScan {
    param($Ctx, [object[]]$Rows)
    $test = @($Rows | Where-Object { $_.Id -eq '3.4' }) | Select-Object -First 1
    if ($test -and $test.Result -eq 'FAIL') {
        Write-Line 'WARN' 'The transfer rate was not measured: the move time in the report rests on the link speed, not on a measured rate.'
    }
    $changed = 'Nothing was changed on this host or on the cluster.'
    $left = @($Ctx.TestFilesLeft | Where-Object { $_ })
    if ($left.Count -gt 0) { $changed = "A file of the transfer test is still there: $($left -join '; '). Delete it by hand. Nothing else was changed." }
    if ($Ctx.Scan.Code -ne 0) {
        Write-Line 'WARN' "Step 3 is not complete: a part of the cluster could not be read (see the FAIL lines above). What was read is saved. $changed"
        return $Ctx.Scan.Code
    }
    Write-Line 'OK' "Step 3 is complete. $changed"
    return 0
}

# Step 3. Returns the exit code: 0 done, 1 Hyper-V is not running or a side could not be read in
# full, 3 a task failed.
function Invoke-PhaseScan {
    param($Cfg)
    Write-Title 'Step 3 - Scan both sides'
    $who = 'this host only: no cluster is named yet (step 2 names it)'
    # the saved name can be the name of a node, so it is not called the name of the cluster
    if ($Cfg.ClusterName) { $who = "this host and every node of the cluster that answers as $($Cfg.ClusterName)" }
    Write-Explain "Reads $who.", 'It changes nothing on either side: the one task that writes, the transfer test, is asked on its own.',
        'What it finds is saved next to the script.'
    if (Test-HyperVMissing) { return 1 }
    $ctx = @{ Exit = $null; Cfg = $Cfg; HostSide = $null; Scan = (New-ReportScan); Path = $null; ScanFile = ''; ListFile = ''; TestFilesLeft = @() }
    $run = Invoke-FlowSteps -Title 'Step 3 - Scan both sides' -Steps (Get-ScanSteps -Cfg $Cfg) -Ctx $ctx
    if ($run.Exit -ne 0) { return $run.Exit }
    return (Complete-PhaseScan -Ctx $ctx -Rows $run.Rows)
}
