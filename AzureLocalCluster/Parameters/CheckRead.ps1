# What step 22.3 reads to judge the parameters of the new cluster: Active Directory, DNS, the network of this
# server, Azure. Each function reads one thing and changes nothing. A read that fails throws: the line that asked for
# it then reads NOT CHECKED, never free.

# True when Active Directory has a computer account of that name.
function Test-ChapterTwoComputerThere {
    param([string]$Name)
    return (@(Get-ADComputer -Filter "Name -eq '$Name'" -ErrorAction Stop).Count -gt 0)
}

# True when Active Directory has an object at that path.
function Test-ChapterTwoDirectoryPath {
    param([string]$Path)
    return (@(Get-ADObject -Filter "DistinguishedName -eq '$Path'" -ErrorAction Stop).Count -gt 0)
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

# True when a machine answers a ping at an address: two tries, a second each.
function Test-ChapterTwoPing {
    param([string]$Address)
    $ping = New-Object System.Net.NetworkInformation.Ping
    try { return (@(1, 2 | ForEach-Object { "$($ping.Send($Address, 1000).Status)" }) -contains 'Success') }
    finally { $ping.Dispose() }
}

# How a machine answers at an address, or '' when none does: it answers a ping, or the neighbour table of this
# server holds its hardware address after the ping. A machine of the same network that answers no ping (Windows
# does not, as it is installed) still shows there.
function Get-ChapterTwoAddressAnswer {
    param([string]$Address)
    if (Test-ChapterTwoPing -Address $Address) { return 'a ping' }
    $known = @(Get-NetNeighbor -IPAddress $Address -ErrorAction SilentlyContinue | Where-Object { "$($_.State)" -in 'Reachable', 'Stale', 'Delay', 'Probe' })
    if (@($known | Where-Object { "$($_.LinkLayerAddress)" -replace '[-:0]', '' }).Count -gt 0) { return 'its hardware address in the neighbour table' }
    return ''
}

# What Azure says of a name for a vault or a storage account: 'free'; 'ours' when it is taken and the resource of
# that name lies in the resource group of the new cluster; 'taken' when somebody else holds it (a deleted vault holds
# its name too, until it is purged). $Kind: vault or storage. Azure is asked with the sign-in of this window.
function Get-ChapterTwoAzureNameState {
    param([string]$Subscription, [string]$Group, [string]$Kind, [string]$Name)
    $api = @{ vault = @('Microsoft.KeyVault', '2023-07-01', 'vaults'); storage = @('Microsoft.Storage', '2023-05-01', 'storageAccounts') }[$Kind]
    $path = "/subscriptions/$Subscription/providers/$($api[0])/checkNameAvailability?api-version=$($api[1])"
    $said = Get-ChapterTwoAzureAnswer -Path $path -Ask @{ name = $Name; type = "$($api[0])/$($api[2])" }
    if ($said.nameAvailable) { return 'free' }
    $ours = @(Get-AzResource -ResourceGroupName $Group -Name $Name -ResourceType "$($api[0])/$($api[2])" -ErrorAction SilentlyContinue)
    if ($ours.Count -gt 0) { return 'ours' }
    return 'taken'
}

# True when this window is signed in to Azure and works in the subscription that the parameters file names: the
# sign-in that step 20.2 or step 21.1 made in this window. Azure is asked about a name only then.
function Test-ChapterTwoAzureWindow {
    param([string]$Subscription)
    $context = Get-AzContext -ErrorAction SilentlyContinue
    return ([bool]$context -and [bool]$context.Account -and "$($context.Subscription.Id)" -eq $Subscription -and [bool]$Subscription)
}
