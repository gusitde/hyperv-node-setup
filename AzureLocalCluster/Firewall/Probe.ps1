# What the firewall test of step 26.5 reads on the server that becomes a node, through the remote session: which
# addresses answer on their port, to which addresses a name resolves there, whether its time source answers, and
# the proxy it is set to use. Every script here only reads, and nothing is sent but the attempt to connect.

# The two official lists of the addresses that a deployment must reach (Firewall/Endpoints.psd1): Microsoft's list
# for the region, and the list of the maker of the servers. Each names its source and the date it was updated.
function Get-ChapterTwoEndpoints {
    return (Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Endpoints.psd1'))
}

# A row of a list as what can be tested: @{ Id; Name; Port; Kind }. Kind: tcp (the name answers on the port), time
# (the time service, UDP 123: tested by the time source of the server), or name (a star or a placeholder stands in
# the address: it cannot be tested by name, the firewall must allow it).
function ConvertTo-FirewallTarget {
    param($Row)
    $name = (("$($Row.Address)" -replace '\Ahttps?://', '') -split '/')[0]
    $kind = 'tcp'
    if ([int]$Row.Port -eq 123) { $kind = 'time' }
    if ($name -match '\*' -or $name -match '\Ayour') { $kind = 'name' }
    return @{ Id = [int]$Row.Id; Name = $name; Port = [int]$Row.Port; Kind = $kind }
}

# On the server: which of the targets answer on their port. All are tried at once, for six seconds at most.
# Returns, by "name:port", 'ok' or why not (HostNotFound, ConnectionRefused, no answer ...).
function Get-ChapterTwoReachable {
    param([string]$Server, [object[]]$Targets)
    $probe = {
        param($targets)
        $tries = @()
        foreach ($t in @($targets)) {
            $client = New-Object System.Net.Sockets.TcpClient
            $tries += @{ Key = "$($t.Name):$($t.Port)"; Client = $client; Task = $client.ConnectAsync("$($t.Name)", [int]$t.Port) }
        }
        try { $null = [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($tries | ForEach-Object { $_.Task }), 6000) }
        catch { $null = $_ }
        $said = @{}
        foreach ($try in $tries) {
            $state = 'no answer in 6 seconds'
            if ($try.Task.IsFaulted) { $state = "failed $($try.Task.Exception.GetBaseException().SocketErrorCode)".Trim() }
            if ("$($try.Task.Status)" -eq 'RanToCompletion' -and $try.Client.Connected) { $state = 'ok' }
            $said[$try.Key] = $state
            $try.Client.Close()
        }
        $said
    }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $probe -Arguments (, @($Targets)))
}

# On the server: the addresses that each name resolves to. A name that does not resolve gives none.
function Get-ChapterTwoResolved {
    param([string]$Server, [string[]]$Names)
    $probe = {
        param($names)
        $said = @{}
        foreach ($name in @($names)) {
            try { $said[$name] = @([System.Net.Dns]::GetHostAddresses($name) | ForEach-Object { "$_" }) } catch { $said[$name] = @() }
        }
        $said
    }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $probe -Arguments (, @($Names)))
}

# On the server: its time source, and whether that source answers a time query now. @{ Source; Answers }.
function Get-ChapterTwoTimeState {
    param([string]$Server)
    $probe = {
        $source = ("$(& w32tm.exe /query /source 2>&1 | Out-String)".Trim() -split ',')[0].Trim()
        $chart = ''
        if ($source -match '\A[A-Za-z0-9][A-Za-z0-9.-]*\z') { $chart = "$(& w32tm.exe /stripchart /computer:$source /samples:1 /dataonly 2>&1 | Out-String)" }
        @{ Source = $source; Answers = ($chart -match '[+-]\d+\.\d+s') }
    }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $probe)
}

# A sign-in that stands in the address of a proxy (a name and a password before an @). It is cut out on the server
# itself, before the address comes back: it is never shown and never written into a log.
$script:FirewallSignInPattern = '//[^/@\s]*@'

# On the server: the proxy it is set to use for the whole machine. @{ Proxy; SignIn; Script }: the proxy server (''
# when the server goes out directly), whether its address carried a sign-in, and the address of a script that would
# choose the proxy ('' when none is set).
function Get-ChapterTwoProxyState {
    param([string]$Server)
    $probe = {
        param($signIn)
        $winHttp = "$(& netsh.exe winhttp show proxy 2>&1 | Out-String)"
        $proxy = [regex]::Match($winHttp, '(?:https?=)?[A-Za-z0-9][A-Za-z0-9.-]*:\d{2,5}').Value
        if (-not $proxy) { $proxy = "$([Environment]::GetEnvironmentVariable('HTTPS_PROXY', 'Machine'))" }
        $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings'
        $script = "$((Get-ItemProperty -LiteralPath $key -Name AutoConfigURL -ErrorAction SilentlyContinue).AutoConfigURL)"
        @{ Proxy = ($proxy -replace $signIn, '//'); SignIn = ($proxy -match $signIn); Script = ($script -replace $signIn, '//') }
    }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $probe -Arguments @($script:FirewallSignInPattern))
}

# True for an address of the public internet: not one of the ranges that are kept for private networks, for a
# machine itself or for a link (by the first two numbers of the address; an IPv6 address by its first letters).
function Test-ChapterTwoPublicAddress {
    param([string]$Address)
    if ($Address -match ':') { return ($Address -notmatch '\A(f[cd]|fe[89ab]|::1)') }
    $first = [int]($Address -split '\.')[0]
    $second = [int]($Address -split '\.')[1]
    $private = ($first -in 10, 127) -or ($first -eq 172 -and $second -ge 16 -and $second -le 31) -or ($first -eq 192 -and $second -eq 168)
    $link = ($first -eq 169 -and $second -eq 254) -or ($first -eq 100 -and $second -ge 64 -and $second -le 127)
    return (-not ($private -or $link))
}
