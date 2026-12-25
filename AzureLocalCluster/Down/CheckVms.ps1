# Task 17.1: the VMs that any list names, and where each of them is now. The lists are the scan of step 3, the records of the steps 5, 11 and
# 16, what is on the old cluster now, and the file of earlier names. They are joined by the id of the VM, and by its name where a list has no
# id: a move of steps 5 and 16 keeps the id. A VM is looked for on the old cluster first: as long as something of it is there, it is not gone.

# The VMs of a cluster that Hyper-V shows on none of its servers that were read: @{ Id; Name; On; State; Hidden }. A role that was stopped as a
# whole takes its VM out of Hyper-V, and only the cluster still names it: State is what the cluster says of it.
function Get-DownCheckHidden {
    param($Cluster, [object[]]$Shown)
    $ids = @($Shown | Where-Object { $_ } | ForEach-Object { ConvertTo-MoveId -Id "$($_.Id)" })
    foreach ($vm in @($Cluster.Inside.Vms | Where-Object { $_ })) {
        $id = ConvertTo-MoveId -Id "$($vm.Id)"
        if ($id -and $ids -contains $id) { continue }
        $role = @($Cluster.Inside.Roles | Where-Object { "$($_.Name)" -eq "$($vm.Role)" })[0]
        @{ Id = $id; Name = "$($vm.Role)"; On = "$($role.Owner)"; State = "$($vm.State)"; Hidden = $true; Paths = @() }
    }
}

# Every VM that was seen now: @{ Where; On; Id; Name; State; Hidden; Paths }, those of the old cluster first, then of the new one ('new'), then of
# this server ('loaner').
function Get-DownCheckSeen {
    param($Look)
    $as = { param($where, $on, $vm) @{ Where = $where; On = "$on"; Id = (ConvertTo-MoveId -Id "$($vm.Id)"); Name = "$($vm.Name)"
            State = "$($vm.State)"; Hidden = [bool]$vm.Hidden; Paths = @($vm.Paths | Where-Object { $_ }) } }
    $say = { param($where, $on, $vms) foreach ($one in @($vms | Where-Object { $_ })) { & $as $where $on $one } }
    foreach ($server in @($Look.Old.Servers)) { & $say 'old' $server.Name $server.Facts.Vms }
    foreach ($vm in @(Get-DownCheckHidden -Cluster $Look.Old -Shown @($Look.Old.Servers | ForEach-Object { $_.Facts.Vms }))) { & $say 'old' $vm.On $vm }
    foreach ($server in @($Look.New.Servers)) { & $say 'new' $server.Name $server.Vms }
    foreach ($vm in @(Get-DownCheckHidden -Cluster $Look.New -Shown @($Look.New.Servers | ForEach-Object { $_.Vms }))) { & $say 'new' $vm.On $vm }
    & $say 'loaner' $Look.Here.Name $Look.Here.Vms
}

# Whether a move of the records is one of a VM of this work: the test VM of the wizard is none, nor is a VM that went between two other clusters.
# The record of step 5 names no cluster: each of its VMs counts.
function Test-DownCheckOurs {
    param($Move, [string]$Old)
    if ($Move.Test) { return $false }
    return ($Move.Step -eq 5 -or @('', $Old) -contains $Move.FromCluster -or $Move.ToCluster -eq $Old)
}

# Every VM as each list names it: @{ From; Id; Name; Last }, the oldest list first. Last: where that list says that it was.
function Get-DownCheckNamed {
    param($Look)
    $files = $Look.Files; $old = $Look.Old.Name
    $say = { param($from, $id, $name, $last) @{ From = $from; Id = (ConvertTo-MoveId -Id "$id"); Name = "$name"; Last = "$last" } }
    foreach ($name in @($files.Names.Names)) { & $say 'the file of earlier names' '' $name '' }
    if ((Get-DownCheckScanOf -Files $files) -eq $old) {
        foreach ($row in @($files.Scan.Scan.Rows | Where-Object { $_ -and "$($_.side)" -eq 'cluster' })) {
            & $say 'the scan of step 3' $row.id $row.name "step 3 saw it on $($row.computer)"
        }
    }
    foreach ($pause in @(Get-DownCheckPauses -Files $files -Old $old)) {
        foreach ($vm in @($pause.Vms)) { & $say 'the record of step 11' $vm.Id $vm.Name "it was on $($pause.Node) when step 11 wrote that server down" }
    }
    foreach ($move in @(Get-DownCheckMoves -Files $files | Where-Object { Test-DownCheckOurs -Move $_ -Old $old })) {
        & $say "the record of step $($move.Step)" $move.Id $move.Name "step $($move.Step) moved it, or began to, from $($move.From) to $($move.To)"
    }
    foreach ($vm in @($Look.Seen | Where-Object { $_.Where -eq 'old' })) { & $say $old $vm.Id $vm.Name '' }
}

