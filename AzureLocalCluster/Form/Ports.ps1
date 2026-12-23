# The ports of the new system, and which of them the cluster uses. Azure Local joins the ports for management and
# the VMs into one virtual switch, and gives storage two ports of its own when storage goes through switches. Which
# port is cabled where is known at the server alone: the task reads the ports on the new system, proposes the port
# that holds the address of the server with its twin, and asks. Azure takes one list of names for all servers: when
# two servers start the cluster, the ports are read on both, and a name is taken only when both have such a port of
# the same kind and speed. The answers are kept in the parameters file, so that a later run proposes them. Nothing
# is changed on the server here.

# The ports, read on the new system: name, kind, link, speed, and the IPv4 addresses that each holds.
$script:FormPortsRead = {
    $held = @{}
    foreach ($ip in @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue)) {
        $held["$($ip.InterfaceAlias)"] = @($held["$($ip.InterfaceAlias)"] | Where-Object { $_ }) + @("$($ip.IPAddress)")
    }
    $one = { param($a) @{ Name = "$($a.Name)"; Kind = "$($a.InterfaceDescription)"; Up = ("$($a.Status)" -eq 'Up'); Speed = [long]$a.Speed
            Addresses = @($held["$($a.Name)"] | Where-Object { $_ }) } }
    @(Get-NetAdapter -Physical -ErrorAction Stop | Sort-Object Name | ForEach-Object { & $one $_ })
}

# One server of the plan, opened as its local administrator and proven by its service tag first (NewSystem/Remote.ps1);
# the password is asked once in a run. $Accounts: the names that this account can have, the likeliest first.
function Open-FormServer {
    param($Ctx, $Server, [string[]]$Accounts = @('Administrator'))
    $Ctx.NewServer = $null
    $Ctx.Idrac = @{ Plan = $Server; Index = "$($Server.order)"; Session = $null }
    return (Open-ChapterTwoNewServer -Ctx $Ctx -Accounts $Accounts)
}

# The ports of one server of the plan.
function Get-FormPorts {
    param($Ctx, $Server)
    $opened = Open-FormServer -Ctx $Ctx -Server $Server
    return @(Invoke-ChapterTwoOnNewServer -Server $opened -Script $script:FormPortsRead)
}

# The kind of a port without the number that Windows gives the second port of a card.
function Get-FormPortFamily {
    param($Port)
    return ("$($Port.Kind)" -replace '\s*#\d+$', '').Trim()
}

# The speed of a port in words.
function Get-FormPortSpeed {
    param($Port)
    if (-not $Port.Up -or [long]$Port.Speed -le 0) { return '' }
    if ([long]$Port.Speed -ge 1000000000) { return "$([math]::Round([long]$Port.Speed / 1000000000)) Gbit/s" }
    return "$([math]::Round([long]$Port.Speed / 1000000)) Mbit/s"
}

# Shows the ports as a list.
function Write-FormPorts {
    param($Ports)
    $link = @('no link', 'link')
    $row = { param($p) [pscustomobject]@{ Port = "$($p.Name)"; Kind = "$($p.Kind)"; Link = $link[[int][bool]$p.Up]
            Speed = (Get-FormPortSpeed -Port $p); Address = (@($p.Addresses) -join ', ') } }
    Write-Table @($Ports | ForEach-Object { & $row $_ })
}

# The ports of every server of the plan, each list read on its new system and shown: one @{ Name; Address; Ports } per
# server, in their order. Throws when no port of a server holds its planned address: the plan and the server differ.
function Get-FormPortsFound {
    param($Ctx, $Place)
    foreach ($server in @($Place.Servers)) {
        $one = @{ Name = "$($server.name)"; Address = "$($server.address)"; Ports = @(Get-FormPorts -Ctx $Ctx -Server $server) }
        if (@($Place.Servers).Count -gt 1) { Write-Line 'INFO' "The ports of $($one.Name):" }
        Write-FormPorts -Ports $one.Ports
        $holds = @($one.Ports | Where-Object { @($_.Addresses) -contains $one.Address }).Count
        $differ = "no port of $($one.Name) holds its planned address $($one.Address): the plan and the server differ"
        if ($holds -eq 0) { throw "$differ. Nothing was sent to Azure" }
        $one
    }
}

