# The accounts in Active Directory and the records in DNS that the old cluster leaves behind (task 17.3): those of its servers, of its own name and
# of the name of every role, as the running cluster names them. Task 17.8 removes them: an account by its place and its SID, a record by
# its name and the old address. A name that is free or was not made leaves nothing behind and is not on the list. Everything here reads.

# Every name of the old cluster: @{ Name; Full; Node; Addresses; Former; Of }. Name: of its account. Full: in DNS. Node: the server that it is of, or
# ''. Addresses: those that the cluster says belong to it; a role that runs on every server at once has none of its own, and its name leads
# to all servers. Of: what it is the name of, in words. A name that the cluster did not say is ''.
function Get-DownListNamed {
    param($Old)
    foreach ($server in @($Old.Servers)) {
        @{ Name = $server.Name; Full = $server.Full; Node = $server.Name; Addresses = @($server.Addresses); Former = $server.Former
            Of = "the server $($server.Name)" }
    }
    $all = @($Old.Servers | ForEach-Object { $_.Addresses })
    foreach ($one in @($Old.Names)) {
        $own = @($Old.Addresses | Where-Object { $_.Role -and $_.Role -eq $one.Role -and $_.Address } | ForEach-Object { $_.Address })
        if ($own.Count -eq 0) { $own = $all }
        $suffix = "$($one.Suffix)"
        if (-not $suffix) { $suffix = $Old.Domain }
        $full = ''
        if ("$($one.Dns)") { $full = "$($one.Dns).$suffix" }
        @{ Name = "$($one.Name)"; Full = $full; Node = ''; Addresses = $own; Former = $false; Of = "the resource $($one.Resource)" }
    }
}

# An entry for one of those names, before anything about it was read: task 17.8 removes the account and the record of a name. A server that the
# old cluster does not name any more is left to a person: nobody proves here what runs under its name.
function Get-DownListNamedEntry {
    param([string]$Kind, [string]$Name, $One, $Old)
    $entry = @{ key = "${Kind}:$Name"; kind = $Kind; name = $Name; node = $One.Node; task = '17.8'; says = 'remove'; why = '' }
    if (-not $One.Former) { return $entry }
    $entry.task = ''
    $entry.says = 'left to you'
    $entry.why = "$($One.Name) is no server of $($Old.Name) any more: look what runs under this name before it goes"
    return $entry
}

# The entry of a thing that could not be read: it is left to no task.
function Get-DownListUnread {
    param($Entry, [string]$Why)
    $Entry.task = ''
    $Entry.says = 'not checked'
    $Entry.why = $Why
    return $Entry
}

# The computer accounts, each with its place and its SID. A name that the directory does not show and that the domain does not know has none.
function Get-DownListAccountEntries {
    param($Old)
    foreach ($one in @(Get-DownListNamed -Old $Old)) {
        $entry = Get-DownListNamedEntry -Kind 'account' -Name $one.Name -One $one -Old $Old
        if (-not $one.Name) {
            $entry.key = "account:?$($one.Of)"
            Get-DownListUnread -Entry $entry -Why "the cluster did not say the name of $($one.Of)"
            continue
        }
        try {
            $found = @(Get-DownListAccounts -Filter "SamAccountName -eq '$($one.Name)`$'")
            if ($found.Count -eq 0) { Assert-ChapterTwoNameUnknown -Name "$($one.Name)`$"; continue }
            if (-not $found[0].Sid) { throw 'the directory shows the account without its SID' }
            $entry.id = $found[0].Place
            $entry.sid = $found[0].Sid
            $entry.where = Get-ChapterTwoPlaceAbove -Path $found[0].Place
        }
        catch { $entry = Get-DownListUnread -Entry $entry -Why (Get-GuardProblem -Problem $_) }
        $entry
    }
}

# Where a name is kept in DNS, and where it leads to: @{ Name; Zone; Addresses }. Name: without the zone. The server that keeps the zone is asked.
# Throws when it does not answer.
function Get-DownListNameNow {
    param([string]$Full)
    $zone = Get-DownListZone -Suffix ($Full -replace '\A[^.]+\.', '')
    if (-not $Full.EndsWith(".$($zone.Zone)", [System.StringComparison]::OrdinalIgnoreCase)) { throw "DNS names the zone $($zone.Zone) for $Full" }
    return @{ Name = $Full.Substring(0, $Full.Length - $zone.Zone.Length - 1); Zone = $zone.Zone
        Addresses = @(Get-DownListAddresses -Name $Full -Server $zone.Server) }
}

# The records in DNS, one for each address that a name leads to. An address that the old cluster does not name is somebody else's: such a record
# is left to a person.
function Get-DownListDnsEntries {
    param($Old)
    foreach ($one in @(Get-DownListNamed -Old $Old)) {
        try {
            if (-not $one.Full) { throw "the cluster did not say the name in DNS of $($one.Of)" }
            $now = Get-DownListNameNow -Full $one.Full
        }
        catch {
            $why = Get-GuardProblem -Problem $_
            $short, $suffix = $one.Full -split '\.', 2
            $entry = Get-DownListNamedEntry -Kind 'dns' -Name "$short@$suffix" -One $one -Old $Old
            if (-not $one.Full) { $entry.key = "dns:?$($one.Of)" }
            $entry += @{ where = "$suffix" }
            $entry.name = "$short"
            Get-DownListUnread -Entry $entry -Why $why
            continue
        }
        foreach ($address in @($now.Addresses | Sort-Object { $one.Addresses -notcontains $_ }, { $_ })) {
            $entry = Get-DownListNamedEntry -Kind 'dns' -Name "$($now.Name)@$($now.Zone)" -One $one -Old $Old
            $entry += @{ where = $now.Zone; address = $address }
            $entry.name = $now.Name
            $strange = $entry.says -eq 'remove' -and $one.Addresses -notcontains $address
            if ($strange) { $entry.task = ''; $entry.says = 'left to you'; $entry.why = "it leads to $address, which $($Old.Name) does not name as its own" }
            $entry
        }
    }
}
