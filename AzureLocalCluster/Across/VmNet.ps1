# What a move between two clusters does to the network of a VM, for the tasks V.1 and V.5. The VM is shut down, copied
# and started anew: a card with a dynamic MAC address has another one then, a DHCP service gives it another address, or
# none when its range is used up, and the switch ports of the new node may not carry its VLAN. Such a VM still answers
# Hyper-V (heartbeat): seen on a real run, where task V.5 read OK for a VM whose Windows had given itself 169.254.x.
# The words, the ping and the wait are those of step 5 (HyperVNode/Phases/MoveVerify.ps1). Everything here only reads.

# The addresses of a network that some cards report: IPv4 addresses that say something about the VM (Test-MoveIpv4).
function Get-AcrossIps {
    param([object[]]$Cards)
    return @($Cards | Where-Object { $_ } | ForEach-Object { $_.Ips } | Where-Object { Test-MoveIpv4 -Ip "$_" } | ForEach-Object { "$_" })
}

# The ports that a server often answers on. They are tried when no address of a VM answers a ping: many a firewall drops pings, and says nothing about
# the network by that.
$script:AcrossDoors = @(3389, 445, 22, 443, 80, 5985)

# The first address and port of a VM that takes a connection from this server now, as 'ip:port', or ''. At most two addresses are tried.
function Get-AcrossDoor {
    param([string[]]$Ips, [int[]]$Ports = $script:AcrossDoors)
    foreach ($ip in @($Ips | Where-Object { $_ } | Select-Object -Unique -First 2)) {
        foreach ($port in $Ports) { if (Test-TcpPort -ComputerName $ip -Port $port -TimeoutMs 1500) { return "${ip}:$port" } }
    }
    return ''
}

# Task V.1: the network of a VM that runs, before its move: the addresses that it reports, and the first of them that
# answers a ping now, or else takes a connection ('' when none does: nothing need be wrong with it, and nothing is proven then).
function Read-AcrossNetBefore {
    param($Ctx)
    $Ctx.IpsBefore = @()
    $Ctx.Answer = ''
    if ("$($Ctx.StateBefore)" -ne 'Running') { return }
    $Ctx.IpsBefore = @(Get-AcrossIps -Cards @($Ctx.Row.cards))
    $Ctx.Answer = Get-MoveGuestAnswer -Row $Ctx.Row
    if ($Ctx.IpsBefore.Count -eq 0) { Write-Line 'INFO' "$($Ctx.Name) reports no address now: its network is not compared after the move."; return }
    $ping = 'none of them answers a ping from this server'
    if ($Ctx.Answer) { $ping = "$($Ctx.Answer) answers a ping" }
    else { $Ctx.Door = Get-AcrossDoor -Ips $Ctx.IpsBefore }
    if ($Ctx.Door) { $ping += ", but $($Ctx.Door) takes a connection" }
    Write-Line 'INFO' "$($Ctx.Name) has the address $($Ctx.IpsBefore -join ', ') now; $ping."
}

# The first address of its network that the VM reports on the node that took it, or '': it is waited for, for at most
# the minutes of the settings, and a line says so. $Probe: see Read-AcrossNetNow.
function Wait-AcrossAddress {
    param($Probe)
    $id = "$($Probe.Id)"
    $fqdn = "$($Probe.Node.Fqdn)"
    $minutes = [int]$Probe.Run.Cfg.GuestStopMinutes
    $look = { $vm = Get-MoveVM -Id $id -Fqdn $fqdn; if ($vm) { Get-AcrossIps -Cards @(Get-MoveCards -Vm $vm) } }
    $now = "$(@(& $look)[0])"
    if ($now) { return $now }
    Write-Line 'INFO' "$($Probe.Name) reports no address of its network yet: waiting for one, for at most $minutes minutes ..."
    $wait = @{ Read = $look; Done = { param($a) "$(@($a)[0])" }; Seconds = 60 * $minutes; PollSeconds = [int]$Probe.Run.Cfg.PollSeconds }
    return "$(@(Wait-ForValue @wait -Patient)[0])"
}

