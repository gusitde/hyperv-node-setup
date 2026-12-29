# After the tasks of one VM: where it is now, read on every node of both clusters and on this server; the entry of
# the record closed with how it ended; and its line for the end of the run. A VM whose role was removed for a move
# that did not happen is never left without the care of its cluster in silence: the task that puts it back is
# asked at once, and done at once in a run that one yes covers.

# How the tasks of a VM ended, in words, from their rows: '' when none failed and none was stopped.
function Get-AcrossFlowWord {
    param([object[]]$Rows)
    $fail = @($Rows | Where-Object { $_ -and "$($_.Result)" -eq 'FAIL' })[0]
    if ($fail) { return "task $($fail.Id) failed: $($fail.Detail)" }
    $stop = @($Rows | Where-Object { $_ -and "$($_.Result)" -eq 'STOP' })[0]
    if ($stop -and $stop.Found) { return 'its check found what stops the move' }
    if ($stop) { return "stopped at task $($stop.Id) by an answer" }
    return ''
}

# One VM in the results of a run: its name, where it is now, how it ended (Kind: moved; left, moved and without the care
# of its new cluster, without its network, or still off because of a run that was cut off; no, not moved and nothing wrong;
# failed), the words, the seconds it was away, and the reasons that task V.1 found against its move (Why: the list at the
# end of the run names them).
function Add-AcrossResult {
    param($Run, [string]$Name, [string]$On, [string]$Kind, [string]$Text, [int]$Seconds = 0, [string[]]$Why = @())
    $Run.Results = @($Run.Results) + @(@{ Name = $Name; On = $On; Kind = $Kind; Text = $Text; Seconds = $Seconds; Why = @($Why) })
}

# Task R.1: back under the care of the cluster that the VM did not leave.
function New-AcrossPutBackStep {
    param($Ctx)
    $from = "$($Ctx.Scan.From.Name)"
    $step = @{ Id = 'R.1'; Name = "Back under the care of $from"; Changes = 'clustervm'; Again = $true; Ask = "Put $($Ctx.Name) back under the care of ${from}?"
        Covered = [bool]$Ctx.OneYes
        Command = "Add-ClusterVirtualMachineRole -Cluster $(ConvertTo-QuotedLiteral "$($Ctx.Scan.From.Address)") -VMId $(ConvertTo-QuotedLiteral $Ctx.Id)"
        What = @("makes the cluster role of $($Ctx.Name) in $from again, under the name it had. The VM is not stopped by this.")
        Why = @("$(Get-AcrossRoleWhy -Ctx $Ctx): without a role $from does not start it again when its node fails.")
        Risk = @('the role gets the defaults of the cluster: priority, preferred owners and the failover settings are set again by hand.',
            'After the task, the wizard names each of them that the new role does not carry over.') + @(Get-AcrossTwiceRisk -Where $Ctx.Where) }
    $step.Action = { param($c, $s) Add-ClusterVMRole -Cluster "$($c.Scan.From.Address)" -Id $c.Id -Name (Get-AcrossRoleName -Ctx $c) }
    $step.Check = { param($c, $s) Test-AcrossPutBack -Ctx $c }
    return (New-FlowStep @step)
}

# Reads task R.1 back: the cluster that the VM is on has a role for it again. What it lacks of the old one is said.
function Test-AcrossPutBack {
    param($Ctx)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    $role = Get-MoveRoleState -Cluster "$($Ctx.Scan.From.Address)" -Id $Ctx.Id -Vm $vm
    if ("$($role.State)" -eq 'role') { Write-AcrossNotSet -Ctx $Ctx -Group $role.Group }
    $good = "$($Ctx.Scan.From.Name) cares for $($Ctx.Name) again: its role '$($role.Group.Name)' is $($role.Group.State)"
    return (New-StepCheck -Ok ("$($role.State)" -eq 'role') -Good $good -Bad "$($Ctx.Name) has no cluster role in $($Ctx.Scan.From.Name) ($($role.Why))")
}

# Task V.2 gave the order to remove the role and got an error for an answer, and the cluster does not say now whether the role is there: that
# is said, with where to look, and returned as the end of the VM's line. Nobody calls such a VM cared for.
function Write-AcrossCareUnknown {
    param($Ctx, [string]$Why)
    $from = "$($Ctx.Scan.From.Name)"
    $said = "whether $from still cares for it is not known: task V.2 ordered the removal of its role, and its roles could not be read after that"
    if ($Why) { $said += " ($("$Why".TrimEnd('.')))" }
    $look = "Look for its role in the cluster: without one $from does not start it again when its node fails"
    Write-Line 'WARN' "$($Ctx.Name) is on $($Ctx.Node.Name); $said. $look."
    return "; $said"
}

