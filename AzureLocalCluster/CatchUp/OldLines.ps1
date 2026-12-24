# The lines of the old cluster (K-1 and K-2 of task CU.3), and what they need: the sums over a list of VMs, and the sentences for what
# could not be read. The tasks after it use the sums and the sentences too: what nobody read is never added up as nothing.

$script:CatchUpOldTexts = @{ 'K-1' = 'Every server of the old cluster is up, or its absence is explained'
    'K-2' = 'Every VM of the old cluster is read' }

# One line of the catch-up with its result.
function Get-CatchUpLine {
    param([string]$Id, [string]$Text, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $Text -Result $Result -Found $Found -Do $Do)
}

# The sum of one figure over a list of VMs.
function Get-CatchUpSum {
    param([object[]]$Rows, [string]$Key)
    $sum = [double]0
    foreach ($row in @($Rows | Where-Object { $_ })) { $sum += [double]$row.$Key }
    return [math]::Round($sum, 1)
}

# What a list of VMs comes to, in words: how many, how many of them run, the memory of those, and their files on disk.
function Get-CatchUpSumText {
    param([object[]]$Rows)
    $all = @($Rows | Where-Object { $_ })
    $run = @($all | Where-Object { $_.running })
    $memory = Format-GB (Get-CatchUpSum -Rows $run -Key 'memNeedGB')
    return "$($all.Count) VM(s), $($run.Count) of them run with $memory of memory; $(Format-GB (Get-CatchUpSum -Rows $all -Key 'usedGB')) on disk"
}

# The VMs whose size on disk could not be read, as a sentence without its full stop, or nothing: their files are not in any sum.
function Get-CatchUpUnsized {
    param([object[]]$Rows)
    $names = @($Rows | Where-Object { $_ -and $null -eq $_.usedGB } | ForEach-Object { "$($_.name)" })
    if ($names.Count -gt 0) { "the size of $(Get-FirewallFew -Items $names) could not be read" }
}

# What of the old cluster could not be read, one sentence each without its full stop: none of it may count as empty.
function Get-CatchUpBlind {
    param($Old)
    if ($Old.Why) { return "$($Old.Name) could not be read ($($Old.Why))" }
    foreach ($name in @($Old.Problems.Keys | Sort-Object)) { "the VMs of $name could not be read ($($Old.Problems[$name]))" }
    foreach ($name in @($Old.Dark | Where-Object { $_ })) { "$name is down, and what is on it was not read" }
    if ($Old.Inside.Why) { "whether a stopped role hides a VM could not be read ($($Old.Inside.Why))" }
}

# What the VMs that no server shows are, as a sentence without its full stop, or nothing.
function Get-CatchUpHiddenText {
    param($Old)
    $names = @($Old.Hidden | Where-Object { $_ })
    if ($names.Count -gt 0) { "no server shows the VM of $($names.Count) role(s) of $($Old.Name): $(Get-FirewallFew -Items $names -Show 8)" }
}

# What K-1 says of one server: @{ Said; Do }. Do is '' when the server is up, or when it is known why it is not.
function Get-CatchUpServerSaid {
    param($Seen, $Old, $Node)
    $name = "$($Node.Name)"
    $state = "$($Node.State)".ToLowerInvariant()
    if ($state -eq 'up') { return @{ Said = "$name is up"; Do = '' } }
    $why = Get-CatchUpGoneWhy -Seen $Seen -Old $Old -Name $name
    $vms = @($Old.Rows | Where-Object { "$($_.computer)" -eq $name }).Count
    $empty = ($vms -eq 0 -and -not $Old.Problems[$name])
    if ($why -and ($state -eq 'down' -or ($state -eq 'paused' -and $empty))) { return @{ Said = "$name is ${state}: $why"; Do = '' } }
    if ($state -eq 'paused') {
        $what = 'and this wizard did not pause it'
        if ($vms -gt 0) { $what = "with $vms VM(s) on it" }
        if ($Old.Problems[$name]) { $what = 'and its VMs could not be read' }
        return @{ Said = "$name is paused, $what"; Do = "Resume ${name}: step 16 uses no server that is paused." }
    }
    return @{ Said = "$name is $state"; Do = "Bring $name up again, or find out why it is not: a VM that has its files or its role there is not in this list." }
}

# K-1: every server is up, or it is known why it is not.
function Get-CatchUpServersLine {
    param($Seen, $Old)
    $line = @{ Id = 'K-1'; Text = $script:CatchUpOldTexts['K-1'] }
    if ($Old.Why) {
        $do = 'Set right what the reason says, then choose C again: until then nobody knows what is left on it.'
        return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "$($Old.Name) could not be read: $($Old.Why)" -Do $do)
    }
    $all = @($Old.Cluster.Nodes | ForEach-Object { Get-CatchUpServerSaid -Seen $Seen -Old $Old -Node $_ })
    $found = @($all | ForEach-Object { $_.Said }) -join '; '
    $do = @($all | ForEach-Object { $_.Do } | Where-Object { $_ }) -join ' '
    if (-not $do) { return (Get-CatchUpLine @line -Result 'OK' -Found $found) }
    return (Get-CatchUpLine @line -Result 'MISSING' -Found $found -Do $do)
}

# K-2: every VM is read. A VM that no server shows stands here by the name of its role.
function Get-CatchUpVmsLine {
    param($Old)
    $line = @{ Id = 'K-2'; Text = $script:CatchUpOldTexts['K-2'] }
    if ($Old.Why) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "$($Old.Name) could not be read" -Do 'Read line K-1.') }
    $hidden = @(Get-CatchUpHiddenText -Old $Old)
    $blind = @(@(Get-CatchUpBlind -Old $Old) + @(Get-CatchUpUnsized -Rows $Old.Rows) | Where-Object { $_ })
    $found = @(@(Get-CatchUpSumText -Rows $Old.Rows) + $hidden + $blind | Where-Object { $_ }) -join '; '
    $start = "Start each of these roles on $($Old.Name), so that its VM shows again, then choose C again. A VM that nobody sees is not moved."
    if ($hidden.Count -gt 0) { return (Get-CatchUpLine @line -Result 'MISSING' -Found $found -Do $start) }
    if ($blind.Count -gt 0) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found $found -Do 'Set right what the reason says, then choose C again.') }
    return (Get-CatchUpLine @line -Result 'OK' -Found $found)
}