# What is wrong with the network of the VM on the node that took it, as a sentence without its name, or ''. Where an
# address of the VM answered a ping before the move, that address or its new one must answer now; where one took a connection, it or the new
# one must take one on the same port again; where none did, the VM must report an address of a network again, and its network is not proven
# (Unproven). The line of a new address is written here, or by Find-MoveGuestNow.
function Get-AcrossNetWrong {
    param($Ctx, $Probe)
    $before = $Ctx.IpsBefore -join ', '
    if ($Ctx.Answer) {
        if (Test-MoveGuest -Ip $Ctx.Answer) { Write-Line 'INFO' "$($Ctx.Name) answers a ping at $($Ctx.Answer), as before the move."; return '' }
        if (Find-MoveGuestNow -Ctx $Probe -Id 'O.4') { return '' }
        return "it answered a ping at $($Ctx.Answer) before the move and does not now"
    }
    $now = Wait-AcrossAddress -Probe $Probe
    if (-not $now) { return "it had the address $before before the move and has none of its network now" }
    if ($Ctx.Door) { return (Get-AcrossDoorWrong -Ctx $Ctx -Probe $Probe) }
    $Ctx.Unproven = $true
    Write-Line 'INFO' "$($Ctx.Name) has the address $now now (before the move: $before). It answered no ping before the move: look whether its network works."
    return ''
}

# The same for a VM that took a connection before the move: it is waited for, for at most the minutes of the settings, for its programs start anew.
# Only the addresses that the VM itself reports now are tried: another machine can have got its old one meanwhile.
function Get-AcrossDoorWrong {
    param($Ctx, $Probe)
    $port = ("$($Ctx.Door)" -split ':')[-1]
    $id = "$($Probe.Id)"
    $fqdn = "$($Probe.Node.Fqdn)"
    $look = { $vm = Get-MoveVM -Id $id -Fqdn $fqdn; if ($vm) { Get-AcrossDoor -Ips @(Get-AcrossIps -Cards @(Get-MoveCards -Vm $vm)) -Ports @([int]$port) } }
    $wait = @{ Read = $look; Done = { param($d) "$(@($d)[0])" }; Seconds = 60 * [int]$Probe.Run.Cfg.GuestStopMinutes
        PollSeconds = [int]$Probe.Run.Cfg.PollSeconds }
    $door = "$(@(Wait-ForValue @wait -Patient)[0])"
    if (-not $door) { return "it took a connection at $($Ctx.Door) before the move, and takes none on that port now" }
    Write-Line 'INFO' "$($Ctx.Name) takes a connection at $door again (before the move: $($Ctx.Door))."
    return ''
}

# Task V.5: the network of a VM on the node that took it. The WARN lines of a dynamic MAC address come first: a VM that
# ran has another one now, and one that is off gets another one when task V.6 starts it; their command gives a card its
# old address back. Then the network of a VM that runs: Ctx.NetLost is '' or says what is wrong, and a WARN line names
# the likely cause. The probe is the context that the checks of step 5 work with.
function Read-AcrossNetNow {
    param($Ctx)
    $Ctx.NetLost = ''
    $node = $Ctx.Scan.Node
    $state = "$((Get-MoveVM -Id $Ctx.Id -Fqdn "$($node.Fqdn)").State)"
    foreach ($line in @(Get-MoveVerifyWarnings -Row $Ctx.Row -Plan $Ctx.Plan -Way 'to the cluster')) { Write-LineCommand 'WARN' $line }
    if ($state -ne 'Running' -or @($Ctx.IpsBefore).Count -eq 0) { return }
    $probe = @{ Name = $Ctx.Name; Id = $Ctx.Id; Answer = $Ctx.Answer; Net = ''; Plan = $Ctx.Plan; Row = $Ctx.Row; Node = $node; Run = @{ Cfg = $Ctx.Cfg } }
    $Ctx.NetLost = Get-AcrossNetWrong -Ctx $Ctx -Probe $probe
    if (-not $Ctx.NetLost) { return }
    $why = Get-MoveSilentWhy -Ctx $probe -Fqdn "$($node.Fqdn)" -Ports "the switch ports of $($node.Name)"
    Write-Line 'WARN' "$($Ctx.Name) runs on $($node.Name) WITHOUT its network: $($Ctx.NetLost). $why."
}

# The end of a sentence about a VM that has lost its network, or whose network nobody could prove, or ''.
function Get-AcrossNetEnd {
    param($Ctx)
    if ($Ctx.Unproven) { return '; its network is not proven: it answered no ping and took no connection before its move' }
    if (-not "$($Ctx.NetLost)") { return '' }
    return "; WITHOUT its network: $($Ctx.NetLost)"
}
