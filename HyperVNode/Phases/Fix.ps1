# Helper F of the first page, "Fix issues": helpers for what the report finds on the VMs of the
# cluster before a move. The page reads the VMs now, lists each kind of issue that has a helper with
# the number of VMs, lets the operator choose a helper and the VMs, and then goes through one task
# per VM: explained, with its risk, asked, done on the node that holds the VM, and read back.

# The lines of the page: one per helper with the number of VMs that have its issue.
function Write-FixList {
    param([object[]]$Rows)
    Write-Host ''
    foreach ($id in $script:FixKinds.Keys) {
        $count = @(Get-FixRowsOf -Rows $Rows -Id $id).Count
        $line = '    {0}  {1,-54} {2} VM(s)' -f $id, (ConvertTo-ShownText "$($script:FixKinds[$id].Name)"), $count
        $waiting = @(Get-FixRowsOf -Rows $Rows -Id $id -Waiting).Count
        if ($waiting -gt 0) { $line += ", and $waiting more that are saved or paused" }
        Write-Host $line
    }
    Write-Host ''
}

# What has no helper, said once under the list: a version this server does not run cannot be
# changed on the VM, and the other findings of the report need a decision, not a command.
function Write-FixNoHelper {
    param([object[]]$Rows)
    $here = Get-HostVMVersions
    $bad = @($Rows | Where-Object { $here.Versions.Count -gt 0 -and $here.Versions -notcontains "$($_.Version)" })
    if ($bad.Count -gt 0) {
        $which = @($bad | ForEach-Object { "$($_.Version)" } | Sort-Object -Unique) -join ', '
        Write-Line 'WARN' ("$($bad.Count) VM(s) have a configuration version this server does not run ($which). No helper can change that: a version " +
            'is never lowered. The validation of the first day (helper R) says what to do.')
    }
    Write-Line 'INFO' ('No helper: a shared virtual disk (a guest cluster), a virtual TPM, a pass-through disk, an assigned device, Hyper-V Replica. ' +
        'Each needs a decision of yours: the report of step 4 names the VMs and says what to plan.')
}

# Asks which helper. Returns its number ('F.1' ...), or '' for back. The number can be typed in
# full (in capitals or not) or by its last digit.
function Read-FixKind {
    for ($try = 1; $try -le 3; $try++) {
        $answer = "$(Read-Answer '  > the number of a helper (F.1 to F.4, or 1 to 4); Enter = back')".Trim()
        if (-not $answer) { return '' }
        if ($answer -match '\A[1-4]\z') { $answer = "F.$answer" }
        $known = @($script:FixKinds.Keys | Where-Object { "$_" -ieq $answer })
        if ($known.Count -eq 1) { return "$($known[0])" }
        Write-Line 'WARN' 'Type F.1, F.2, F.3 or F.4, or press Enter to go back.'
    }
    return ''
}

# Shows the VMs of one helper as a numbered list and asks which of them. Returns the chosen rows.
function Read-FixVMs {
    param([object[]]$Rows)
    Write-Host ''
    for ($i = 0; $i -lt $Rows.Count; $i++) {
        $r = $Rows[$i]
        Write-Host ('    {0,3}) {1,-32} on {2,-14} {3}' -f ($i + 1), (ConvertTo-ShownText "$($r.Name)"), (ConvertTo-ShownText "$($r.Node)"), "$($r.State)")
    }
    Write-Host ''
    $answer = Read-Answer '  > which VMs: their numbers with commas, a = all of them; Enter = none'
    return @(ConvertTo-FixPicks -Answer $answer -Count $Rows.Count | ForEach-Object { $Rows[$_] })
}

# One helper: the VMs that have its issue, the choice, and one task per chosen VM. Returns the exit
# code of the tasks (0 when every chosen VM is done, or none was chosen).
function Invoke-FixKind {
    param([string]$Id, [object[]]$Rows, $Cfg)
    $mine = @(Get-FixRowsOf -Rows $Rows -Id $Id)
    $name = "$Id $($script:FixKinds[$Id].Name)"
    Write-Title $name
    $waiting = @(Get-FixRowsOf -Rows $Rows -Id $Id -Waiting | ForEach-Object { "$($_.Name) ($($_.State))" })
    if ($waiting.Count -gt 0) {
        Write-Line 'WARN' ("Not listed: $($waiting -join ', '). The setting can change only on a VM that is running or off: start it or turn " +
            'it off first, then choose this helper again.')
    }
    if ($mine.Count -eq 0) { Write-Line 'OK' 'No VM of the cluster has this issue now.'; return 0 }
    $picked = @(Read-FixVMs -Rows $mine)
    if ($picked.Count -eq 0) { Write-Line 'INFO' 'No VM was chosen. Nothing was changed.'; return 0 }
    Set-HelperTask
    $steps = @($picked | ForEach-Object { New-FixStep -Id $Id -Row $_ })
    $run = Invoke-FlowSteps -Title $name -Steps $steps -Ctx @{ Exit = $null; Said = ''; Cfg = $Cfg }
    $failed = @($run.Rows | Where-Object { $_.Result -eq 'FAIL' }).Count
    if ($run.Exit -eq 0 -and $failed -gt 0) { return 3 }
    return $run.Exit
}

# Reads the link and the VMs for the page. Returns @{ Rows; Code }: Code is the exit code when the
# page cannot be shown (no cluster is named, or it could not be read).
function Read-FixPage {
    param($Cfg)
    if (-not $Cfg.ClusterName) {
        Write-Line 'FAIL' 'No cluster is named yet: step 2 names it and makes the link. Nothing was changed.'
        return @{ Rows = @(); Code = 1 }
    }
    $link = Get-ClusterLink -Cfg $Cfg -Running ((Get-HyperVRoleState) -eq 'Running')
    if ($link.Error) {
        Write-Line 'FAIL' "The cluster $($Cfg.ClusterName) could not be read: $($link.Error). Nothing was changed."
        return @{ Rows = @(); Code = 1 }
    }
    Write-Line 'INFO' 'Reading the VMs on the nodes ...'
    $read = Read-FixRows -Link $link
    foreach ($node in @($read.Unread)) { Write-Line 'WARN' "The VMs of this node could not be read, and none of them is listed: $node." }
    return @{ Rows = @($read.Rows); Code = $null }
}

# Helper F. Returns the exit code of the last helper that ran (0 when none ran). A look at its list is no use of it (Set-HelperIdle), and
# changes nothing of how a fix before it ended (Get-HelperPageCode).
function Invoke-FixIssues {
    param($Cfg)
    Set-HelperIdle
    Write-Title 'Fix issues - helpers for what the report found on the VMs'
    Write-Explain 'Each helper changes one thing on one VM of the cluster, on the node that holds it, after it said what it does, why,',
        'what the risk is (a restart of the VM, something that cannot be taken back) and asked. No cluster node is changed.'
    if (Test-HyperVMissing) { return 1 }
    $code = 0
    while ($true) {
        $page = Read-FixPage -Cfg $Cfg
        if ($null -ne $page.Code) { return $page.Code }
        Write-FixList -Rows $page.Rows
        Write-FixNoHelper -Rows $page.Rows
        if (-not (Test-CanAsk)) { return $code }
        $id = Read-FixKind
        if (-not $id) { return $code }
        $had = $script:HelperTasks
        $code = Get-HelperPageCode -Was $code -Had $had -Now ([int](Invoke-FixKind -Id $id -Rows $page.Rows -Cfg $Cfg))
    }
}