# For a VM that is still on its node after its role was removed, by this run or by an earlier one that was cut off: reads
# its role, and when it has none, says so and asks task R.1 at once. Returns the end of its result: '' when it has its role, else what became of it.
function Restore-AcrossCare {
    param($Ctx)
    if (-not $Ctx.RoleRemoved -and -not $Ctx.RoleLost) { return '' }
    $from = "$($Ctx.Scan.From.Name)"
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)"
    $role = Get-MoveRoleState -Cluster "$($Ctx.Scan.From.Address)" -Id $Ctx.Id -Vm $vm
    if ("$($role.State)" -eq 'role') { return '' }
    if ("$($role.State)" -ne 'none' -and -not $Ctx.RoleGone -and -not $Ctx.RoleLost) { return (Write-AcrossCareUnknown -Ctx $Ctx -Why "$($role.Why)") }
    Write-Line 'WARN' "$($Ctx.Name) is on $($Ctx.Node.Name) WITHOUT the care of ${from}: $(Get-AcrossRoleWhy -Ctx $Ctx)."
    $flow = Invoke-FlowSteps -Title "Put $($Ctx.Name) back under the care of $from" -Steps @(New-AcrossPutBackStep -Ctx $Ctx) -Ctx $Ctx
    if ([int]$flow.Exit -eq 0) { return "; it is back under the care of $from$(Get-AcrossNotSetEnd -Ctx $Ctx)" }
    return "; it is left on $($Ctx.Node.Name) WITHOUT the care of $from"
}

# The end of the line of a VM whose new cluster role lacks what its old one carried, or ''. With a list of many VMs
# this is the place where the administrator reads what is left to set, VM by VM.
function Get-AcrossNotSetEnd {
    param($Ctx)
    $items = @($Ctx.NotSet | Where-Object { $_ })
    if ($items.Count -eq 0) { return '' }
    return "; to be set again on its role by hand: $($items -join ', ')"
}

# The VM is on the node that took it, and nowhere else. Old disk files that are still on the node it came from (task
# V.7 was answered no, or did not come up) are named in its line and in its entry of the record.
function Close-AcrossMoved {
    param($Run, $Ctx, [string]$Word)
    $text = 'moved by copy (it was off)'
    if ($Ctx.StateBefore -eq 'Running') { $text = "moved by copy (it was away for $(Format-StepTime -Seconds $Ctx.Seconds))" }
    $kind = 'moved'
    if (-not $Ctx.CareOn) { $text += "; it is WITHOUT the care of $($Ctx.Scan.To.Name)"; $kind = 'left' }
    $text += Get-AcrossNetEnd -Ctx $Ctx
    if ("$($Ctx.NetLost)") { $kind = 'left' }
    $off = Get-AcrossOffEnd -Ctx $Ctx
    if ($off) { $text += $off; $kind = 'left' }
    $text += Get-AcrossNotSetEnd -Ctx $Ctx
    if ($Word) { $text += "; $Word"; $kind = 'failed' }
    # no task read the old disk files (task V.3 failed once the VM was off its node): the plan names what was kept
    $kept = @($Ctx.KeptLeft | Where-Object { $_ })
    if ($null -eq $Ctx.KeptLeft) { $kept = @($Ctx.Plan.Kept | Where-Object { $_ }) }
    $at = @("$($Ctx.OldAt)", "$($Ctx.Node.Name)" | Where-Object { $_ })[0]
    if ($kept.Count -gt 0) { $text += "; its old disk files stay on ${at}: $($kept -join '; ')" }
    $text += Get-MoveOthersText -Others $Ctx.Where.Unasked
    if ($Ctx.Entry) { $null = Close-AcrossEntry -Entry $Ctx.Entry -Result $text -Seconds $Ctx.Seconds -Kept $kept -Sum $Ctx.Sum }
    $Run.Scan.Moved = @($Run.Scan.Moved) + @("$($Ctx.Id)")
    Add-AcrossResult -Run $Run -Name $Ctx.Name -On "$($Ctx.Scan.Node.Name)" -Kind $kind -Text $text -Seconds $Ctx.Seconds
}

