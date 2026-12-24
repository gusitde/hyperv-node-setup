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

# True when a command line of PowerShell holds -NonInteractive (also shortened, as in -NonI, and
# with a slash as in /NonInteractive).
function Test-NonInteractiveArgument {
    param([string[]]$Arguments)
    return (@($Arguments | Where-Object { "$_" -match '\A[-/]noni' }).Count -gt 0)
}

# The name of the program that runs PowerShell: ConsoleHost in a console window (powershell.exe, a
# scheduled task), another name in an editor or in the ISE.
function Get-PowerShellHostName {
    return "$($Host.Name)"
}

# True when PowerShell was started with -NonInteractive in a console window: the one who started it
# says that nobody will answer. Read from the command line of this process. It counts only in the
# console window: an editor starts its own console with -NonInteractive and can still ask.
function Test-StartedNonInteractive {
    if ((Get-PowerShellHostName) -ne 'ConsoleHost') { return $false }
    try { return (Test-NonInteractiveArgument -Arguments @([Environment]::GetCommandLineArgs())) }
    catch { return $false }
}

# True in a session with a desktop of its own, in the words of .NET. It is false below every service: in a scheduled task
# without a signed-in user, and in each session of Windows' SSH server, also when a person sits at the other end.
function Test-DesktopSession { return [bool][Environment]::UserInteractive }

# True when the answers do not come from a keyboard but from a file or another program.
function Test-InputRedirected { return [bool][Console]::IsInputRedirected }

# True in a window that came over SSH, as on a server without a desktop that is set up from another computer. The SSH
# server names the terminal of a session in SSH_TTY, and only when there is one: a command that ssh runs without a
# terminal has none. Nobody sits at that one, as at a scheduled task.
function Test-SshWindow { return ([bool]"$env:SSH_TTY" -and -not (Test-InputRedirected)) }

# The edition of PowerShell that runs the wizard: Desktop is Windows PowerShell 5.1, Core is PowerShell 7.
function Get-PowerShellEdition {
    return "$($PSVersionTable.PSEdition)"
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
