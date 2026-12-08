# Who runs the wizard, and what answers on the network.

# True when the wizard runs as an administrator of this server.
function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# The account that runs the wizard (DOMAIN\name), or '' when it cannot be read.
function Get-CurrentAccount {
    try { return "$([System.Security.Principal.WindowsIdentity]::GetCurrent().Name)" }
    catch { return '' }
}

# True when a TCP port answers within the time given (Test-NetConnection waits far longer on a
# host that does not answer).
function Test-TcpPort {
    param([string]$ComputerName, [int]$Port, [int]$TimeoutMs = 4000)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $wait = $client.BeginConnect($ComputerName, $Port, $null, $null)
        if (-not $wait.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) { return $false }
        $client.EndConnect($wait)
        return $true
    }
    catch { return $false }
    finally { $client.Close() }
}
