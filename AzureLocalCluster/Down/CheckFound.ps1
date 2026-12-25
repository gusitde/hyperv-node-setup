# Task 17.1: the lines T-3 and T-5, and the one question about VMs. No VM of the customer may be on the old cluster any more, and every VM
# that a list names must be somewhere. A VM is called nowhere only when every place was asked. It is given up only by a person who types its name:
# the old cluster may hold the last files of it.

# The parts of the old cluster whose VMs are not known, as sentences. A server whose silence is explained is none of them.
function Get-DownCheckOldDark {
    param($Look)
    if ($Look.Old.Why) { "$($Look.Old.Name) could not be read ($($Look.Old.Why))"; return }
    if ($Look.Old.InsideWhy) { "the roles of $($Look.Old.Name) could not be read ($($Look.Old.InsideWhy))" }
    foreach ($node in @($Look.Nodes | Where-Object { -not $_.Explained })) {
        $server = @($Look.Old.Servers | Where-Object { $_.Name -eq $node.Name })[0]
        if (-not $node.Read) { "$($node.Name) was not read ($($server.Why))" }
        elseif ($server.Facts.Problems.Vms) { "the VMs of $($node.Name) could not be read ($($server.Facts.Problems.Vms))" }
    }
}

# The same of the new cluster and of this server.
function Get-DownCheckNewDark {
    param($Look)
    if (-not $Look.Here.Read) { "the VMs of this server could not be read ($($Look.Here.Why))" }
    if ($Look.New.Why) { "$($Look.New.Name) could not be read ($($Look.New.Why))"; return }
    if ($Look.New.InsideWhy) { "the roles of $($Look.New.Name) could not be read ($($Look.New.InsideWhy))" }
    foreach ($server in @($Look.New.Servers | Where-Object { -not $_.Read })) { "$($server.Name) of $($Look.New.Name) was not read ($($server.Why))" }
}

# A VM on the old cluster in words: its name, its state, and whether it is somewhere else as well.
function Get-DownCheckStillText {
    param($Look, $Vm)
    $state = "$($Vm.State)".ToLowerInvariant()
    if ($Vm.Hidden) { $state = "its role is $state" }
    $twin = @($Look.Seen | Where-Object { $Vm.Id -and $_.Id -eq $Vm.Id -and $_.Where -ne 'old' })[0]
    if ($twin) { $state += ", and the same VM is on $($twin.On) as well" }
    return "$($Vm.Name) ($state)"
}

# T-3. A VM with a name like one of the system itself does not stand here but in T-10: only its owner can say what it is.
function Get-DownCheckEmptyLine {
    param($Look)
    $still = @($Look.Seen | Where-Object { $_.Where -eq 'old' -and -not (Test-PlatformVMName -Name $_.Name) })
    $wrong = @()
    foreach ($on in @($still | ForEach-Object { $_.On } | Sort-Object -Unique)) {
        $names = @($still | Where-Object { $_.On -eq $on } | ForEach-Object { Get-DownCheckStillText -Look $Look -Vm $_ })
        $place = $on
        if (-not $place) { $place = $Look.Old.Name }
        $wrong += "on ${place}: $($names -join ', ')"
    }
    $read = @($Look.Nodes | Where-Object { $_.Read } | ForEach-Object { $_.Name }) -join ', '
    $do = 'Move each of them (steps 5 and 16), or remove it when nobody needs it, and choose this step again. Never start one here that is on ' +
        'another server as well: two copies of one VM would run.'
    $good = "no VM of yours is on $read, also none whose role is stopped"
    return (Get-DownCheckLine -Id 'T-3' -Wrong $wrong -Open @(Get-DownCheckOldDark -Look $Look) -Good $good -Do $do)
}

