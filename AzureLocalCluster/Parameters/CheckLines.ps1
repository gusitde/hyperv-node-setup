# The lines of task 9.3: each parameter of the new cluster against what is there today. A line reads OK, MISSING
# or NOT CHECKED (Requirements/Lines.ps1). A read that fails is NOT CHECKED with the reason, never OK. Nothing is
# changed: the reads are in CheckRead.ps1.

# The lines of the task, by their id.
$script:CheckTexts = [ordered]@{ 'P-1' = 'Every value of the file keeps its rule'
    'P-2' = 'The name of the cluster is free in Active Directory and in DNS'
    'P-3' = 'The names of the servers are free in Active Directory and in DNS'
    'P-4' = 'The addresses of the servers answer nobody and stand in no DNS record'
    'P-5' = 'The six addresses answer nobody and stand in no DNS record'
    'P-6' = 'The place of the new OU is there, and the OU is not there yet'
    'P-7' = 'The name of the deployment account is free in Active Directory'
    'P-8' = 'The name of the vault is free in Azure'
    'P-9' = 'The name of the storage account for the witness is free in Azure'
    'P-10' = 'The install image is there'
    'P-11' = 'Every time server answers a time query'
    'P-12' = 'The gateway answers'
    'P-13' = 'Every DNS server answers and knows the domain'
    'P-14' = 'Every iDRAC answers at its address'
    'P-15' = 'The OU that is there already holds no computer and no OU'
    'P-16' = 'The deployment account that is there already is in the OU, enabled, its password never expiring'
    'P-17' = 'The OU is prepared as Microsoft''s tool prepares it: the rights of the account, the policies blocked' }

# One line with its result. A line that is not OK says what sets it right.
function Get-CheckLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:CheckTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# One line from a read. $Read gives what is in the way, as texts: none makes the line OK with $Good, any makes it
# MISSING with $Do. A read that throws makes it NOT CHECKED with the reason.
function Get-CheckLineRead {
    param([string]$Id, [scriptblock]$Read, [string]$Good, [string]$Do)
    try { $inTheWay = @(& $Read) }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $script:CheckTexts[$Id] -Problem $_) }
    if ($inTheWay.Count -eq 0) { return (Get-CheckLine -Id $Id -Result 'OK' -Found $Good) }
    return (Get-CheckLine -Id $Id -Result 'MISSING' -Found ($inTheWay -join '; ') -Do $Do)
}

# Where a computer name is taken already: in Active Directory, in DNS. Nothing when it is free.
function Get-CheckNameTaken {
    param([string]$Name, [string]$Domain)
    if (Test-ChapterTwoComputerThere -Name $Name) { "$Name has a computer account in Active Directory" }
    $full = "$Name.$Domain".TrimEnd('.')
    $records = @(Get-ChapterTwoDnsRecords -Name $full)
    if ($records.Count -gt 0) { "$Name stands in DNS ($($records -join ', '))" }
}

# P-2 and P-3: the names of the cluster and of its servers.
function Get-CheckNameLines {
    param($File)
    $domain = "$($File.cluster.domain)"
    $cluster = "$($File.cluster.name)"
    $servers = @($File.servers | ForEach-Object { "$($_.name)" })
    $do = 'Choose another name in task 9.2, or remove what holds the name.'
    $free = 'no computer account and no DNS record has it'
    Get-CheckLineRead -Id 'P-2' -Read { Get-CheckNameTaken -Name $cluster -Domain $domain } -Good $free -Do $do
    $each = { $servers | ForEach-Object { Get-CheckNameTaken -Name $_ -Domain $domain } }
    Get-CheckLineRead -Id 'P-3' -Read $each -Good "$free ($($servers -join ', '))" -Do $do
}

# What is known of one address: @{ Answers; Records }: how a machine answers at it ('' when none does), and the
# names that DNS holds for it.
function Get-CheckAddressState {
    param([string]$Address)
    return @{ Answers = (Get-ChapterTwoAddressAnswer -Address $Address); Records = @(Get-ChapterTwoDnsRecords -Name $Address -Type 'PTR') }
}

