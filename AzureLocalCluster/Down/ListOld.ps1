# The old cluster for the list of step 17, put together: what it says of itself (Down/ListRead.ps1), what Azure keeps of it, and the servers that
# belonged to it and that it does not name any more. What could not be read stays in the field Why of its part. Everything here reads.

# The record of the old cluster in Azure: @{ Id; There; Tenant; Apps; Servers; Why }. $Azure: what the cluster says of its registration. Id: as the
# cluster names it, '' when it is not registered. There: Azure has it. Tenant, Apps and Servers: Get-DownListParts. Why: what could not
# be read, or ''. It does not throw.
function Get-DownListRecord {
    param($Azure)
    $one = @{ Id = "$($Azure.Id)"; There = $false; Tenant = ''; Apps = @(); Servers = @{}; Why = "$($Azure.Why)" }
    if (-not $one.Id) {
        $silent = -not $one.Why -and "$($Azure.Status)" -notin '', 'NotYet'
        if ($silent) { $one.Why = "the cluster says '$($Azure.Status)' of its registration with Azure, and does not name its record there" }
        return $one
    }
    $now = Get-DownEntryState -Entry @{ key = 'cluster:old'; kind = 'cluster'; id = $one.Id }
    $one.Why = $now.Why
    if ($now.State -ne 'there') { return $one }
    $one.There = $true
    try { $parts = Get-DownListParts -Id $one.Id }
    catch { $one.Why = Get-GuardProblem -Problem $_; return $one }
    foreach ($key in @($parts.Keys)) { $one[$key] = $parts[$key] }
    return $one
}

# One old server for the list: @{ Name; Full; Tag; State; VMs; Former; Addresses; Machine; Second; Why }. $Node: its entry in $Ctx.Down.Nodes, its row
# in an earlier list, or @{ Name; Former = $true }. Addresses: what the cluster and the server itself say, and what the earlier list says of a
# server that the cluster does not name any more. Machine: the id of its machine in Azure, by its own agent or by the record of the cluster;
# '' when neither names it. Second: the one that the record of the cluster names, when the agent names another. Why: the server could not
# be read, or ''. A server that is switched off is not asked. It does not throw.
function Get-DownListServer {
    param($Node, $Old)
    $name = "$($Node.Name)"
    $one = @{ Name = $name; Full = "$($Node.Fqdn)"; Tag = "$($Node.Tag)"; State = "$($Node.State)"; VMs = $Node.VMs; Former = [bool]$Node.Former
        Addresses = @(@($Old.Addresses | Where-Object { $_.Node -eq $name } | ForEach-Object { $_.Address }) + @($Node.dns) | Where-Object { $_ })
        Machine = "$($Node.machineId)"; Second = ''; Why = '' }
    if ($one.Full -notmatch '\.') { $one.Full = "$name.$($Old.Domain)" }
    if ($one.State -in 'Up', 'Paused') {
        try {
            $said = Get-DownListServerSelf -Server $one.Full
            if ("$($said.Name)" -ne $name) { throw "a server that calls itself $($said.Name) answered in its place" }
            $other = $one.Tag -and $said.Tag -and $said.Tag -ne $one.Tag
            if ($other) { throw "it says the service tag $($said.Tag), and task 17.1 read $($one.Tag)" }
            if (-not $one.Tag) { $one.Tag = "$($said.Tag)" }
            $one.Addresses = @(@($one.Addresses) + @($said.Addresses) | Where-Object { $_ } | Select-Object -Unique)
            if ("$($said.Arc.Id)") { $one.Machine = "$($said.Arc.Id)" }
            $one.Why = "$($said.Arc.Why)"
        }
        catch { $one.Why = Get-GuardProblem -Problem $_ }
    }
    $second = "$($Old.Record.Servers[$name])"
    if (-not $one.Machine) { $one.Machine = $second }
    if ($second -ne $one.Machine) { $one.Second = $second }
    return $one
}

# The names of the servers that belonged to the old cluster and that it does not name any more, nor an earlier list: step 11 paused them, or the
# record of the cluster in Azure still names them. $Known: the names that are not meant. Throws when the record of step 11 cannot be read.
function Get-DownListFormer {
    param([string]$Cluster, $Record, [string[]]$Known)
    $doubt = Get-ChapterTwoDrainFileDoubt
    if ($doubt) { throw $doubt }
    $mine = @((Read-ChapterTwoDrainRecords).Values | Where-Object { ("$($_.Cluster)" -split '/')[0] -eq $Cluster })
    $names = @($mine | ForEach-Object { ("$($_.Node)" -split '\.')[0] }) + @($Record.Servers.Keys)
    return @($names | Where-Object { $_ -and $Known -notcontains $_ } | Select-Object -Unique)
}

# The old cluster as this run reads it: @{ Name; Kind; Node; Domain; Id; Witness; Names; Addresses; Record; Servers; Doubts }. $Down: $Ctx.Down of task
# 17.1. $Rows: the servers of an earlier list: one that the cluster does not name any more (task 17.4 took it out) is read like the others.
# Doubts: what is not known besides the parts above, each a sentence. Throws when the cluster itself does not answer: without it there
# is no list.
function Get-DownListOld {
    param($Down, [object[]]$Rows)
    $names = Get-DownListNames -Node $Down.Node
    $self = Get-DownListSelf -Node $Down.Node
    $old = @{ Name = "$($Down.Name)"; Kind = "$($Down.Kind)"; Node = "$($Down.Node)"; Domain = "$($self.Domain)"; Id = "$($self.Id)"
        Witness = $self.Witness; Names = @($names.Names); Addresses = @($names.Addresses); Servers = @(); Doubts = @() }
    $old.Record = Get-DownListRecord -Azure $self.Azure
    $nodes = @($Down.Nodes | Where-Object { $_ })
    $has = @($nodes | ForEach-Object { "$($_.Name)" })
    $nodes += @($Rows | Where-Object { $_ -and $has -notcontains "$($_.name)" } | ForEach-Object {
            @{ Name = "$($_.name)"; Tag = "$($_.tag)"; State = 'Out'; VMs = $_.vms; dns = "$($_.dns)"; machineId = "$($_.machineId)" } })
    $has = @($nodes | ForEach-Object { "$($_.Name)" })
    try {
        $nodes += @(Get-DownListFormer -Cluster $old.Name -Record $old.Record -Known $has | ForEach-Object { @{ Name = $_; Former = $true } })
    }
    catch { $old.Doubts += "which servers belonged to $($old.Name) before could not be read ($(Get-GuardProblem -Problem $_))" }
    foreach ($node in $nodes) { $old.Servers += Get-DownListServer -Node $node -Old $old }
    return $old
}
