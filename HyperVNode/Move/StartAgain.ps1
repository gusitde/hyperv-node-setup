# A VM that ran is never left off because one order to start it failed. A move by copy shuts a VM down for hours; when the network or a node is gone
# for a moment just as it is started again (at its old place after a copy that failed, or at its new place), the order is given again every minute.
# With a person at the window for some minutes, then the line names the VM. In a run that one yes covers (step 16) nobody is there, and nothing else
# waits for it, for the run ends after this VM: then for days ($Cfg.StartTries).

# How often a start is ordered, and the seconds between two orders.
$script:MoveStartAgain = @{ Tries = 5; Seconds = 60 }

# Starts the VM that $Read finds ($Vm: the one of before, when it cannot be read now), until it runs or the tries are used up. Before each order its
# state is read: somebody can have started it meanwhile. Returns @{ Ran; Why }: Ran when it ran already at the first look; Why is the last error, or ''
# when it is started.
function Start-MoveVMAgain {
    param($Cfg, [string]$Name, [scriptblock]$Read, $Vm = $null)
    $tries = [int]$Cfg.StartTries
    if ($tries -le 0) { $tries = [int]$script:MoveStartAgain.Tries }
    for ($i = 1; $true; $i++) {
        try {
            $now = $null
            try { $now = & $Read } catch { if (-not $Vm) { throw } }
            if ("$($now.State)" -eq 'Running') { return @{ Ran = ($i -eq 1); Why = '' } }
            if (-not $now) { $now = $Vm }
            Start-VM -VM $now -ErrorAction Stop
            return @{ Ran = $false; Why = '' }
        }
        catch { $why = (Get-MoveErrorLine $_).TrimEnd('.') }
        if ($i -ge $tries) { return @{ Ran = $false; Why = $why } }
        if ($i -eq 1) { Write-Line 'WARN' "$Name is off and could not be started again yet: $why. It is tried again every minute, $tries times at most." }
        elseif ($i % 60 -eq 0) { Write-Line 'WARN' "$Name is still off after $i tries: $why. It goes on." }
        Start-Sleep -Seconds $script:MoveStartAgain.Seconds
    }
}
