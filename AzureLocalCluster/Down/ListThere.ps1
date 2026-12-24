# Whether a thing on the list of step 17 is still there. An empty answer is no proof: a directory leaves out what an account may not see, and
# Azure answers "not found" as well for a subscription that this sign-in does not reach. So "gone" is said only when a second read of
# the same kind found something that must exist: a server of the new cluster. Everything else is "not checked", with the reason. Every read
# is made by the exact id, the SID, or the name with its old address. Everything here reads.

# Throws when Azure does not show what must be there: the subscription in which the thing lay, and the machine of a server of the new cluster.
function Assert-DownListAzureSeen {
    param([string]$Id)
    $sub = Get-DownListIdPart -Id $Id -After 'subscriptions'
    $there = Test-ChapterTwoAzureThere -Path "/subscriptions/$($sub)?api-version=2021-04-01"
    if (-not $there) { throw "Azure does not show the subscription $sub to your account" }
    $place = Get-FormPlace
    foreach ($server in @($place.Servers)) { if (Get-FormMachine -Place $place -Name "$($server.name)") { return } }
    throw "Azure shows no server of the new cluster $($place.Cluster) either: the read proves nothing"
}

# True when Azure still has the thing with that exact id. False only when it answers that it is not there and shows what must be there.
function Test-DownListAzure {
    param($Entry)
    $id = "$($Entry.id)"
    if ($id -notmatch '\A/subscriptions/[^/]+/.') { throw 'the list holds no id of it in Azure' }
    if (Test-ChapterTwoAzureThere -Path (Get-DownListPath -Kind "$($Entry.kind)" -Id $id)) { return $true }
    Assert-DownListAzureSeen -Id $id
    return $false
}

# The accounts of computers that the directory shows for a filter, each @{ Name; Place; Sid }.
function Get-DownListAccounts {
    param([string]$Filter)
    foreach ($one in @(Get-ADComputer -Filter $Filter -ErrorAction Stop | Where-Object { $_ })) {
        @{ Name = "$($one.Name)"; Place = "$($one.DistinguishedName)"; Sid = "$($one.SID)" }
    }
}

# Throws when the directory does not show the account of any server of the new cluster: an empty answer would prove nothing then.
function Assert-DownListAccountSeen {
    foreach ($server in @((Get-FormPlace).Servers)) {
        if (@(Get-DownListAccounts -Filter "SamAccountName -eq '$($server.name)`$'").Count -gt 0) { return }
    }
    throw 'the directory shows no account of a server of the new cluster either: the read proves nothing'
}

# True when the directory still has the account with that SID; another account of the same name is not it. Without a SID on the list the name is
# looked for. False only when the domain does not know the name with that SID any more either: Windows keeps such an answer for some minutes.
function Test-DownListAccount {
    param($Entry)
    $name = "$($Entry.name)"; $sid = "$($Entry.sid)"
    $by = "SID -eq '$sid'"
    if (-not $sid) { $by = "SamAccountName -eq '$name`$'" }
    if (@(Get-DownListAccounts -Filter $by).Count -gt 0) { return $true }
    Assert-DownListAccountSeen
    if (-not $sid) { Assert-ChapterTwoNameUnknown -Name "$name`$"; return $false }
    $domain = "$((Get-ADDomain -Current LocalComputer -ErrorAction Stop).DNSRoot)"
    if ((Get-ChapterTwoNameSid -Name "$domain\$name`$") -ne $sid) { return $false }
    throw "the domain still knows the name $name with its old SID: it was removed a few minutes ago, or your account may not see it"
}

# The zone that holds the names behind a suffix, and the server that keeps it: @{ Zone; Server }. DNS names both in the start record of the
# zone (SOA), also when the suffix lies inside a larger zone. Throws when DNS does not name them.
function Get-DownListZone {
    param([string]$Suffix)
    $soa = @(Resolve-DnsName -Name $Suffix -Type SOA -DnsOnly -ErrorAction Stop | Where-Object { "$($_.PrimaryServer)" })[0]
    if (-not $soa) { throw "DNS does not say which server keeps the zone $Suffix" }
    return @{ Zone = "$($soa.Name)"; Server = "$($soa.PrimaryServer)" }
}

# The addresses of a name, asked of the server that keeps the zone; none when it answers that there is no such name or no address. Another
# server can go on giving an old answer for an hour. Throws when that server does not answer.
function Get-DownListAddresses {
    param([string]$Name, [string]$Server)
    try { $found = @(Resolve-DnsName -Name $Name -Type A -Server $Server -DnsOnly -QuickTimeout -ErrorAction Stop) }
    catch {
        # 9003: the name does not exist. 9501: the name is there, with no record of that kind.
        if ("$($_.Exception.NativeErrorCode)" -in '9003', '9501') { return }
        throw
    }
    return @($found | Where-Object { "$($_.Section)" -eq 'Answer' -and "$($_.IPAddress)" } | ForEach-Object { "$($_.IPAddress)" })
}