# P-4: the addresses of the servers. A DNS record for one is in the way. A machine that answers at one may be the
# server itself, before its install, or another machine: that cannot be told from here, so the line is NOT CHECKED
# then, and never OK.
function Get-CheckServerAddressLine {
    param($File)
    $records = @()
    $answers = @()
    try {
        foreach ($address in @($File.servers | ForEach-Object { "$($_.address)" })) {
            $state = Get-CheckAddressState -Address $address
            if ($state.Records.Count -gt 0) { $records += "$address stands in DNS ($($state.Records -join ', '))" }
            if ($state.Answers) { $answers += "$address answers ($($state.Answers))" }
        }
    }
    catch { return (New-ChapterTwoLineUnread -Id 'P-4' -Text $script:CheckTexts['P-4'] -Problem $_) }
    $doRecord = 'Remove the record, or choose another address in task 9.2.'
    if ($records.Count -gt 0) { return (Get-CheckLine -Id 'P-4' -Result 'MISSING' -Found ($records -join '; ') -Do $doRecord) }
    $which = 'it cannot be told from here whether that is the server itself, before its install, or another machine'
    $unknown = @{ Result = 'NOT CHECKED'; Found = "$($answers -join '; '): $which"; Do = 'Step 13 reads the address on the server itself.' }
    if ($answers.Count -gt 0) { return (Get-CheckLine -Id 'P-4' @unknown) }
    return (Get-CheckLine -Id 'P-4' -Result 'OK' -Found 'no machine answers at them, and no DNS record names them')
}

# P-5: the six addresses for the cluster's own services. A machine that answers at one, or a DNS record for one,
# is in the way.
function Get-CheckPoolLine {
    param($File)
    $first = ConvertTo-ParametersNumber "$($File.network.servicesFirst)"
    $six = @(0..5 | ForEach-Object { ConvertTo-ParametersAddress ($first + $_) })
    $read = {
        foreach ($address in $six) {
            $state = Get-CheckAddressState -Address $address
            if ($state.Answers) { "$address answers ($($state.Answers))" }
            if ($state.Records.Count -gt 0) { "$address stands in DNS ($($state.Records -join ', '))" }
        }
    }
    $good = "no machine answers at $($six[0]) to $($six[5]), and no DNS record names one of them"
    return (Get-CheckLineRead -Id 'P-5' -Read $read -Good $good -Do 'Choose six other addresses in task 9.2, or free these.')
}

# P-6 and P-7: the unit of the new cluster and its deployment account. An OU that was there already (task 9.2) is
# read as Microsoft's tool prepares one instead: lines P-15 to P-17 (Prepared.ps1).
function Get-CheckDirectoryLines {
    param($File)
    if ($File.cluster.unitExisting) { return (Get-CheckPreparedLines -File $File) }
    $place = "$($File.directory.unitPlace)"
    $unit = "$($File.cluster.unitPath)"
    $account = "$($File.cluster.deploymentAccount)"
    $unitRead = {
        $doubt = Get-ChapterTwoUnitPathDoubt -Path $unit
        if ($doubt) { return "the unit $unit cannot be used: $doubt" }
        if (-not (Test-ChapterTwoDirectoryPath -Path $place)) { return "the place $place is not there" }
        if (Test-ChapterTwoDirectoryPath -Path $unit) { "the unit $unit is there already" }
        Get-ChapterTwoNamesakeDoubt -Namesakes @(Get-ChapterTwoUnitNamesakes -Path $unit) | Where-Object { $_ }
    }
    $doUnit = 'Task 7.2 names the place and task 9.2 the unit. A unit that an earlier try left is removed first.'
    Get-CheckLineRead -Id 'P-6' -Read $unitRead -Good "the place is there, and it holds no unit $($File.cluster.unit)" -Do $doUnit
    $accountRead = { if (Get-ChapterTwoDirectoryUser -SignIn $account) { "Active Directory has an account $account already" } }
    $doAccount = 'Choose another name in task 9.2, or remove the account that an earlier try left.'
    Get-CheckLineRead -Id 'P-7' -Read $accountRead -Good "Active Directory has no account $account" -Do $doAccount
}

# P-8 for a vault that is there already, in the resource group of the new cluster: it must give its rights by roles,
# as step 15 gives the servers a role on it (Get-ChapterTwoVaultFacts). A vault that is closed to the public network
# is NOT CHECKED, never OK: whether this server and the servers are let in cannot be read from here.
function Get-CheckVaultLine {
    param([string]$Id, $Azure, [string]$Name, [string]$Ours)
    try { $vault = Get-ChapterTwoVaultFacts -Subscription "$($Azure.subscriptionId)" -Group "$($Azure.resourceGroup)" -Name $Name }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $script:CheckTexts[$Id] -Problem $_) }
    $other = 'in task 9.2'
    if (-not $vault.Rbac) {
        $found = "$Ours, and it gives its rights by access policies: step 15 gives the servers a role on it"
        return (Get-CheckLine -Id $Id -Result 'MISSING' -Found $found -Do "Choose a vault that gives its rights by roles (Azure RBAC), or a new one, $other.")
    }
    if (-not $vault.Closed) { return (Get-CheckLine -Id $Id -Result 'OK' -Found "$Ours; it gives its rights by roles") }
    $found = "$Ours; it gives its rights by roles, and $($vault.Closed): whether step 15 and the servers reach it was not read"
    $do = "Let this server and the servers in (the networking of the vault), or choose another vault, or a new one, $other."
    return (Get-CheckLine -Id $Id -Result 'NOT CHECKED' -Found $found -Do $do)
}