# The lists as one: each VM once, @{ Key; Id; Name; Names; From; Last }. Name is the latest one that a list has for its id, and Names are all of
# them. A name without an id belongs to the one VM that has it; when two VMs have that name, it stays an entry of its own.
function Join-DownCheckVms {
    param([object[]]$Named)
    $all = [ordered]@{}
    $add = { param($key, $one)
        if (-not $all.Contains($key)) { $all[$key] = @{ Key = $key; Id = $one.Id; Name = $one.Name; Names = @(); From = @(); Last = '' } }
        $vm = $all[$key]
        if ($one.Id -and $one.Name) { $vm.Name = $one.Name }
        if ($one.Last) { $vm.Last = $one.Last }
        $vm.Names = @(@($vm.Names) + @($one.Name) | Where-Object { $_ } | Sort-Object -Unique)
        $vm.From = @(@($vm.From) + @($one.From) | Select-Object -Unique)
    }
    foreach ($one in @($Named | Where-Object { $_.Id })) { & $add "id $($one.Id)" $one }
    foreach ($one in @($Named | Where-Object { -not $_.Id -and $_.Name })) {
        $same = @($all.Values | Where-Object { $_.Id -and $_.Names -contains $one.Name } | ForEach-Object { $_.Key })
        $key = "name $($one.Name)".ToUpperInvariant()
        if ($same.Count -eq 1) { $key = $same[0] }
        & $add $key $one
    }
    return @($all.Values)
}

# Where a VM of the lists is now: the first place where it was seen, by its id, or by its name when no list has its id. Nothing when it was
# seen nowhere.
function Find-DownCheckVm {
    param($Vm, [object[]]$Seen)
    if ($Vm.Id) { return @($Seen | Where-Object { $_.Id -eq $Vm.Id })[0] }
    return @($Seen | Where-Object { $_.Name -and $_.Name -eq $Vm.Name })[0]
}

# The VMs of the lists as the tasks after this one use them (Vms of $Ctx.Down): @{ Id; Name; From; Where; On; Paths }, and here Key, Last and Names
# as well. Where: old, new, loaner, nowhere, given up; '' when it was not found and not every place could be asked. A control plane VM of Azure
# Local itself that is nowhere any more is no VM that anybody looks for: it went with its system, and is left out.
function Get-DownCheckVms {
    param($Look, $Check)
    foreach ($vm in @(Join-DownCheckVms -Named @(Get-DownCheckNamed -Look $Look))) {
        $at = Find-DownCheckVm -Vm $vm -Seen $Look.Seen
        $name = $vm.Name
        if (-not $name) { $name = $vm.Id }
        $one = @{ Id = $vm.Id; Name = $name; From = $vm.From; Where = 'nowhere'; On = ''; Paths = @(); Key = $vm.Key; Last = $vm.Last; Names = $vm.Names }
        if ($at) {
            $one.Where = $at.Where; $one.On = $at.On
            $one.Paths = @($at.Paths | ForEach-Object { "$($_.Path)" } | Where-Object { $_ } | Select-Object -Unique)
        }
        elseif ($Look.Dark.Count -gt 0) { $one.Where = '' }
        elseif (Test-AcrossOwnVm -Row @{ name = $name }) { continue }
        elseif ($Check.LetGo[$vm.Key]) { $one.Where = 'given up' }
        $one
    }
}