# True when DNS still leads the old name to the old address. A name that leads to another address only is a new record: the old one is gone.
# Without an address on the list, any address of the name leaves the question open.
function Test-DownListDns {
    param($Entry)
    $address = "$($Entry.address)"
    $zone = Get-DownListZone -Suffix "$($Entry.where)"
    $now = @(Get-DownListAddresses -Name "$($Entry.name).$($Entry.where)" -Server $zone.Server)
    if ($address -and $now -contains $address) { return $true }
    if (-not $address -and $now.Count -gt 0) { throw "$($Entry.name) leads to $($now -join ', '), and the list does not say which address was the old one" }
    $file = Read-ChapterTwoParameters
    foreach ($server in @((Get-FormPlace).Servers)) {
        $name = "$($server.name).$($file.cluster.domain)"
        $keeps = (Get-DownListZone -Suffix "$($file.cluster.domain)").Server
        if (@(Get-DownListAddresses -Name $name -Server $keeps).Count -gt 0) { return $false }
    }
    throw 'DNS shows no server of the new cluster either: the read proves nothing'
}

# True when Entra ID still has the registration app. False only when it shows another application to your account.
function Test-DownListApp {
    param($Entry)
    if (-not "$($Entry.id)") { throw 'the list holds no id of it' }
    if (@(Get-AzADApplication -ApplicationId "$($Entry.id)" -ErrorAction Stop | Where-Object { $_ }).Count -gt 0) { return $true }
    if (@(Get-AzADApplication -First 1 -ErrorAction Stop | Where-Object { $_ }).Count -gt 0) { return $false }
    throw 'Entra ID shows your account no application at all: the read proves nothing'
}

# The names of what lies on a file share. Throws when the share cannot be opened.
function Get-DownListShareNames {
    param([string]$Path)
    return @([System.IO.Directory]::GetFileSystemEntries($Path) | ForEach-Object { [System.IO.Path]::GetFileName($_) })
}

# True when the folder of the old cluster still lies on the file share of its witness. Task 17.3 writes the folder into the list only when it
# saw it there: so its absence says something. Throws when the share cannot be opened, or when the list names only the share.
function Test-DownListShare {
    param($Entry)
    $mine = (Get-DownListOwn).UniqueId
    $folder = ("$($Entry.id)" -split '\\')[-1]
    if (-not $mine -or ($folder -replace '[{}]', '') -ne $mine) { throw 'which folder on the share is that of the old cluster is not known' }
    return (@(Get-DownListShareNames -Path ("$($Entry.id)" -replace '\\[^\\]+\z', '')) -contains $folder)
}

# What an entry with a question mark in its key is asked for. It stands for a list that could not be read when the old cluster still answered
# (the locks of a group, the records of VMs in it, the watch over a machine), and its id is that of the group or the machine: with that thing
# the list is gone too. Throws for everything else: Azure keeps the roles of a machine and the application of a cluster when those are gone.
function Get-DownListScopeEntry {
    param($Entry)
    if ("$($Entry.kind)" -notin 'lock', 'monitor', 'vm', 'bridge', 'location') { throw 'it could not be read when the list was written' }
    $kind = 'group'
    if ("$($Entry.id)" -match '/machines/[^/]+\z') { $kind = 'machine' }
    return @{ kind = $kind; id = "$($Entry.id)"; key = "$($Entry.key)" }
}

# Where an entry stands now, and why it is not known: @{ State; Why }. State: there, gone or not checked. An entry with a question mark in
# its key is gone with the thing that its list was of, and stays not checked otherwise. It does not throw.
function Get-DownEntryState {
    param($Entry)
    $one = ConvertTo-DownEntry -From $Entry
    try {
        if ($one.key -match '\?') { $one = Get-DownListScopeEntry -Entry $one }
        $there = switch ($one.kind) {
            'account' { Test-DownListAccount -Entry $one }
            'dns' { Test-DownListDns -Entry $one }
            'app' { Test-DownListApp -Entry $one }
            default { if ($one.kind -eq 'witness' -and $one.id -like '\\*') { Test-DownListShare -Entry $one } else { Test-DownListAzure -Entry $one } }
        }
    }
    catch { return @{ State = 'not checked'; Why = (Get-GuardProblem -Problem $_) } }
    if ($there -isnot [bool]) { return @{ State = 'not checked'; Why = 'the read gave no answer' } }
    if (-not $there) { return @{ State = 'gone'; Why = '' } }
    if ($one.key -match '\?') { return @{ State = 'not checked'; Why = 'it could not be read when the list was written' } }
    return @{ State = 'there'; Why = '' }
}

# Whether a thing on the list is still there: 'there', 'gone' or 'not checked'. 'gone' only when a control read of the same kind found
# something that must exist.
function Test-DownEntry {
    param($Entry)
    return (Get-DownEntryState -Entry $Entry).State
}