# One line about a name in Azure, from what Azure says of it (free, ours, taken). $What: 'vault' or 'storage account'.
function Get-CheckAzureLine {
    param([string]$Id, $File, [string]$Kind, [string]$What, [string]$Name)
    $signIn = 'Choose step 7 (task 7.2 signs in), then this step again.'
    $azure = $File.azure
    $noWindow = 'this window is not signed in to the subscription of the new cluster'
    $signedIn = Test-ChapterTwoAzureWindow -Subscription "$($azure.subscriptionId)"
    if (-not $signedIn) { return (Get-CheckLine -Id $Id -Result 'NOT CHECKED' -Found $noWindow -Do $signIn) }
    try { $state = Get-ChapterTwoAzureNameState -Subscription "$($azure.subscriptionId)" -Group "$($azure.resourceGroup)" -Kind $Kind -Name $Name }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $script:CheckTexts[$Id] -Problem $_) }
    if ($state -eq 'free') { return (Get-CheckLine -Id $Id -Result 'OK' -Found "Azure has the name $Name free") }
    $ours = "the $What $Name is there already, in the resource group of the new cluster"
    if ($state -eq 'ours' -and $Kind -eq 'vault') { return (Get-CheckVaultLine -Id $Id -Azure $azure -Name $Name -Ours $ours) }
    if ($state -eq 'ours') { return (Get-CheckLine -Id $Id -Result 'OK' -Found $ours) }
    $taken = "Azure has the name $Name taken: by another $What, or by a deleted one that still holds its name"
    return (Get-CheckLine -Id $Id -Result 'MISSING' -Found $taken -Do 'Choose another name in task 9.2.')
}

# P-10: the install image. No image named yet is NOT CHECKED: the image may come later, and is never taken as there.
function Get-CheckImageLine {
    param($File)
    $path = "$($File.cluster.installImage)"
    $later = @{ Result = 'NOT CHECKED'; Found = 'no install image is named yet'; Do = 'Task 9.2 asks for it once it is on this server.' }
    if (-not $path) { return (Get-CheckLine -Id 'P-10' @later) }
    $why = Test-IsoFile $path
    if ($why) { return (Get-CheckLine -Id 'P-10' -Result 'MISSING' -Found "$($path): $why" -Do 'Task 9.2 asks for its path again.') }
    return (Get-CheckLine -Id 'P-10' -Result 'OK' -Found "$path is there")
}

# P-11: the time servers, each asked for the time from this server. None named is MISSING: Azure and Active
# Directory refuse a server whose clock is off, so a new server needs a time source before anything else.
function Get-CheckTimeLine {
    param($File)
    $named = @($File.network.timeServers | Where-Object { $_ } | ForEach-Object { "$_" })
    if ($named.Count -eq 0) { return (Get-CheckLine -Id 'P-11' -Result 'MISSING' -Found 'the parameters name no time server' -Do 'Task 9.2 asks them.') }
    $read = { @($named | Where-Object { -not (Test-ChapterTwoTimeAnswer -Server $_) } | ForEach-Object { "$_ does not answer a time query" }) }
    $do = 'Name time servers that answer in task 9.2, or open UDP 123 on the way to them.'
    return (Get-CheckLineRead -Id 'P-11' -Read $read -Good "$($named.Count) time server(s) answer: $($named -join ', ')" -Do $do)
}

# P-12: the gateway of the management network answers a ping, or stands in the neighbour table of this server. One
# that does not answer reads NOT CHECKED, never MISSING: a gateway may refuse pings, and this server may stand in
# another network than the new servers.
function Get-CheckGatewayLine {
    param($File)
    $gateway = "$($File.network.gateway)"
    try { $answer = Get-ChapterTwoAddressAnswer -Address $gateway }
    catch { return (New-ChapterTwoLineUnread -Id 'P-12' -Text $script:CheckTexts['P-12'] -Problem $_) }
    if ($answer) { return (Get-CheckLine -Id 'P-12' -Result 'OK' -Found "the gateway $gateway answers ($answer)") }
    $found = "the gateway $gateway answers no ping from this server and is not in its neighbour table: it may refuse pings"
    return (Get-CheckLine -Id 'P-12' -Result 'NOT CHECKED' -Found $found -Do 'Check the address of the gateway in task 9.2, and the way to it.')
}

