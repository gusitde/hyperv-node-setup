# What task 9.3 reads to judge the parameters of the new cluster: Active Directory, DNS, the network of this
# server, Azure. Each function reads one thing and changes nothing. A read that fails throws: the line that asked for
# it then reads NOT CHECKED, never free.

# True when Active Directory has a computer account of that name. None is an answer only when the domain does not know the
# name: else this throws (Directory/Seen.ps1).
function Test-ChapterTwoComputerThere {
    param([string]$Name)
    if (@(Get-ADComputer -Filter "Name -eq '$Name'" -ErrorAction Stop).Count -gt 0) { return $true }
    Assert-ChapterTwoNameUnknown -Name "$Name`$"
    return $false
}

# True when Active Directory has an object at that path. None is an answer only when the account that runs the wizard may
# list the place above it, where the object would show, or when that place is not there either: else this throws.
function Test-ChapterTwoDirectoryPath {
    param([string]$Path)
    if (@(Get-ADObject -Filter "DistinguishedName -eq '$Path'" -ErrorAction Stop).Count -gt 0) { return $true }
    $above = Get-ChapterTwoPlaceAbove -Path $Path
    if ($above -and (Test-ChapterTwoDirectoryPath -Path $above)) { Assert-ChapterTwoMayList -Place $above }
    return $false
}

# What DNS holds for a name (its addresses), or for an address (the names of its PTR record), as texts. Empty when
# DNS answers that the name does not exist, or has no record of that kind. Throws when DNS does not answer.
function Get-ChapterTwoDnsRecords {
    param([string]$Name, [string]$Type = 'A')
    try { $found = @(Resolve-DnsName -Name $Name -Type $Type -DnsOnly -ErrorAction Stop) }
    catch {
        # 9003: the name does not exist. 9501: the name is there, with no record of that kind.
        if ("$($_.Exception.NativeErrorCode)" -in '9003', '9501') { return @() }
        throw
    }
    $answers = @($found | Where-Object { "$($_.Section)" -eq 'Answer' })
    return @($answers | ForEach-Object { "$($_.IPAddress)$($_.NameHost)" } | Where-Object { $_ })
}

# What a DNS server says of the domain: 'knows' when it gives the records of the domain controllers of the domain
# (_ldap._tcp.dc._msdcs.<domain>, the records by which Windows finds them to join the domain), 'unknown' when it
# answers without them. Throws when the server does not answer.
function Get-ChapterTwoDnsDomainState {
    param([string]$Server, [string]$Domain)
    $name = "_ldap._tcp.dc._msdcs.$Domain"
    try { $found = @(Resolve-DnsName -Name $name -Type SRV -Server $Server -DnsOnly -QuickTimeout -ErrorAction Stop) }
    catch {
        # 9003: the name does not exist. 9501: the name is there, with no record of that kind.
        if ("$($_.Exception.NativeErrorCode)" -in '9003', '9501') { return 'unknown' }
        throw
    }
    if (@($found | Where-Object { "$($_.Section)" -eq 'Answer' -and "$($_.Type)" -eq 'SRV' }).Count -gt 0) { return 'knows' }
    return 'unknown'
}

# True when a machine answers a ping at an address: two tries, a second each.
function Test-ChapterTwoPing {
    param([string]$Address)
    $ping = New-Object System.Net.NetworkInformation.Ping
    try { return (@(1, 2 | ForEach-Object { "$($ping.Send($Address, 1000).Status)" }) -contains 'Success') }
    finally { $ping.Dispose() }
}