# The ports that are proposed for management and the VMs: the port that holds the address of the server, and one
# more with a link that is of the same kind and speed. Empty when no port holds that address.
function Get-FormPortsProposal {
    param($Ports, [string]$Address)
    $main = @($Ports | Where-Object { @($_.Addresses) -contains $Address })[0]
    if (-not $main) { return @() }
    $family = Get-FormPortFamily -Port $main
    $same = { param($p) [long]$p.Speed -eq [long]$main.Speed -and (Get-FormPortFamily -Port $p) -eq $family }
    $twins = @($Ports | Where-Object { $_.Up -and $_.Name -ne $main.Name -and (& $same $_) })
    return @("$($main.Name)") + @($twins | Select-Object -First 1 | ForEach-Object { "$($_.Name)" })
}

# Why Azure's own check of the network would refuse one of the ports for an address that it holds, or ''. A port for
# storage has none until the deployment gives it one, and of the management ports only the one with the address of the
# server has one. An address that Windows gives itself (169.254) does not count. A port that asks for an address by DHCP
# gets one as soon as somebody answers there: step 14 switches that off on every port but the management port.
function Get-FormPortsHeld {
    param([object[]]$Ports, [string]$Address)
    foreach ($port in $Ports) {
        $held = @($port.Addresses | Where-Object { "$_" -and "$_" -notlike '169.254.*' })
        if ($held.Count -eq 0 -or ($Address -and $held -contains $Address)) { continue }
        $off = "on the server, Set-NetIPInterface '$($port.Name)' -Dhcp Disabled takes one from DHCP away"
        return "the port $($port.Name) has the address $($held -join ', '), which Azure refuses there ($off)"
    }
    return ''
}

# Why the named ports cannot be used for that purpose, or ''. $For: management or storage. $Address: the address
# of the server, which one of the management ports must hold. $Taken: the ports that are used already. A port can
# say itself what uses it (Use: Join/NetRead.ps1 reads it on a server that runs already).
function Get-FormPortsDoubt {
    param($Ports, [string[]]$Names, [string]$For, [string]$Address = '', [string[]]$Taken = @())
    $chosen = @()
    foreach ($name in @($Names)) {
        $port = @($Ports | Where-Object { "$($_.Name)" -ieq $name })[0]
        if (-not $port) { return "the server has no port named $name" }
        if (-not $port.Up) { return "the port $($port.Name) has no link" }
        if (@($port.Use | Where-Object { $_ }).Count -gt 0) { return "the port $($port.Name) is not free: $(@($port.Use) -join ', ')" }
        if ($Taken -contains "$($port.Name)") { return "the port $($port.Name) carries management and the VMs already" }
        $chosen += $port
    }
    if (@($chosen | ForEach-Object { "$($_.Name)" } | Sort-Object -Unique).Count -ne $chosen.Count) { return 'a port is named twice' }
    $kinds = @($chosen | ForEach-Object { "$(Get-FormPortFamily -Port $_)|$($_.Speed)" } | Sort-Object -Unique)
    if ($kinds.Count -gt 1) { return 'the ports are not of the same kind and speed, and Azure Local joins equal ports only' }
    if ($For -eq 'storage' -and $chosen.Count -ne 2) { return 'storage takes two ports' }
    $holds = @($chosen | Where-Object { @($_.Addresses) -contains $Address }).Count
    if ($For -eq 'management' -and $holds -eq 0) { return "none of them holds the address of the server ($Address)" }
    return (Get-FormPortsHeld -Ports $chosen -Address $(if ($For -eq 'management') { $Address } else { '' }))
}

