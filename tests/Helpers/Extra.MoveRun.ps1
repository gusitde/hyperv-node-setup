# The stand-in world of phase 5, part 9: a whole run of the phase, as an operator would drive it. ASCII only.
#
#   $exit = Start-HVMovePhase -Choice 2 -Mark 1 -Answers @('1')
#
# Choice is the number of the line of "What would you like to do?" (1 prove the path, 2 cluster to this server, 3 this server to the
# cluster, 4 back; while something is left half done the lines are different). Mark is the list of line numbers that the marking
# takes (1 to 9 and then a, b, ... of the console list); Answers are the typed answers of the questions that come after the choice
# and are numbers or words (the place: node, volume, switch); every other question is answered with Default ('yes').
# A run starts clean: the calls, the lines, the console and the recorded commands of phase 5 are emptied first.

# Empties what a run printed and called, and the commands of phase 5 that the world recorded.
function global:Clear-HVMoveRun {
    Clear-HVRun
    $global:HVWorld.MoveCalls = New-Object System.Collections.ArrayList
}

# The settings of a run of phase 5: the cluster of the world is named.
function global:New-HVMoveCfg {
    param([hashtable]$Extra = @{})
    $values = @{ ClusterName = "$($global:HVWorld.Cluster.Name)" }
    foreach ($k in $Extra.Keys) { $values[$k] = $Extra[$k] }
    return (New-HVCfg -Extra $values)
}

# Runs phase 5 once. -Choice 0 queues no choice (the run ends before it, or a flow is called by the test itself).
function global:Start-HVMovePhase {
    param([int]$Choice = 0, [int[]]$Mark = @(), [string[]]$Answers = @(), [string]$Default = 'yes', [hashtable]$Cfg = @{})
    Clear-HVMoveRun
    $first = @(); if ($Choice -gt 0) { $first = @("$Choice") }
    Set-HVAnswers (@($first) + @($Answers))
    Set-HVDefaultAnswer $Default
    if (@($Mark).Count -gt 0) {
        $global:HVCanReadKey = $true
        Set-HVKeys (@($Mark | ForEach-Object { Get-PortKey $_ }) + @('Enter'))
    }
    return (Get-HVExit (Invoke-PhaseMove -Cfg (New-HVMoveCfg -Extra $Cfg)))
}

# The names of the changing commands of the run, in the order they were called.
function global:Get-HVMoveChanges { return @(Get-HVChangeCalls) }

# The record of the moves as the product wrote it (parsed), or $null when there is no file.
function global:Read-HVMoveRecord {
    $path = Get-HVMoveRecordPath
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}