# Why a server gives no answer to a time query now (UDP 123), asked from this server with the time tool of Windows, or ''
# when it answers: the tool prints the offset of the two clocks for an answer (with a point or, in some languages of
# Windows, a comma), and an error for none. The reason is the last line of the tool, without the time of day before it.
function Get-ChapterTwoTimeSilence {
    param([string]$Server)
    $lines = @(& w32tm.exe /stripchart "/computer:$Server" /samples:1 /dataonly 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    if (@($lines -match '[+-]\d+[.,]\d+s').Count -gt 0) { return '' }
    if ($lines.Count -eq 0) { return 'the time tool of Windows said nothing' }
    return ($lines[-1] -replace '\A\d{1,2}:\d{2}:\d{2}, ', '').TrimEnd('.')
}

# How far the clock of this server is from a time server, in seconds, or $null when the server gives no answer:
# the time tool of Windows prints the offset with a point or, in some languages of Windows, a comma.
function Get-ChapterTwoClockOffset {
    param([string]$Server)
    $chart = "$(& w32tm.exe /stripchart "/computer:$Server" /samples:1 /dataonly 2>&1 | Out-String)"
    if ($chart -notmatch '([+-]\d+)[.,](\d+)s') { return $null }
    return [double]::Parse("$($Matches[1]).$($Matches[2])", [System.Globalization.CultureInfo]::InvariantCulture)
}

# The port of this server through which a ping to an address leaves, by its number, or $null when Windows does not say it.
function Get-ChapterTwoPortTo {
    param([string]$Address)
    try { return @(Find-NetRoute -RemoteIPAddress $Address -ErrorAction Stop | ForEach-Object { $_.InterfaceIndex })[0] }
    catch { return $null }
}

# The entries of the neighbour table of this server for an address. None when the table has no entry for it: that is the
# usual answer for an address that nobody holds. Any other failure of the read throws. A server that stands in one network
# with two ports can have an entry on each: only the one of the port that the ping went through is renewed. The other one
# stays Stale for good, also when the machine is long gone, so it counts only while it says that the machine is there now
# (Reachable), or that somebody has written it by hand (Permanent).
function Get-ChapterTwoNeighbours {
    param([string]$Address)
    try { $all = @(Get-NetNeighbor -IPAddress $Address -ErrorAction Stop) }
    catch {
        if ("$($_.CategoryInfo.Category)" -ne 'ObjectNotFound') { throw }
        return @()
    }
    $port = Get-ChapterTwoPortTo -Address $Address
    if ($null -eq $port) { return $all }
    return @($all | Where-Object { $_.InterfaceIndex -eq $port -or "$($_.State)" -in 'Reachable', 'Permanent' })
}

# How often, a second apart, an entry of the neighbour table is looked at that is in doubt.
$script:NeighbourLooks = 12

# True when the neighbour table of this server holds a machine at an address, right after a ping that nobody answered. An
# entry of an earlier talk is in doubt then (Stale, Delay, Probe): the ping makes Windows ask that machine again. It reads
# Reachable after about five seconds when the machine is there and only answers no ping, and Unreachable after about eight
# when it is gone. An entry that stays in doubt counts as a machine.
function Test-ChapterTwoNeighbour {
    param([string]$Address)
    for ($look = 1; $look -le $script:NeighbourLooks; $look++) {
        if ($look -gt 1) { Start-Sleep -Seconds 1 }
        $known = @(Get-ChapterTwoNeighbours -Address $Address | Where-Object { "$($_.LinkLayerAddress)" -replace '[-:0]', '' })
        if (@($known | Where-Object { "$($_.State)" -in 'Reachable', 'Permanent' }).Count -gt 0) { return $true }
        if (@($known | Where-Object { "$($_.State)" -in 'Stale', 'Delay', 'Probe' }).Count -eq 0) { return $false }
    }
    return $true
}

# How a machine answers at an address, or '' when none does: it answers a ping, or the neighbour table of this
# server holds its hardware address after the ping. A machine of the same network that answers no ping (Windows
# does not, as it is installed) still shows there.
function Get-ChapterTwoAddressAnswer {
    param([string]$Address)
    if (Test-ChapterTwoPing -Address $Address) { return 'a ping' }
    if (Test-ChapterTwoNeighbour -Address $Address) { return 'its hardware address in the neighbour table' }
    return ''
}

# True when this server stands in the network of an address itself: one of its own addresses has it in its network. Only
# there does the neighbour table of this server show a machine that answers no ping: behind a gateway it does not.
function Test-ChapterTwoOnNetwork {
    param([string]$Address)
    $own = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | Where-Object { Test-RealAddress $_ })
    return (@($own | Where-Object { Test-IpInSubnet -Ip $Address -Cidr "$($_.IPAddress)/$($_.PrefixLength)" }).Count -gt 0)
}

