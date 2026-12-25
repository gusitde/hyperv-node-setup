# The RAID page, a tool of the Tools page: the RAID drives of this server's own controller, shown,
# deleted and made through the server's iDRAC. It is for the time before step 1: the place for the
# VMs must be there before step 1 can mark it. A new RAID drive is left empty: step 1 makes the
# volume on it. The state is printed before and after every change, so the log holds both.

$script:RaidMenu = @('Delete a RAID drive (everything on it is erased)', 'Make a RAID drive from free disks',
    'Bring an empty RAID drive online in Windows (where Windows holds it offline)', 'Read the disks and the RAID drives again', 'Back')

# The controller of a disk or a RAID drive, from the state.
function Get-RaidControllerOf {
    param($State, $Item)
    return (@($State.Controllers | Where-Object { $_.Id -eq $Item.Controller }) | Select-Object -First 1)
}

# Why a controller is not changed by the wizard, or '': it must make the change at once, while the
# server runs. A controller that makes it only at a restart is left to the iDRAC's own page.
function Get-RaidControllerWhyNot {
    param($Controller)
    if (@($Controller.ApplyTimes) -contains 'Immediate') { return '' }
    return "the controller $($Controller.Id) makes such a change only at a restart of the server: use the iDRAC's own page for it"
}

# Sends a change to the iDRAC with the apply time named (at once). A firmware that does not take
# the apply time with that request says so (HTTP 400 or 501, naming the parameter) and changes
# nothing: it is then asked again without it, and makes the change when it does so by itself, which
# is at once on a controller that names Immediate (Wait-IdracJob says so when it is not).
function Send-RaidChange {
    param($Session, [string]$Method, [string]$Path, [hashtable]$Body = @{})
    $full = @{ '@Redfish.OperationApplyTime' = 'Immediate' } + $Body
    $answer = Invoke-IdracRequest -Session $Session -Method $Method -Path $Path -Body $full
    if ([int]$answer.Status -notin 400, 501 -or (Get-IdracSaid -Answer $answer) -notmatch 'OperationApplyTime') { return $answer }
    if ($Body.Count -eq 0) { return (Invoke-IdracRequest -Session $Session -Method $Method -Path $Path) }
    return (Invoke-IdracRequest -Session $Session -Method $Method -Path $Path -Body $Body)
}

# The record of deleted RAID drives, read for the page. Returns @{ Error; LeftOut }.
function Get-RaidPageRecord {
    $record = Read-RaidRecord
    return @{ Error = $record.Error; LeftOut = (Get-RaidLeftOut -Record $record) }
}

# The page: the state, then what to do, again until Back. Returns the exit code of the last
# thing that was done: a list that was only looked at changes none (Get-HelperPageCode).
function Invoke-RaidMenu {
    param($Cfg, $Session)
    $code = 0
    while (Test-CanAsk) {
        $state = Read-RaidState -Session $Session
        if (@($state.Controllers).Count -eq 0) { Write-Line 'INFO' 'The iDRAC shows no RAID controller in this server: there is nothing to do here.'; return 0 }
        $record = Get-RaidPageRecord
        if ($record.Error) { Write-Line 'WARN' "$($record.Error). No RAID drive is made until it can be read." }
        Show-RaidState -State $state -LeftOut $record.LeftOut
        $pick = Read-Choice -Question 'What would you like to do with the RAID drives?' -Options $script:RaidMenu
        $had = $script:HelperTasks
        $now = 0
        if ($pick -eq 0) { $now = [int]@(Invoke-RaidDelete -Cfg $Cfg -Session $Session -State $state)[-1] }
        elseif ($pick -eq 1) { $now = [int]@(Invoke-RaidMake -Cfg $Cfg -Session $Session -State $state)[-1] }
        elseif ($pick -eq 2) { $now = [int]@(Invoke-RaidOnline -Cfg $Cfg -State $state)[-1] }
        elseif ($pick -ne 3) { return $code }
        $code = Get-HelperPageCode -Was $code -Had $had -Now $now
    }
    return $code
}

# The entry of the Tools page. Returns the exit code: 0 done, 1 it cannot go on, 2 stopped by the
# operator, 3 a task failed.
function Invoke-RaidPage {
    param($Cfg)
    Write-Title 'RAID drives of this server (through its iDRAC)'
    Write-Explain @('For a Dell server with a RAID controller (PERC). The wizard signs in to the iDRAC of this server and shows',
        'its disks and RAID drives. A RAID drive is deleted or made only after the typed word yes.')
    if (Test-ThisIsClusterNode) { return 1 }
    if (Stop-AtOpenFolder -What 'The RAID page') { return 1 }
    if (-not (Test-CanAsk)) { Write-Line 'INFO' 'This session cannot ask: the RAID page needs a person at the console. Nothing was changed.'; return 1 }
    $session = Open-IdracSession -Cfg $Cfg
    if (-not $session) { return 1 }
    try { return (Invoke-RaidMenu -Cfg $Cfg -Session $session) }
    catch {
        Write-Line 'FAIL' "The RAID page stopped: $(("$($_.Exception.Message)" -split "`r?`n")[0])"
        return 3
    }
    finally { Close-IdracSession -Session $session }
}
