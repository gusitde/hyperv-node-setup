# A VM that ran is never left off because one order to start it failed. A move by copy shuts a VM down for hours; when the network or a node is gone
# for a moment just as it is started again (at its old place after a copy that failed, or at its new place), the order is given again every minute.
# With a person at the window for some minutes, then the line names the VM. In a run that one yes covers (step 16) nobody is there, and nothing else
# waits for it, for the run ends after this VM: then for days ($Cfg.StartTries). In that time somebody can have brought the VM to work in another way:
# two of one VM must never run, so before every further order it is looked for on all computers of the run ($Cfg.Places).

# How often a start is ordered, and the seconds between two orders.
$script:MoveStartAgain = @{ Tries = 5; Seconds = 60 }

# The computers of $Places (Name, Fqdn; '' = this server) on which a VM with this id or this name runs now, by their names; not the VM itself at the place
# of the start ($But). $Other: the VM at the other end of its move, for a run that gives no places. A computer that does not answer is not named: who
# brought the VM to work again did so on one that answers.
function Get-MoveRunsAt {
    param([object[]]$Places, [string]$Id, [string]$Name, [string]$But, [scriptblock]$Other)
    if ($Other) { try { if ("$((& $Other).State)" -eq 'Running') { 'the other server of its move' } } catch { $null = $_ } }
    foreach ($place in @($Places | Where-Object { $_ })) {
        $ask = @{}
        if ("$($place.Fqdn)") { $ask.ComputerName = "$($place.Fqdn)" }
        $own = { "$($_.VMId)" -eq $Id -and "$($place.Fqdn)" -eq $But }
        try { $all = @(Get-VM @ask -ErrorAction Stop | Where-Object { "$($_.State)" -eq 'Running' -and -not (& $own) }) } catch { continue }
        if (@($all | Where-Object { "$($_.VMId)" -eq $Id -or "$($_.Name)" -eq $Name }).Count -gt 0) { "$($place.Name)" }
    }
}

# One order to start the VM that $Read finds ($Vm: the one of before, when it cannot be read now). Returns @{ Ran; Why }: Ran when it runs already;
# Why is the error, or ''.
function Invoke-MoveStartOnce {
    param([scriptblock]$Read, $Vm)
    try {
        $now = $null
        try { $now = & $Read } catch { if (-not $Vm) { throw } }
        if ("$($now.State)" -eq 'Running') { return @{ Ran = $true; Why = '' } }
        if (-not $now) { $now = $Vm }
        Start-VM -VM $now -ErrorAction Stop
        return @{ Ran = $false; Why = '' }
    }
    catch { return @{ Ran = $false; Why = (Get-MoveErrorLine $_).TrimEnd('.') } }
}

# Starts a VM until it runs or the tries are used up. $Vm and $Read: see Invoke-MoveStartOnce; $Id and $But: see Get-MoveRunsAt. Returns @{ Ran; Why; At }: Ran
# when it ran already at the first look; Why is the last error, or '' when it runs; At: where one runs that somebody else brought to work meanwhile.
function Start-MoveVMAgain {
    param($Cfg, [string]$Name, [scriptblock]$Read, $Vm = $null, [string]$Id, [string]$But, [int]$Tries = [int]$Cfg.StartTries, [scriptblock]$Other)
    if ($Tries -le 0) { $Tries = [int]$script:MoveStartAgain.Tries }
    $look = @{ Places = @($Cfg.Places); Id = $Id; Name = $Name; But = $But; Other = $Other }
    for ($i = 1; $true; $i++) {
        $one = Invoke-MoveStartOnce -Read $Read -Vm $Vm
        if (-not $one.Why) { return @{ Ran = ($one.Ran -and $i -eq 1); Why = ''; At = '' } }
        if ($i -ge $Tries) { return @{ Ran = $false; Why = $one.Why; At = '' } }
        if ($i -eq 1) {
            Write-Line 'WARN' "$Name is off and could not be started again yet: $($one.Why). It is tried again every minute, $Tries times at most."
            $before = @(Get-MoveRunsAt @look)
        }
        elseif ($i % 60 -eq 0) { Write-Line 'WARN' "$Name is still off after $i tries: $($one.Why). It goes on." }
        Start-Sleep -Seconds $script:MoveStartAgain.Seconds
        $at = @(Get-MoveRunsAt @look | Where-Object { $before -notcontains $_ })
        if ($at.Count -gt 0) { return @{ Ran = $false; Why = "one runs on $($at -join ', ') by now, and two must never run"; At = ($at -join ', ') } }
    }
}