# What Azure says of a name for a vault or a storage account: 'free'; 'ours' when it is taken and the resource of
# that name lies in the resource group of the new cluster; 'taken' when somebody else holds it (a deleted vault holds
# its name too, until it is purged); 'unasked' when the account may not ask it and the resource group has no such
# resource: the question is one to the whole subscription, and an account with rights on the resource group alone is
# refused. $Kind: vault or storage. Azure is asked with the sign-in of this window. A read that Azure does not answer
# throws, also the second one: a name is never said to be taken by somebody else when the look into the own resource
# group failed.
function Get-ChapterTwoAzureNameState {
    param([string]$Subscription, [string]$Group, [string]$Kind, [string]$Name)
    $api = @{ vault = @('Microsoft.KeyVault', '2023-07-01', 'vaults'); storage = @('Microsoft.Storage', '2023-05-01', 'storageAccounts') }[$Kind]
    $path = "/subscriptions/$Subscription/providers/$($api[0])/checkNameAvailability?api-version=$($api[1])"
    $said = Get-ChapterTwoAzureAnswer -Path $path -Ask @{ name = $Name; type = "$($api[0])/$($api[2])" }
    if ($said -and $said.nameAvailable) { return 'free' }
    $own = "/subscriptions/$Subscription/resourceGroups/$Group/providers/$($api[0])/$($api[2])/$($Name)?api-version=$($api[1])"
    if (Test-ChapterTwoAzureThere -Path $own) { return 'ours' }
    if (-not $said) { return 'unasked' }
    return 'taken'
}

# Why a call from the public network does not reach a vault or a storage account, or '', from its properties as Azure gives
# them: its public network access is off, a perimeter of Azure decides about it, or its firewall refuses every network
# that it does not name.
function Get-ChapterTwoClosedText {
    param($Said)
    if ("$($Said.publicNetworkAccess)" -eq 'Disabled') { return 'its public network access is off' }
    if ("$($Said.publicNetworkAccess)" -eq 'SecuredByPerimeter') { return 'a network security perimeter of Azure decides who reaches it' }
    if ("$($Said.networkAcls.defaultAction)" -eq 'Deny') { return 'its firewall refuses every network that it does not name' }
    return ''
}

# What Azure says of the storage account of that name in the resource group: @{ Keys; Closed }. Keys: it lets in a call
# with its access key. The witness of a cluster signs in with that key, or with a token made from it (Set-ClusterQuorum
# -CloudWitness -AccessKey), and an account that refuses the key refuses both. Azure gives no value for an account where
# nobody set it: the key is then allowed. Closed: as for a vault. Throws when Azure does not answer.
function Get-ChapterTwoStorageFacts {
    param([string]$Subscription, [string]$Group, [string]$Name)
    $path = "/subscriptions/$Subscription/resourceGroups/$Group/providers/Microsoft.Storage/storageAccounts/$($Name)?api-version=2023-05-01"
    $said = (Get-ChapterTwoAzureJson -Path $path).properties
    return @{ Keys = ("$($said.allowSharedKeyAccess)" -ne 'False'); Closed = (Get-ChapterTwoClosedText -Said $said) }
}

# What Azure says of the vault of that name in the resource group: @{ Rbac; Closed }. Rbac: it gives its rights by
# roles (Azure RBAC). Step 15 gives the servers a role on the vault (Key Vault Secrets User), and a role holds only in
# such a vault, not in one that gives its rights by access policies. Closed: why a call from the public network does
# not reach it, or '' (Get-ChapterTwoClosedText). Step 15 writes the secrets into the vault from this server, and the
# servers read them there: whether they are let in cannot be read from here. Throws when Azure does not answer.
function Get-ChapterTwoVaultFacts {
    param([string]$Subscription, [string]$Group, [string]$Name)
    $path = "/subscriptions/$Subscription/resourceGroups/$Group/providers/Microsoft.KeyVault/vaults/$($Name)?api-version=2023-07-01"
    $said = (Get-ChapterTwoAzureJson -Path $path).properties
    return @{ Rbac = [bool]$said.enableRbacAuthorization; Closed = (Get-ChapterTwoClosedText -Said $said) }
}

# True when the vault of that name in the resource group gives its rights by roles (Azure RBAC). Throws when Azure
# does not answer.
function Test-ChapterTwoVaultRbac {
    param([string]$Subscription, [string]$Group, [string]$Name)
    return [bool](Get-ChapterTwoVaultFacts -Subscription $Subscription -Group $Group -Name $Name).Rbac
}

# True when this window is signed in to Azure and works in the subscription that the parameters file names: the
# sign-in that task 7.2 or task 8.1 made in this window. Azure is asked about a name only then.
function Test-ChapterTwoAzureWindow {
    param([string]$Subscription)
    $context = Get-AzContext -ErrorAction SilentlyContinue
    return ([bool]$context -and [bool]$context.Account -and "$($context.Subscription.Id)" -eq $Subscription -and [bool]$Subscription)
}
