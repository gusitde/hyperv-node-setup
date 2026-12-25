# What the old cluster says of itself while it still runs (task 17.3): three scripts that run on its servers and only read. When the servers are
# erased nobody can ask them any more. The settings of a role also hold the password of its account, and those of the witness the key of
# the storage account: each script asks for the few fields that the list needs, by their names, so no secret leaves the server.

# Every name that the cluster and its roles have in the network, and the addresses that the cluster knows: @{ Names; Addresses }. Names: each
# @{ Name; Dns; Suffix; Role; Resource }. Name is that of its account, Dns with Suffix the one in DNS, Role the group of the cluster that it
# belongs to; a field that the cluster did not say is ''. Addresses: each @{ Node; Role; Address }, of a role or of a network port of a server;
# the cluster keeps those of a server that is down.
function Get-DownListNames {
    param([string]$Node)
    $read = {
        $all = @(Get-ClusterResource -ErrorAction Stop)
        $field = { param($of, $name) "$(($of | Get-ClusterParameter -Name $name -ErrorAction SilentlyContinue).Value)".Trim() }
        $names = @()
        foreach ($one in @($all | Where-Object { "$($_.ResourceType)" -in 'Network Name', 'Distributed Network Name' })) {
            $said = @{ Name = (& $field $one 'Name'); Dns = (& $field $one 'DnsName'); Suffix = (& $field $one 'DnsSuffix') }
            $names += $said + @{ Role = "$($one.OwnerGroup)"; Resource = "$($one.Name)" }
        }
        $addresses = @()
        foreach ($one in @($all | Where-Object { "$($_.ResourceType)" -eq 'IP Address' })) {
            $addresses += @{ Node = ''; Role = "$($one.OwnerGroup)"; Address = (& $field $one 'Address') }
        }
        foreach ($one in @(Get-ClusterNetworkInterface -ErrorAction Stop)) {
            $its = @(@($one.Address) + @($one.IPv4Addresses) | Where-Object { "$_" } | Select-Object -Unique)
            $addresses += @($its | ForEach-Object { @{ Node = "$($one.Node)"; Role = ''; Address = "$_" } })
        }
        @{ Names = $names; Addresses = $addresses }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# Who the cluster is: @{ Id; Domain; Witness; Azure }. Id: the id that the cluster gave itself; its witness carries it. Witness: @{ Kind; Name },
# the name of the storage account or the path of the share. Azure: @{ Status; Id; Why }, its registration and the exact id of its record in
# Azure. Status is '' on a system that has no such registration; Why says that the registration could not be read.
function Get-DownListSelf {
    param([string]$Node)
    $read = {
        $cluster = Get-Cluster -ErrorAction Stop
        $id = "$((Get-ItemProperty -LiteralPath 'HKLM:\Cluster' -ErrorAction SilentlyContinue).ClusterInstanceID)".Trim()
        if (-not $id) { $id = "$($cluster.Id)".Trim() }
        $witness = @{ Kind = ''; Name = '' }
        $of = (Get-ClusterQuorum -ErrorAction Stop).QuorumResource
        if ($of) {
            $witness.Kind = "$($of.ResourceType)"
            $field = @{ 'Cloud Witness' = 'AccountName'; 'File Share Witness' = 'SharePath' }[$witness.Kind]
            if ($field) { $witness.Name = "$(($of | Get-ClusterParameter -Name $field -ErrorAction Stop).Value)".Trim() }
        }
        $azure = @{ Status = ''; Id = ''; Why = '' }
        $can = Get-Command -Name Get-AzureStackHCI -ErrorAction SilentlyContinue
        try {
            $system = $null
            if ($can) { $system = Get-AzureStackHCI -ErrorAction Stop }
            if ($system) { $azure = @{ Status = "$($system.RegistrationStatus)"; Id = "$($system.AzureResourceUri)".Trim(); Why = '' } }
            if ($can -and -not $system) { $azure.Why = 'the command Get-AzureStackHCI gave no answer' }
        }
        catch { $azure.Why = ("$($_.Exception.Message)" -split "`r?`n")[0].Trim().TrimEnd('.') }
        @{ Id = $id; Domain = "$($cluster.Domain)"; Witness = $witness; Azure = $azure }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# One old server as it says it itself: @{ Name; Tag; Addresses; Arc }. Tag: its service tag. Addresses: its own in the network. Arc: @{ Id; Why },
# the machine in Azure that its agent is registered as; Id is '' without an agent, or when the agent names no machine.
function Get-DownListServerSelf {
    param([string]$Server)
    $read = {
        $tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim()
        $own = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | ForEach-Object { "$($_.IPAddress)" })
        $arc = @{ Id = ''; Why = '' }
        $can = Get-Command -Name azcmagent -ErrorAction SilentlyContinue
        try {
            $agent = $null; $text = ''
            if ($can) { $text = "$(& azcmagent show -j 2>$null)".Trim() }
            if ($text) { $agent = $text | ConvertFrom-Json }
            if ($can -and -not $agent) { $arc.Why = 'its agent of Azure Arc gave no answer' }
            $place = "/subscriptions/$($agent.subscriptionId)/resourceGroups/$($agent.resourceGroup)"
            $whole = $agent.subscriptionId -and $agent.resourceGroup -and $agent.resourceName
            if ($whole) { $arc.Id = "$place/providers/Microsoft.HybridCompute/machines/$($agent.resourceName)" }
        }
        catch { $arc.Why = ("$($_.Exception.Message)" -split "`r?`n")[0].Trim().TrimEnd('.') }
        @{ Name = "$env:COMPUTERNAME"; Tag = $tag; Addresses = @($own | Where-Object { $_ -notmatch '\A(127|169\.254)\.' }); Arc = $arc }
    }
    return (Get-ChapterTwoFromNode -Node $Server -Script $read)
}