# P-13: the DNS servers. Each answers this server and knows the domain controllers of the domain: the new servers
# find the domain through them. One that answers without them is MISSING. One that does not answer is NOT CHECKED,
# with the reason: the way from this server may be closed where the way of the new servers is open.
function Get-CheckDnsLine {
    param($File)
    $domain = "$($File.cluster.domain)"
    $named = @($File.network.dnsServers | Where-Object { $_ } | ForEach-Object { "$_" })
    $unknown = @(); $silent = @()
    foreach ($server in $named) {
        try { if ((Get-ChapterTwoDnsDomainState -Server $server -Domain $domain) -ne 'knows') { $unknown += $server } }
        catch { $silent += "$server ($((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()))" }
    }
    $do = 'Name the DNS servers of the domain in task 9.2.'
    if ($unknown.Count -gt 0) { return (Get-CheckLine -Id 'P-13' -Result 'MISSING' -Found "$($unknown -join ', '): no domain controller of $domain" -Do $do) }
    $way = 'Check the addresses of the DNS servers in task 9.2, and UDP and TCP 53 on the way to them.'
    if ($silent.Count -gt 0) { return (Get-CheckLine -Id 'P-13' -Result 'NOT CHECKED' -Found "no answer from $($silent -join '; ')" -Do $way) }
    $good = "$($named.Count) DNS server(s) answer and know the domain controllers of ${domain}: $($named -join ', ')"
    return (Get-CheckLine -Id 'P-13' -Result 'OK' -Found $good)
}

# P-14: the iDRAC of every server answers on its port (443 unless the parameters name another), from this server: the
# install of step 14 works through it.
function Get-CheckIdracLine {
    param($File)
    $places = @($File.servers | ForEach-Object { ConvertTo-IdracPlace "$($_.idrac)" } | Where-Object { $_ })
    $read = {
        foreach ($place in $places) {
            if (-not (Test-TcpPort -ComputerName $place.Address -Port $place.Port)) { "$($place.Address) does not answer on TCP $($place.Port)" }
        }
    }
    $good = "$($places.Count) iDRAC(s) answer: $(@($places | ForEach-Object { "$($_.Address) on TCP $($_.Port)" }) -join ', ')"
    return (Get-CheckLineRead -Id 'P-14' -Read $read -Good $good -Do 'Check the address of each iDRAC in task 9.2, and the way to it.')
}

# Every line of the task. With a value of the file that breaks its rule, nothing is asked about any value: the
# other lines read NOT CHECKED until the file is right.
function Get-CheckLines {
    param($File)
    $flat = ConvertTo-ParametersFlat -Sections $File
    $doubts = @(Get-ParametersDoubts -Flat $flat) + @(Get-ChapterTwoUnitMismatch -File $File | Where-Object { $_ })
    # an OU that is there already is read as Microsoft's tool prepares it (P-15 to P-17); with a new account in it, the
    # name of the account must be free (P-7) in place of P-16
    $unit = @('P-15', 'P-16', 'P-17')
    if ($File.cluster.unitExisting) { $unit = @('P-6', 'P-7'); if (-not $File.cluster.accountExisting) { $unit = @('P-6', 'P-16') } }
    $skip = @('P-1') + @(if (-not "$($File.cluster.witness)") { 'P-9' }) + $unit
    $ids = @($script:CheckTexts.Keys | Where-Object { $skip -notcontains $_ })
    if ($doubts.Count -gt 0) {
        $held = @{ Result = 'NOT CHECKED'; Found = 'a value of the file cannot be used (P-1)'; Do = 'Set it right in task 9.2 first.' }
        Get-CheckLine -Id 'P-1' -Result 'MISSING' -Found ($doubts -join '; ') -Do 'Task 9.2 asks each value again.'
        return ($ids | ForEach-Object { Get-CheckLine -Id $_ @held })
    }
    Get-CheckLine -Id 'P-1' -Result 'OK' -Found "$($flat.Count) values were read through their rules"
    Get-CheckNameLines -File $File
    Get-CheckServerAddressLine -File $File
    Get-CheckPoolLine -File $File
    Get-CheckDirectoryLines -File $File
    Get-CheckAzureLine -Id 'P-8' -File $File -Kind 'vault' -What 'vault' -Name "$($File.cluster.vault)"
    $witness = @{ Id = 'P-9'; File = $File; Kind = 'storage'; What = 'storage account'; Name = "$($File.cluster.witness)" }
    if ($ids -contains 'P-9') { Get-CheckAzureLine @witness }
    Get-CheckImageLine -File $File
    Get-CheckTimeLine -File $File
    Get-CheckGatewayLine -File $File
    Get-CheckDnsLine -File $File
    Get-CheckIdracLine -File $File
}
