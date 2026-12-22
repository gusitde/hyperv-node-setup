# Task 13.7, the connection to a switch: the one part of chapter 2 that signs in to a switch. It starts the OpenSSH
# client of Windows (ssh.exe) and nothing else, types to it, and reads what it wrote. What that means is judged in
# Switch/Talk.ps1: there a line is typed only after the switch showed its prompt.
# On the first contact ssh shows the fingerprint of the switch and asks whether it is the right one; the answer is
# kept in a file of the wizard's own next to the script, and a switch that answers with another identity later is
# refused by ssh. The password is typed at ssh's own prompt: the wizard does not see it, does not keep it, and
# cannot repeat it; ssh is told to ask once and never to try a key.
# NOT RUN AGAINST A REAL SWITCH YET (22 December 2026). The tests answer in place of ssh; the whole way was run with the
# ssh.exe of Windows against a made-up switch, in PowerShell 5.1 and 7 and at a console with typed answers.

# The OpenSSH client of Windows, by its path, or '' when it is not on this server.
function Get-ChapterTwoSwitchClient {
    $found = Get-Command -Name 'ssh.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return "$($found.Source)" }
    return ''
}

# The file that keeps the identity (the host key) of each switch that a person confirmed, next to the script. ssh
# reads and writes it; no other identity counts for the wizard, also none that the account has of its own.
function Get-ChapterTwoSwitchHostsPath {
    return (Get-OutputPath -Name 'HyperV-Node.switch-hosts.txt')
}

# What ssh is told: the identities come from the wizard's own file alone (named without its folder: ssh is started in
# that folder, so that no path with a space has to be quoted for it), an unknown switch is asked about, the password
# is asked once, no key is tried, a switch that does not answer in 20 seconds is given up, and a connection that
# broke is noticed within a minute: ssh asks for a sign of life every 15 seconds and ends after four without one.
function Get-ChapterTwoSwitchOptions {
    $hosts = Split-Path -Leaf (Get-ChapterTwoSwitchHostsPath)
    $options = @("UserKnownHostsFile=$hosts", 'GlobalKnownHostsFile=NUL', 'StrictHostKeyChecking=ask', 'PubkeyAuthentication=no',
        'PreferredAuthentications=keyboard-interactive,password', 'NumberOfPasswordPrompts=1', 'ConnectTimeout=20', 'LogLevel=ERROR',
        'ServerAliveInterval=15', 'ServerAliveCountMax=4')
    return @($options | ForEach-Object { '-o'; $_ })
}

# Starts a program whose standard input and output are held here; its error lines and its own questions go to the
# console. Windows PowerShell 5.1 starts such an input with the byte order mark of the console's encoding (a console
# set to UTF-8): the switch would take it for a part of the first line. While the program is started, the console
# has the same encoding without that mark.
function Start-ChapterTwoSwitchProgram {
    param($Info)
    $was = $null
    try {
        if ([Console]::InputEncoding.CodePage -eq 65001) {
            $was = [Console]::InputEncoding
            [Console]::InputEncoding = New-Object System.Text.UTF8Encoding $false
        }
    }
    catch { $was = $null }
    try { return [System.Diagnostics.Process]::Start($Info) }
    finally { if ($was) { [Console]::InputEncoding = $was } }
}

# THE SEAM, four parts: the one place that starts ssh, what is typed to it, what it wrote, and its end. This one starts
# ssh for one switch, with a terminal at the other end (-tt), and returns the wire that the other three take.
function Open-ChapterTwoSwitchWire {
    param([string]$Address, [string]$User)
    $ssh = Get-ChapterTwoSwitchClient
    if (-not $ssh) { throw 'the OpenSSH client of Windows (ssh.exe) is not on this server' }
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $ssh
    $info.Arguments = (@('-tt') + @(Get-ChapterTwoSwitchOptions) + @("$User@$Address")) -join ' '
    $info.WorkingDirectory = Split-Path -Parent (Get-ChapterTwoSwitchHostsPath)
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    return @{ Run = (Start-ChapterTwoSwitchProgram -Info $info); Read = $null; Room = (New-Object 'char[]' 8192) }
}

# Types a text to the switch, as it is.
function Write-ChapterTwoSwitchWire {
    param($Wire, [string]$Text)
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($Text)
    $Wire.Run.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $Wire.Run.StandardInput.BaseStream.Flush()
}

# What was written since the last read: a text, '' when nothing came within the wait, or $null when ssh has ended. A
# read that is still waiting is kept for the next call: no sign is lost, and none is read twice.
function Read-ChapterTwoSwitchWire {
    param($Wire, [int]$Milliseconds)
    if (-not $Wire.Read) { $Wire.Read = $Wire.Run.StandardOutput.ReadAsync($Wire.Room, 0, $Wire.Room.Length) }
    if (-not $Wire.Read.Wait($Milliseconds)) { return '' }
    $count = [int]$Wire.Read.Result
    $Wire.Read = $null
    if ($count -le 0) { return $null }
    return [string]::new($Wire.Room, 0, $count)
}

# The end of the connection. ssh has $Seconds to end by itself (the switch logged out, or the connection broke). Then
# it is told to end the connection with its own sign for that (~. at the start of a line), which works without the
# switch and leaves the console as it was. A program that does not end even then is stopped: it is the one that was
# started here. Returns ssh's exit code (255: no connection or no sign-in).
function Close-ChapterTwoSwitchWire {
    param($Wire, [int]$Seconds)
    $run = $Wire.Run
    if (-not $run.WaitForExit(1000 * $Seconds)) {
        try { Write-ChapterTwoSwitchWire -Wire $Wire -Text "`n~." } catch { $null = $_ }
        if (-not $run.WaitForExit(1000 * $Seconds)) { $run.Kill(); $null = $run.WaitForExit(1000 * $Seconds) }
    }
    $exit = -1
    if ($run.HasExited) { $exit = [int]$run.ExitCode }
    $run.Dispose()
    return $exit
}