# Why the named ports cannot be used for that purpose on one of the servers, or ''. $Found: the servers with their
# ports (Get-FormPortsFound). A port of one name must be of the same kind and speed on every server.
function Get-FormPortsDoubtAll {
    param($Found, [string[]]$Names, [string]$For, [string[]]$Taken = @())
    $kinds = @()
    foreach ($one in @($Found)) {
        $doubt = Get-FormPortsDoubt -Ports $one.Ports -Names $Names -For $For -Address $one.Address -Taken $Taken
        if ($doubt -and @($Found).Count -gt 1) { return "on $($one.Name), $doubt" }
        if ($doubt) { return $doubt }
        $port = @($one.Ports | Where-Object { "$($_.Name)" -ieq @($Names)[0] })[0]
        $kinds += "$(Get-FormPortFamily -Port $port)|$($port.Speed)"
    }
    if (@($kinds | Sort-Object -Unique).Count -gt 1) { return 'they are not of the same kind and speed on every server' }
    return ''
}

# The list that is proposed, when every server can use those ports for that purpose. Else the reason is said and nothing
# is proposed: a person then names the ports, or mends what is wrong first.
function Select-FormPortsUsable {
    param($Found, [string[]]$Names, [string]$For, [string[]]$Taken = @())
    if (@($Names).Count -eq 0) { return @() }
    $doubt = Get-FormPortsDoubtAll -Found $Found -Names $Names -For $For -Taken $Taken
    if (-not $doubt) { return @($Names) }
    Write-ChapterTwoWrapped -Status 'WARN' -Text "Not proposed for $($For): $($Names -join ', '), because $doubt"
    return @()
}

# The ports that are proposed for storage when two servers start the cluster: two with a link that no other traffic
# uses, of one kind and of the highest speed, in the order of their names. Empty when not every server has such two.
function Get-FormStorageProposal {
    param($Found, [string[]]$Taken)
    $open = @(@($Found)[0].Ports | Where-Object { $_.Up -and $Taken -notcontains "$($_.Name)" })
    $pairs = @($open | Group-Object { "$(Get-FormPortFamily -Port $_)|$($_.Speed)" } | Where-Object { $_.Count -ge 2 })
    $best = @($pairs | Sort-Object { [long]@($_.Group)[0].Speed } -Descending)[0]
    if (-not $best) { return @() }
    $names = @($best.Group | ForEach-Object { "$($_.Name)" } | Sort-Object | Select-Object -First 2)
    return @(Select-FormPortsUsable -Found $Found -Names $names -For 'storage' -Taken $Taken)
}

