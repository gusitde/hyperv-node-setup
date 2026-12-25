# Helpers of the tests of the last looks at the source of a move by copy (Move.CopyNow.Tests.ps1, Move.CopyLook.Tests.ps1). The files are real
# files in the temp folder of the test (Extra.MoveKeep.ps1): AZL-N1 is the source, this server the destination. Names start with HVNow.
# Fictional names only. ASCII only.

$global:HVNowCfg = @{ SettleSeconds = 0; PollSeconds = 1; GuestStopMinutes = 1; CopyVerify = 'hash' }

# The VM at its source is an object whose state a test changes. At the destination there is one once the copy was taken in. Owner: what the owner
# of the VM does while the copy of its last disk is read back; nothing holds its files at that moment. OnImport: right after the copy was
# taken in. OnRead: while a disk is read once more at its source; Read counts those. Fails: what the source says instead of an answer.
# Lose: how many of the next questions for the disks of the VM get no answer. Did: what the run did, in its order. Disks: the files that
# the VM stands on at its source. Slept: how often the run waited; after as many waits as Wakes says the source answers again. Refuses: how
# the order to take the VM off its source ends. HVNowAway: how a person takes the copy away.
function global:Set-HVNowWorld {
    param([string]$State = 'Off')
    Initialize-HVKeep
    $global:HVNowAway = "Get-VM -Id '$($global:HVKeepId)' | Remove-VM -Force; then delete the folder V:\Hyper-V\APP-VM-01"
    $vm = [pscustomobject]@{ Name = 'APP-VM-01'; State = $State; Heartbeat = 'OkApplicationsHealthy' }
    $global:HVNow = @{ Vm = $vm; There = $null; Did = @(); Owner = { }; OnImport = { }; OnRead = { }; Read = 0; Fails = ''; Lose = 0; Refuses = ''
        Disks = @($global:HVKeepDisks); Slept = 0; Wakes = 0 }
    Set-HVNowReads
    Mock Test-MoveCopyShutdown { $true }
    Mock Send-MoveCopyStop { $global:HVNow.Vm.State = 'Off'; $global:HVNow.Did += 'shut down' }
    Mock Import-MoveCopy {
        $global:HVNow.Did += 'taken in'
        $global:HVNow.There = [pscustomobject]@{ Name = 'APP-VM-01'; State = 'Off'; Heartbeat = '' }
        $null = & $global:HVNow.OnImport
    }
    Mock Start-VM { $global:HVNow.Did += 'started' }
    Mock Start-MoveCopyVM { $global:HVNow.Did += 'started here' }
    Mock Remove-VM { Invoke-HVNowRemoval }
    Mock Write-Progress { $null = & $global:HVNow.Owner } -ParameterFilter { $Completed -and "$Activity" -like 'Reading the copy of APP-VM-01-data.vhdx back*' }
    Mock Write-Progress { $global:HVNow.Read++; $null = & $global:HVNow.OnRead } -ParameterFilter { $Completed -and "$Activity" -like 'Reading * again*' }
}

# The order to take the VM off its source, by Refuses: '' it is done; 'and stays', 'and runs' (its owner starts it at that moment), 'and is gone' end
# with an error; after 'and is silent' the VM is gone, after 'and keeps silent' it is still there, and the source says nothing more; after
# 'and goes late' the VM is seen once more, and gone then.
function global:Invoke-HVNowRemoval {
    $how = $global:HVNow.Refuses
    $global:HVNow.Did += 'off the source'
    if ($how -eq 'and goes late') { $global:HVNow.Late = $global:HVNow.Vm }
    if ($how -eq 'and runs') { $global:HVNow.Vm.State = 'Running' }
    elseif ($how -notin 'and stays', 'and keeps silent') { $global:HVNow.Vm = $null }
    if ($how -like '*silent') { $global:HVNow.Fails = 'The RPC server is unavailable.' }
    if ($how) { throw 'The operation failed.' }
}

# What the two servers answer when they are read, and the waits between two questions.
function global:Set-HVNowReads {
    Mock Get-MoveDiskFiles {
        if ($global:HVNow.Lose -gt 0) { $global:HVNow.Lose--; throw 'The network path was not found.' }
        @($global:HVNow.Disks | ForEach-Object { @{ Path = $_; Parents = @() } })
    }
    Mock Start-Sleep { $global:HVNow.Slept++; if ($global:HVNow.Slept -eq $global:HVNow.Wakes) { $global:HVNow.Fails = '' } }
    Mock Get-MoveVM {
        if ("$Fqdn" -ne $global:HVKeepNode) { return $global:HVNow.There }
        if ($global:HVNow.Fails) { throw $global:HVNow.Fails }
        if ($global:HVNow.Late) { $late = $global:HVNow.Late; $global:HVNow.Late = $null; return $late }
        return $global:HVNow.Vm
    }
    Mock Get-MovePlannedVM { }
}

# One move of APP-VM-01 from AZL-N1 to this server. Returns its error, or 'moved'; the list of its files stays in $global:HVNowList.
function global:Invoke-HVNowMove {
    param([bool]$Keep = $true, [string]$StartAction = 'StartIfRunning')
    $plan = New-HVKeepPlan -Keep $Keep
    $plan.Row.startAction = $StartAction
    $global:HVNowList = @(New-HVKeepList -Plan $plan)
    try { $null = Invoke-MoveCopySteps -Plan $plan -Cfg $global:HVNowCfg -List $global:HVNowList -Run @{ Stage = '' } } catch { return "$_" }
    return 'moved'
}

# The real file that stands for a disk of the VM at its source, another time for it, and how many files are at the destination.
function global:Get-HVNowDisk { param([int]$Number = 1) return (Get-HVKeepOpen -Path $global:HVKeepDisks[$Number] -Fqdn $global:HVKeepNode) }
function global:Set-HVNowTime {
    param([int]$Number = 0, [int]$Minutes = 5)
    [System.IO.File]::SetLastWriteTimeUtc((Get-HVNowDisk -Number $Number), [DateTime]::UtcNow.AddMinutes($Minutes))
}
function global:Get-HVNowCopies { return @($global:HVNowList | Where-Object { [System.IO.File]::Exists($_.To) }).Count }