# What is known of a VM that was found nowhere, as one sentence: which lists name it, where it was last, and a VM of the same name with
# another id, which can be a copy that a backup or another tool made.
function Get-DownCheckLostText {
    param($Look, $Vm)
    $text = "$($Vm.Name) is found nowhere"
    if ($Vm.Id -and $Vm.Name -ne $Vm.Id) { $text += " by its id $($Vm.Id)" }
    $text += " (named by $(@($Vm.From) -join ', ')"
    if ($Vm.Last) { $text += "; $($Vm.Last)" }
    $twin = @($Look.Seen | Where-Object { $Vm.Id -and @($Vm.Names) -contains $_.Name })[0]
    if ($twin) { $text += "; a VM of that name with another id is on $($twin.On)" }
    return "$text)"
}

# Asks for each VM that was found nowhere whether it is given up: its name is typed. The first one that is not given up ends the questions:
# the step stops for it. What was typed is kept with the time and the account, for this run.
function Read-DownCheckLetGo {
    param($Look, $Check)
    foreach ($vm in @($Look.Vms | Where-Object { $_.Where -eq 'nowhere' })) {
        $asked = "It is not on this server, not on $($Look.New.Name) and not on $($Look.Old.Name)."
        Write-ChapterTwoWrapped -Status 'WARN' -Text "$(Get-DownCheckLostText -Look $Look -Vm $vm). $asked"
        $ask = "Give up $($vm.Name)? Files of it that are still on $($Look.Old.Name) are then erased with its servers."
        if (-not (Read-TypedWord -Question $ask -Hint "the name of the VM ($($vm.Name))" -Word $vm.Name)) { return }
        $Check.LetGo[$vm.Key] = @{ Name = $vm.Name; At = (Get-ChapterTwoDrainNow); By = (Get-CurrentAccount) }
        $vm.Where = 'given up'
        Write-ChapterTwoWrapped -Status 'WARN' -Text "$($vm.Name) is given up by $($Check.LetGo[$vm.Key].By), $($Check.LetGo[$vm.Key].At)."
    }
}

# How many VMs the lists name, and where they are: @{ All; New; Here; Old; Given; Open }.
function Get-DownCheckSum {
    param([object[]]$Vms)
    $count = { param($where) @($Vms | Where-Object { $_ -and $_.Where -eq $where }).Count }
    return @{ All = @($Vms | Where-Object { $_ }).Count; New = (& $count 'new'); Here = (& $count 'loaner'); Old = (& $count 'old')
        Given = (& $count 'given up'); Open = ((& $count 'nowhere') + (& $count '')) }
}

# T-5. Every VM that is missing is named: none of them is ever left out of the text.
function Get-DownCheckFoundLine {
    param($Look, $Check)
    $sum = Get-DownCheckSum -Vms $Look.Vms
    $lost = @($Look.Vms | Where-Object { $_.Where -eq 'nowhere' } | ForEach-Object { Get-DownCheckLostText -Look $Look -Vm $_ })
    $open = @($Look.Files.Doubts)
    $unseen = @($Look.Vms | Where-Object { -not $_.Where } | ForEach-Object { $_.Name })
    if ($unseen.Count -gt 0) { $open += "not found, and not every place could be asked ($($Look.Dark -join '; ')): $($unseen -join ', ')" }
    $good = "$($sum.All - $sum.Open - $sum.Given) of $($sum.All) VM(s) are found: $($sum.New) on $($Look.New.Name), $($sum.Here) on this server"
    if ($sum.Old -gt 0) { $good += ", $($sum.Old) still on $($Look.Old.Name)" }
    foreach ($vm in @($Look.Vms | Where-Object { $_.Where -eq 'given up' })) {
        $good += "; $($vm.Name) was given up by $($Check.LetGo[$vm.Key].By), $($Check.LetGo[$vm.Key].At)"
    }
    if ($sum.All -eq 0) { $good = 'no list names a VM' }
    $do = 'Look for it: its files can still be on a volume of the old cluster, or in a backup. When it is gone on purpose, choose this step again and type ' +
        'its name where it is asked. A record that cannot be used is moved aside when it holds nothing of this work.'
    return (Get-DownCheckLine -Id 'T-5' -Wrong $lost -Open $open -Good $good -Do $do)
}