# One list of ports, typed by their names with commas. Enter takes the list in [ ]. Without one, Enter gives the
# question up, or means no port when the question may stay open ($Open says so; the word none does the same). A
# list that cannot be used is said with the reason and asked again, three times at most. Returns the names as the
# first server spells them.
function Read-FormPortList {
    param($Found, [string]$Text, [string]$For, [string[]]$Proposal = @(), [string[]]$Taken = @(), [string]$Open = '')
    $ports = @($Found)[0].Ports
    $prompt = "  $Text (Enter cancels)"
    if ($Open) { $prompt = "  $Text (Enter = $Open)" }
    if (@($Proposal).Count -gt 0) { $prompt = "  $Text [$(@($Proposal) -join ', ')]" }
    for ($try = 1; $try -le 3; $try++) {
        $typed = "$(Read-Answer $prompt)".Trim()
        if (-not $typed) { $typed = @($Proposal) -join ', ' }
        if ($Open -and (-not $typed -or $typed -ieq 'none')) { return @() }
        if (-not $typed) { throw "no answer came for: $Text" }
        $names = @($typed -split '[,;]' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $doubt = Get-FormPortsDoubtAll -Found $Found -Names $names -For $For -Taken $Taken
        if (-not $doubt) { return @($names | ForEach-Object { $name = $_; "$(@($ports | Where-Object { "$($_.Name)" -ieq $name })[0].Name)" }) }
        Write-ParametersDoubt -Typed $typed -Doubt $doubt
    }
    throw "three answers could not be used for: $Text"
}

# What an earlier run answered, when every server still has those ports for that purpose; else the fallback.
function Get-FormPortsKept {
    param($Found, [string[]]$Kept, [string]$For, [string[]]$Taken = @(), [string[]]$Fallback = @())
    if (@($Kept).Count -eq 0) { return @($Fallback) }
    if (Get-FormPortsDoubtAll -Found $Found -Names $Kept -For $For -Taken $Taken) { return @($Fallback) }
    return @($Kept)
}

# What the person must know before the questions about the ports, for one server and for two.
function Write-FormPortsHelp {
    param([int]$Servers)
    $text = @('Azure Local joins the ports for management and the VMs into one virtual switch: name the ports that are',
        'cabled to the management network, one or two of the same kind. Storage needs two ports of its own, through',
        'switches, from the second server on: with none now, storage is set when a second server joins (step 18).',
        'Ports are typed by their names as the server shows them, with commas between them, like NIC1, NIC2.')
    if ($Servers -gt 1) {
        $text[2] = 'switches: the first that is named carries the first storage VLAN, the second one the other VLAN.'
        $text[3] = 'Ports are typed by their names with commas between them, like NIC1, NIC2: the same names on every server.'
    }
    Write-Explain $text
}

# The question about the ports for storage. One server may leave it open. Two servers need two ports: without a pair
# to propose, Enter cancels, and no plan is sent.
function Read-FormStoragePorts {
    param($Found, $Plan, [string[]]$Taken)
    $kept = @{ Found = $Found; Kept = $Plan.Ports.Storage; For = 'storage'; Taken = $Taken }
    $ask = @{ Text = 'Ports for storage, through switches (two), or none'; Open = 'none for now' }
    if (@($Found).Count -gt 1) {
        $ask = @{ Text = "Ports for storage, two (the first on VLAN $(@($Plan.Vlans)[0]), the second on $(@($Plan.Vlans)[1]))" }
        $kept.Fallback = @(Get-FormStorageProposal -Found $Found -Taken $Taken)
    }
    return @(Read-FormPortList @ask -Found $Found -For 'storage' -Proposal @(Get-FormPortsKept @kept) -Taken $Taken)
}

# The questions of task 15.3 about the ports: reads them on every server, shows them, asks which carry management
# and the VMs and which carry storage, and keeps the answers in the parameters file. Returns @{ Management; Storage }.
function Read-FormPortsPlan {
    param($Ctx, $Place, $Plan)
    $found = @(Get-FormPortsFound -Ctx $Ctx -Place $Place)
    $proposal = @(Get-FormPortsProposal -Ports $found[0].Ports -Address $found[0].Address)
    $proposal = @(Select-FormPortsUsable -Found $found -Names $proposal -For 'management')
    Write-FormPortsHelp -Servers $found.Count
    $first = @(Get-FormPortsKept -Found $found -Kept $Plan.Ports.Management -For 'management' -Fallback $proposal)
    $management = @(Read-FormPortList -Found $found -Text 'Ports for management and the VMs' -For 'management' -Proposal $first)
    $storage = @(Read-FormStoragePorts -Found $found -Plan $Plan -Taken $management)
    Save-ChapterTwoParameters -Sections ([ordered]@{ deployment = [ordered]@{ managementPorts = @($management); storagePorts = @($storage) } })
    $said = 'none for now'
    if ($storage.Count -gt 0) { $said = "$($storage -join ', '), VLANs $(@($Plan.Vlans)[0]) and $(@($Plan.Vlans)[1])" }
    $text = "Ports: management and the VMs on $($management -join ', '); storage: $said."
    if ($text.Length -le 98) { Write-Line 'INFO' $text } else { Write-ChapterTwoWrapped -Status 'INFO' -Text $text }
    return @{ Management = $management; Storage = $storage }
}
