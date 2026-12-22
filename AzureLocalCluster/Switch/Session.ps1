# Task 13.7, the conversation with a switch: the one part of chapter 2 that signs in to a switch. It starts the
# OpenSSH client of Windows (ssh.exe) and nothing else. On the first contact ssh shows the fingerprint of the switch
# and asks whether it is the right one; the answer is kept in a file of the wizard's own next to the script, and a
# switch that answers with another identity later is refused by ssh. The password is typed at ssh's own prompt: the
# wizard does not see it, does not keep it, and cannot repeat it; ssh is told to ask once and never to try a key.
# NOT RUN AGAINST A REAL SWITCH YET (22 December 2026): the tests answer in place of ssh. Dell documents one show
# command per call ("ssh admin@<address> "show version""); lines typed on the standard input, which the read of
# several settings and every change need, are not in Dell's guide and wait for their first run on a real switch.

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

# What every call of ssh is told: the identities come from the wizard's own file alone (named without its folder:
# ssh is started in that folder, so that no path with a space has to be quoted for it), an unknown switch is asked
# about, the password is asked once, no key is tried, and a switch that does not answer in 20 seconds is given up.
function Get-ChapterTwoSwitchOptions {
    $hosts = Split-Path -Leaf (Get-ChapterTwoSwitchHostsPath)
    $options = @("UserKnownHostsFile=$hosts", 'GlobalKnownHostsFile=NUL', 'StrictHostKeyChecking=ask', 'PubkeyAuthentication=no',
        'PreferredAuthentications=keyboard-interactive,password', 'NumberOfPasswordPrompts=1', 'ConnectTimeout=20', 'LogLevel=ERROR')
    return @($options | ForEach-Object { '-o'; $_ })
}

# THE SEAM: one conversation with a switch, and the one place that starts ssh. With $Command, that one show command
# is run as Dell's guide writes it, and nothing stands on the standard input, so that ssh can ask at the console.
# With $Lines, they are typed to the switch one after the other on the standard input of a session with a terminal.
# What the switch wrote is given back: @{ Exit; Text }. The exit code is ssh's own (255: no connection or no
# sign-in); a switch does not say through it whether a line was taken, so the text is what is read.
function Invoke-ChapterTwoSwitchSession {
    param([string]$Address, [string]$User, [string]$Command = '', [string[]]$Lines = @())
    $ssh = Get-ChapterTwoSwitchClient
    if (-not $ssh) { throw 'the OpenSSH client of Windows (ssh.exe) is not on this server' }
    $options = @(Get-ChapterTwoSwitchOptions)
    Push-Location -LiteralPath (Split-Path -Parent (Get-ChapterTwoSwitchHostsPath))
    try {
        if ($Command) { $said = @(& $ssh @options "$User@$Address" $Command) }
        else { $said = @($Lines | & $ssh '-tt' @options "$User@$Address") }
        $exit = [int]$LASTEXITCODE
    }
    finally { Pop-Location }
    return @{ Exit = $exit; Text = (@($said | ForEach-Object { "$_".TrimEnd("`r") }) -join "`n") }
}

# The lines of a text that a switch wrote, without the colour and cursor codes of a terminal, each without the
# spaces at its end.
function Get-SwitchTextLines {
    param([string]$Text)
    $plain = "$Text" -replace "\x1B\[[0-9;?]*[A-Za-z]", ''
    return @($plain -split "`r?`n" | ForEach-Object { "$_".TrimEnd() })
}

# True when the text of a conversation shows that the switch took a command: the command stands in it after the
# prompt of the switch (its name and a # or >: the switch itself read the line), and no line after it, up to the
# next prompt, starts with the percent sign of an error of the switch. Without that sign of life a setting is NOT
# READ, never missing: a command that did not arrive says nothing about the switch.
function Test-SwitchCommandTaken {
    param([string]$Text, [string]$Command)
    $lines = @(Get-SwitchTextLines -Text $Text)
    $typed = "\A\S+[#>]\s*$([regex]::Escape($Command))\z"
    $at = -1
    for ($i = 0; $i -lt $lines.Count -and $at -lt 0; $i++) { if ($lines[$i] -match $typed) { $at = $i } }
    if ($at -lt 0) { return $false }
    for ($i = $at + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '\A\S+[#>](\s|\z)') { break }
        if ($lines[$i] -match '\A\s*%') { return $false }
    }
    return $true
}
