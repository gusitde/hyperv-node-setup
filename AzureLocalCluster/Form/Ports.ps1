# The ports of the new system, and which of them the cluster uses. Azure Local joins the ports for management and
# the VMs into one virtual switch, and gives storage two ports of its own when storage goes through switches. Which
# port is cabled where is known at the server alone: the task reads the ports on the new system, proposes the port
# that holds the address of the server with its twin, and asks. The answers are kept in the parameters file, so
# that a later run proposes them. Nothing is changed on the server here.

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

# The ports of the first server of the plan. The new system is opened as its local administrator and proven by its
# service tag first (NewSystem/Remote.ps1); the password is asked once in a run.
function Get-FormPorts {
    param($Ctx, $Server)
    $Ctx.NewServer = $null
    $Ctx.Idrac = @{ Plan = $Server; Index = "$($Server.order)"; Session = $null }
    $opened = Open-ChapterTwoNewServer -Ctx $Ctx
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

# Why the named ports cannot be used for that purpose, or ''. $For: management or storage. $Address: the address
# of the server, which one of the management ports must hold. $Taken: the ports that are used already.
function Get-FormPortsDoubt {
    param($Ports, [string[]]$Names, [string]$For, [string]$Address = '', [string[]]$Taken = @())
    $chosen = @()
    foreach ($name in @($Names)) {
        $port = @($Ports | Where-Object { "$($_.Name)" -ieq $name })[0]
        if (-not $port) { return "the server has no port named $name" }
        if (-not $port.Up) { return "the port $($port.Name) has no link" }
        if ($Taken -contains "$($port.Name)") { return "the port $($port.Name) carries management and the VMs already" }
        $chosen += $port
    }
    if (@($chosen | ForEach-Object { "$($_.Name)" } | Sort-Object -Unique).Count -ne $chosen.Count) { return 'a port is named twice' }
    $kinds = @($chosen | ForEach-Object { "$(Get-FormPortFamily -Port $_)|$($_.Speed)" } | Sort-Object -Unique)
    if ($kinds.Count -gt 1) { return 'the ports are not of the same kind and speed, and Azure Local joins equal ports only' }
    if ($For -eq 'storage' -and $chosen.Count -ne 2) { return 'storage takes two ports' }
    $holds = @($chosen | Where-Object { @($_.Addresses) -contains $Address }).Count
    if ($For -eq 'management' -and $holds -eq 0) { return "none of them holds the address of the server ($Address)" }
    return ''
}

# One list of ports, typed by their names with commas. Enter takes the list in [ ]. Without one, Enter gives the
# question up, or means no port when the question may stay open ($Open says so; the word none does the same). A
# list that cannot be used is said with the reason and asked again, three times at most. Returns the names as the
# server spells them.
function Read-FormPortList {
    param($Ports, [string]$Text, [string]$For, [string[]]$Proposal = @(), [string]$Address = '', [string[]]$Taken = @(), [string]$Open = '')
    $prompt = "  $Text (Enter cancels)"
    if ($Open) { $prompt = "  $Text (Enter = $Open)" }
    if (@($Proposal).Count -gt 0) { $prompt = "  $Text [$(@($Proposal) -join ', ')]" }
    for ($try = 1; $try -le 3; $try++) {
        $typed = "$(Read-Answer $prompt)".Trim()
        if (-not $typed) { $typed = @($Proposal) -join ', ' }
        if ($Open -and (-not $typed -or $typed -ieq 'none')) { return @() }
        if (-not $typed) { throw "no answer came for: $Text" }
        $names = @($typed -split '[,;]' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $doubt = Get-FormPortsDoubt -Ports $Ports -Names $names -For $For -Address $Address -Taken $Taken
        if (-not $doubt) { return @($names | ForEach-Object { $name = $_; "$(@($Ports | Where-Object { "$($_.Name)" -ieq $name })[0].Name)" }) }
        Write-ParametersDoubt -Typed $typed -Doubt $doubt
    }
    throw "three answers could not be used for: $Text"
}

# What an earlier run answered, when the server still has those ports for that purpose; else the fallback.
function Get-FormPortsKept {
    param($Ports, [string[]]$Kept, [string]$For, [string]$Address = '', [string[]]$Taken = @(), [string[]]$Fallback = @())
    if (@($Kept).Count -eq 0) { return @($Fallback) }
    if (Get-FormPortsDoubt -Ports $Ports -Names $Kept -For $For -Address $Address -Taken $Taken) { return @($Fallback) }
    return @($Kept)
}

# The questions of task 15.3 about the ports: reads them on the server, shows them, asks which carry management
# and the VMs and which carry storage, and keeps the answers in the parameters file. Returns @{ Management;
# Storage }. Throws when no port of the server holds its planned address: the plan and the server then differ.
function Read-FormPortsPlan {
    param($Ctx, $Place, $Plan)
    $server = @($Place.Servers)[0]
    $address = "$($server.address)"
    $ports = @(Get-FormPorts -Ctx $Ctx -Server $server)
    Write-FormPorts -Ports $ports
    $proposal = @(Get-FormPortsProposal -Ports $ports -Address $address)
    $differ = "no port of $($server.name) holds its planned address $($address): the plan and the server differ"
    if ($proposal.Count -eq 0) { throw "$differ. Nothing was sent to Azure" }
    Write-Explain @('Azure Local joins the ports for management and the VMs into one virtual switch: name the ports that are',
        'cabled to the management network, one or two of the same kind. Storage needs two ports of its own, through',
        'switches, from the second server on: with none now, storage is set when a second server joins (step 16).',
        'Ports are typed by their names as the server shows them, with commas between them, like NIC1, NIC2.')
    $first = @(Get-FormPortsKept -Ports $ports -Kept $Plan.Ports.Management -For 'management' -Address $address -Fallback $proposal)
    $management = @(Read-FormPortList -Ports $ports -Text 'Ports for management and the VMs' -For 'management' -Proposal $first -Address $address)
    $second = @(Get-FormPortsKept -Ports $ports -Kept $Plan.Ports.Storage -For 'storage' -Taken $management)
    $ask = @{ Ports = $ports; Text = 'Ports for storage, through switches (two), or none'; For = 'storage'; Proposal = $second; Taken = $management }
    $storage = @(Read-FormPortList @ask -Open 'none for now')
    Save-ChapterTwoParameters -Sections ([ordered]@{ deployment = [ordered]@{ managementPorts = @($management); storagePorts = @($storage) } })
    $said = 'none for now'
    if ($storage.Count -gt 0) { $said = "$($storage -join ', '), VLANs $(@($Plan.Vlans)[0]) and $(@($Plan.Vlans)[1])" }
    Write-Line 'INFO' "Ports: management and the VMs on $($management -join ', '); storage: $said."
    return @{ Management = $management; Storage = $storage }
}