# The VM is on the node it was on, and nowhere else: it was not moved. A task that failed makes it a failure; a
# role that was removed is put back, or said. What an earlier run did to the VM is said too, and fails no other VM. In a run that one
# yes covers a VM that an earlier run took down is started again where it is: nobody is there to do it.
# $Open: why its entry in the record stays open (Get-AcrossOpenEnd), or ''.
function Close-AcrossStayed {
    param($Run, $Ctx, [string]$Word, [string]$Open = '')
    if (-not $Word -and $Ctx.Sync -and $Ctx.Sync.Full) { $Word = "its copy was given up: $($Ctx.Sync.Full)" }
    $text = 'not moved'
    if ($Word) { $text = "not moved: $Word" }
    $kind = 'no'
    if ($Word -like 'task * failed*') { $kind = 'failed' }
    $care = Restore-AcrossCare -Ctx $Ctx
    if ($care -like '*WITHOUT*' -and $Ctx.RoleRemoved) { $kind = 'failed' }
    if ($Ctx.OneYes) { $care += Start-AcrossCutOff -Ctx $Ctx }
    $off = Get-AcrossSyncOffEnd -Ctx $Ctx
    if ($off) { $kind = 'failed' }
    $text += $care + $off + (Get-AcrossOffEnd -Ctx $Ctx) + (Get-MoveOthersText -Others $Ctx.Where.Unasked) + $Open
    if ($Ctx.Entry -and -not $Open) { $null = Close-AcrossEntry -Entry $Ctx.Entry -Result $text }
    Add-AcrossResult -Run $Run -Name $Ctx.Name -On "$($Ctx.Node.Name)" -Kind $kind -Text $text -Why @($Ctx.Reasons)
}

# Why the end of a move is not known although the VM was found on one node, as the end of its line, or '': task V.3 had begun, no
# read showed the VM moved, and one of the two nodes of that move was not asked now: it went down in the middle of it, say. The VM
# may be registered on that node too. Its entry stays open then: the next scan asks both nodes before the VM is offered again.
function Get-AcrossOpenEnd {
    param($Ctx, $Where)
    if (-not $Ctx.Started -or $Ctx.Moved) { return '' }
    $ends = @("$($Ctx.Node.Name)", "$($Ctx.Scan.Node.Name)")
    $mute = @($Where.Unasked | Where-Object { $_ -and $ends -contains "$($_.Name)" } | ForEach-Object { "$($_.Name)" })
    if ($mute.Count -eq 0) { return '' }
    return "; its entry in the record stays open: the next scan of this step asks $($mute -join ' and ') whether it is there too"
}

# After the tasks of one VM: its place decides. On the node that took it alone: moved. On the node it was on alone:
# not moved. Anything else (two places, none, or a node that could not be asked) is said in a WARN line, and its
# entry stays open: the next scan reads it again before the VM is offered.
function Complete-AcrossVm {
    param($Run, $Ctx, $Flow)
    $word = Get-AcrossFlowWord -Rows @($Flow.Rows)
    $where = Find-AcrossVm -Scan $Ctx.Scan -Id $Ctx.Id
    $Ctx.Where = $where
    $places = @(Get-MovePlaces -Where $where)
    $clear = ($places.Count -eq 1 -and @($where.Unread).Count -eq 0)
    $open = Get-AcrossOpenEnd -Ctx $Ctx -Where $where
    if ($clear -and -not $open -and "$($places[0])" -eq "$($Ctx.Scan.Node.Name)") { Close-AcrossMoved -Run $Run -Ctx $Ctx -Word $word; return }
    if ($clear -and "$($places[0])" -eq "$($Ctx.Node.Name)") { Close-AcrossStayed -Run $Run -Ctx $Ctx -Word $word -Open $open; return }
    if ($Ctx.Entry -and -not $open) { $open = '; its entry in the record stays open' }
    if ($Ctx.WhileOn -and $Ctx.RoleRemoved) { $open += "; its cluster role in $($Ctx.Scan.From.Name) was removed by task V.2" }
    $said = "$($Ctx.Name) is $(Get-MoveWhereText -Where $where)$(Get-AcrossMuteEnd -Where $where)$open"
    Write-Line 'WARN' "$said. Look for it before anything else is done with it."
    $kind = 'no'
    if ($Ctx.RoleRemoved -or $Ctx.Started -or $places.Count -gt 1) { $kind = 'failed' }
    $text = (@($word, $said) | Where-Object { $_ }) -join '; '
    Add-AcrossResult -Run $Run -Name $Ctx.Name -On '?' -Kind $kind -Text $text
}
