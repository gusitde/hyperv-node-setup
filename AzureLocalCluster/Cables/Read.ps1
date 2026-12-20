# What the network ports of a server hear by LLDP: the message that the device at the other end of each cable sends
# about itself (a switch, or the server there). Windows holds such a message only while its LLDP agent is on for
# the port, and on a server that was never a node it is off. So this part switches the agent on for the ports that
# are up, reads, and switches it off again on exactly the ports where it was off, also when the read fails. That
# is the one setting chapter 2 changes on a server before its install, and it is set back. While the agent is on,
# the server sends its own LLDP messages on those ports, which a switch only receives.

# On the server: the ports that are up and the state of the LLDP agent on each, switched on where it was off.
# Returns @{ Feature; Was }: Feature is $false when Windows has no LLDP agent there (nothing is changed then); Was
# holds the state of each port before, by its name. When a port cannot be switched on, the ones that were switched
# on are switched off again before the error goes on.
function Enable-ChapterTwoPortAgents {
    param([string]$Server)
    $probe = {
        if (-not (Get-Command -Name Get-NetLldpAgent -ErrorAction SilentlyContinue)) { return @{ Feature = $false; Was = @{} } }
        $was = @{}
        foreach ($a in @(Get-NetAdapter -Physical | Where-Object { $_.Status -eq 'Up' })) {
            $agent = Get-NetLldpAgent -NetAdapterName $a.Name -ErrorAction Stop | Where-Object { "$($_.Scope)" -eq 'NearestBridge' }
            $was[$a.Name] = "$($agent.Status)"
        }
        $off = @($was.Keys | Where-Object { $was[$_] -ne 'Enabled' })
        try { foreach ($name in $off) { Enable-NetLldpAgent -NetAdapterName $name -ErrorAction Stop } }
        catch { foreach ($name in $off) { Disable-NetLldpAgent -NetAdapterName $name -ErrorAction SilentlyContinue }; throw }
        @{ Feature = $true; Was = $was }
    }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $probe)
}

# On the server: waits until every port that is up heard something, for $Seconds at most, and gives what each port
# heard: @{ Name; Description; Speed; Parts }, Parts being the parts of the message as @{ Type; Oui; Sub; Data }.
function Get-ChapterTwoPortMessages {
    param([string]$Server, [int]$Seconds)
    $probe = {
        param($seconds)
        $up = @(Get-NetAdapter -Physical | Where-Object { $_.Status -eq 'Up' } | Sort-Object Name)
        $heard = { param($n) (Get-NetLldpAgent -NetAdapterName $n -ErrorAction SilentlyContinue | Where-Object { "$($_.Scope)" -eq 'NearestBridge' }).Neighbor }
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        while (@($up | Where-Object { -not (& $heard $_.Name) }).Count -gt 0 -and $watch.Elapsed.TotalSeconds -lt $seconds) { Start-Sleep -Seconds 5 }
        $hex = { param($bytes) (@($bytes | ForEach-Object { '{0:X2}' -f [int]$_ }) -join '-') }
        $part = { param($t) @{ Type = [int]$t.TlvType; Oui = (& $hex $t.Oui); Sub = [int]$t.OuiSubtype; Data = [int[]]@($t.Data) } }
        foreach ($a in $up) {
            $parts = @(@((& $heard $a.Name).Tlvs) | Where-Object { $_ } | ForEach-Object { & $part $_ })
            @{ Name = "$($a.Name)"; Description = "$($a.InterfaceDescription)"; Speed = "$($a.LinkSpeed)"; Parts = $parts }
        }
    }
    return @(Invoke-ChapterTwoOnServer -Server $Server -Script $probe -Arguments @($Seconds))
}

# On the server: switches the agent off again on the ports where it was off. Returns the names of the ports on
# which it is still on though it was off before (none, when everything is as it was).
function Disable-ChapterTwoPortAgents {
    param([string]$Server, [hashtable]$Was)
    $probe = {
        param($was)
        $names = @($was.Keys | Where-Object { "$($was[$_])" -ne 'Enabled' })
        foreach ($name in $names) { Disable-NetLldpAgent -NetAdapterName $name -ErrorAction SilentlyContinue }
        foreach ($name in $names) {
            $agent = Get-NetLldpAgent -NetAdapterName $name -ErrorAction SilentlyContinue | Where-Object { "$($_.Scope)" -eq 'NearestBridge' }
            if ("$($agent.Status)" -eq 'Enabled') { $name }
        }
    }
    return @(Invoke-ChapterTwoOnServer -Server $Server -Script $probe -Arguments @($Was))
}

# On a server: the hardware addresses of its network ports, as pairs of hex digits with a dash between them. A
# port that another server hears is known by this address, whoever speaks for it (see Cables/Parse.ps1).
function Get-ChapterTwoPortAddresses {
    param([string]$Server)
    $probe = { @(Get-NetAdapter -Physical | ForEach-Object { "$($_.MacAddress)".ToUpperInvariant() -replace ':', '-' }) }
    return @(Invoke-ChapterTwoOnServer -Server $Server -Script $probe | Where-Object { $_ })
}

# The whole read for one server: on, read, off again. Returns @{ Feature; Ports; LeftOn }. The agent is switched
# off again in every case; LeftOn names the ports on which that did not work. A read that fails is thrown on only
# after the agent was switched off again, and its sentence then says whether LLDP is off again or on which ports it
# is still on: a failure never hides a setting that stayed changed. When the switching off fails itself, every
# port that was switched on counts as still on.
function Get-ChapterTwoPortNeighbours {
    param([string]$Server, [int]$Seconds = 60)
    $state = Enable-ChapterTwoPortAgents -Server $Server
    if (-not $state.Feature) { return @{ Feature = $false; Ports = @(); LeftOn = @() } }
    $ports = @()
    $problem = ''
    try { $ports = @(Get-ChapterTwoPortMessages -Server $Server -Seconds $Seconds) }
    catch { $problem = "the read of what the ports hear failed ($(("$($_.Exception.Message)" -split "`r?`n")[0]))" }
    try { $left = @(Disable-ChapterTwoPortAgents -Server $Server -Was $state.Was) }
    catch { $left = @($state.Was.Keys | Where-Object { "$($state.Was[$_])" -ne 'Enabled' } | Sort-Object) }
    if (-not $problem) { return @{ Feature = $true; Ports = $ports; LeftOn = $left } }
    if ($left.Count -eq 0) { throw "$problem. LLDP is off again where it was off" }
    throw "$problem. LLDP is still on for $($left -join ', '), where it was off: switch it off (Disable-NetLldpAgent)"
}
