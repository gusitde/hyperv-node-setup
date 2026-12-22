# Task 13.7, the conversation with a switch. One line is typed at a time, and only after the switch showed its prompt:
# what it writes up to its next prompt is the answer to that line. The prompt also says where the switch stands:
# "tor-a#" outside its configuration, "tor-a(config)#" in it, "tor-a(conf-if-eth1/1/5)#" inside a port. So a line of
# a port is typed inside that port alone, and of every line is known whether the switch took it. When the prompt does
# not come back, the conversation is over: nothing more is typed, and what was not answered counts as unknown.
# The form of the prompt and of a refusal is the one that Dell's own tools for OS10 look for (its collection for
# Ansible, dellemc.os10, read on 22 December 2026).

# How long a switch may take, in seconds. Whole: from the start of ssh to the first prompt (a person compares the
# fingerprint and types the password in that time), and from a typed line to the next prompt. Silent: without any sign,
# once it has spoken or a line was typed. Hidden: without any sign, once its prompt came and a message of the switch stands
# behind it. End: for ssh to end. Quiet, in thousandths of a second: a prompt after which nothing more came for this long is
# the end of an answer.
$script:SwitchWaits = @{ Whole = 300; Silent = 60; Hidden = 3; End = 5; Quiet = 200 }

# The forms: the prompt as the last line that was written, and a line in which the switch says that it did not take
# what was typed: "% Error: Unrecognized command.", and also "Illegal command line", without a percent sign. A warning
# is no refusal: what was typed is in effect, and the read after a change judges it.
$script:SwitchPromptForm = '\A([\w+\-.:/\[\]]+)((?:\([^()]+\)){0,3})[#>] ?\z'
$script:SwitchRefusalForm = '\A\s*(%(?!\s*(Warning|Info))|(Syntax error|Error|Illegal|Invalid|Incomplete|Ambiguous|Unrecognized)\b)'

# A text that a switch wrote, without the codes that a terminal does not show (colour, cursor, title).
function ConvertTo-SwitchPlain {
    param([string]$Text)
    $plain = "$Text" -replace "\x1B\[[0-9;?]*[@-~]", '' -replace "\x1B\][^\x07]*\x07", '' -replace "\x1B.", ''
    return ($plain -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]', '')
}

# The lines of such a text as a terminal shows them, each without the spaces at its end: what stands before a return to
# the start of the line was written over.
function Get-SwitchTextLines {
    param([string]$Text)
    return @((ConvertTo-SwitchPlain -Text $Text) -split "`n" | ForEach-Object { @("$_".TrimEnd() -split "`r")[-1] })
}

# The prompt that stands at the end of a text, or $null: @{ Name; Mode }. Name is what the switch calls itself, Mode what
# stands in brackets after it ('' outside the configuration). $Name: the name of its first prompt, once it is known.
function Get-SwitchPrompt {
    param([string]$Text, [string]$Name = '')
    $last = "$(@(Get-SwitchTextLines -Text $Text.Substring([math]::Max(0, $Text.Length - 500)))[-1])"
    if ($last -notmatch $script:SwitchPromptForm) { return $null }
    if ($Name -and $Matches[1] -cne $Name) { return $null }
    return @{ Name = "$($Matches[1])"; Mode = "$($Matches[2])" -replace '\A\(|\)\z', '' }
}

# True when the switch showed its prompt below the typed line, and something came after it, for example a message about the
# link of the port that was just set: the prompt is then not the last thing that was written.
function Test-SwitchPromptHidden {
    param($Talk)
    if (-not $Talk.Name) { return $false }
    $plain = ConvertTo-SwitchPlain -Text $Talk.Said
    $typed = $plain.IndexOf("`n")
    return ($typed -ge 0 -and $plain.Substring($typed + 1) -cmatch "(?m)^$([regex]::Escape($Talk.Name))(\([^()]+\)){0,3}[#>]")
}

# Types an empty line, once, to a switch whose prompt is hidden: it changes nothing, and the switch shows its prompt again.
# Returns whether the line was typed.
function Show-SwitchPrompt {
    param($Talk, [double]$Silent)
    if ($Silent -lt $script:SwitchWaits.Hidden -or -not (Test-SwitchPromptHidden -Talk $Talk)) { return $false }
    try { Write-ChapterTwoSwitchWire -Wire $Talk.Wire -Text "`n" } catch { $null = $_ }
    return $true
}

# Waits until the switch shows its prompt and writes nothing after it. Returns $true, with the name and the place of the
# switch in the conversation; or $false when ssh ended or no prompt came in time: the conversation is then over, and
# Why says which of the two it was.
function Wait-SwitchPrompt {
    param($Talk)
    $whole = [System.Diagnostics.Stopwatch]::StartNew()
    $silent = [System.Diagnostics.Stopwatch]::StartNew()
    $shown = $false
    $Talk.Why = 'no prompt came in time'
    while ($whole.Elapsed.TotalSeconds -lt $script:SwitchWaits.Whole) {
        $prompt = Get-SwitchPrompt -Text $Talk.Said -Name $Talk.Name
        $came = Read-ChapterTwoSwitchWire -Wire $Talk.Wire -Milliseconds @(1000, $script:SwitchWaits.Quiet)[[int][bool]$prompt]
        if ($null -eq $came) { $Talk.Why = 'the connection ended'; break }
        if ("$came" -ne '') { $Talk.Said += $came; $silent.Restart(); continue }
        if ($prompt) { $Talk.Name = $prompt.Name; $Talk.Mode = $prompt.Mode; $Talk.Why = ''; return $true }
        if (-not $shown) { $shown = Show-SwitchPrompt -Talk $Talk -Silent $silent.Elapsed.TotalSeconds }
        if ("$($Talk.Name)$($Talk.Said)" -and $silent.Elapsed.TotalSeconds -ge $script:SwitchWaits.Silent) { break }
    }
    $Talk.Open = $false
    return $false
}

# Opens the conversation: ssh asks its own questions at the console, then the switch shows its first prompt. Returns
# @{ Open; Why; Name; Mode; Said; Text; Wire }: Open is $false when no prompt came, and Why says why. Text is everything
# that was typed and written, for the file that is saved before a change. What was typed before ssh starts is dropped: it
# must not answer ssh's own questions, least of all the one about a fingerprint that nobody has seen yet. A task that is
# stopped here (Ctrl+C while ssh waits for the switch or for the password) ends ssh and puts the console back too.
function Open-SwitchTalk {
    param([string]$Address, [string]$User)
    Clear-PendingInput
    $talk = @{ Open = $true; Why = ''; Name = ''; Mode = ''; Said = ''; Text = ''; Wire = (Open-ChapterTwoSwitchWire -Address $Address -User $User) }
    $ready = $null
    try { $ready = Wait-SwitchPrompt -Talk $talk }
    finally { if ($null -eq $ready) { $null = Close-SwitchTalk -Talk $talk } }
    if ($ready) { Set-SwitchConsole -When 'again'; return $talk }
    $last = @(Get-SwitchTextLines -Text $talk.Said | Where-Object { $_ })
    $exit = Close-SwitchTalk -Talk $talk
    if ($talk.Why -eq 'the connection ended') { $talk.Why = "ssh ended with $exit before the switch showed its prompt" }
    if ($last.Count -gt 0) { $talk.Why += ", after '$(Get-CablesShort -Text $last[-1] -Max 60)'" }
    return $talk
}

# Ends the conversation: a switch that stands outside its configuration is logged out of with "exit"; ssh ends the
# connection in every other case. Returns ssh's exit code. A conversation that was ended already stays as it is.
function Close-SwitchTalk {
    param($Talk)
    if (-not $Talk.Wire) { return 0 }
    $wire = $Talk.Wire
    $polite = ($Talk.Open -and "$($Talk.Name)" -and -not "$($Talk.Mode)")
    $Talk.Wire = $null; $Talk.Open = $false
    if ($polite) { try { Write-ChapterTwoSwitchWire -Wire $wire -Text "exit`n" } catch { $null = $_ } }
    return (Close-ChapterTwoSwitchWire -Wire $wire -Seconds $script:SwitchWaits.End)
}

# Types one line and reads the answer: @{ Came; Lines; Refused }. Came: the prompt came back. Lines: what the switch wrote
# between the typed line and that prompt. Refused: the line in which it says that it did not take what was typed, or ''.
# The detail log names each line before it is typed: when the task is stopped at it, the log says at which one.
function Read-SwitchAnswer {
    param($Talk, [string]$Line)
    $answer = @{ Came = $false; Lines = @(); Refused = '' }
    if (-not $Talk.Open) { return $answer }
    $at = "$($Talk.Name)$(@('', "($($Talk.Mode))")[[int][bool]$Talk.Mode])#"
    $Talk.Said = ''
    Write-DetailLog -Kind 'FACT' -Text "typed to $at $Line"
    try { Write-ChapterTwoSwitchWire -Wire $Talk.Wire -Text "$Line`n" }
    catch { $Talk.Open = $false; $Talk.Why = 'the connection ended'; return $answer }
    $answer.Came = Wait-SwitchPrompt -Talk $Talk
    # the terminal of the switch shows the typed line first, a long one broken by it: that line is no part of the answer
    $plain = ConvertTo-SwitchPlain -Text $Talk.Said
    $first = $plain.IndexOf("`n") + 1
    if (($plain.Substring(0, $first) -replace '\s', '').EndsWith(($Line -replace '\s', ''), [StringComparison]::Ordinal)) { $plain = $plain.Substring($first) }
    $lines = @(Get-SwitchTextLines -Text $plain)
    if ($answer.Came) { $lines = @($lines | Select-Object -SkipLast 1) }
    $answer.Lines = $lines
    $answer.Refused = "$(@($lines | Where-Object { $_ -match $script:SwitchRefusalForm } | Select-Object -First 1))".Trim()
    $Talk.Text += (@("$at $Line") + $lines + @('') -join "`n")
    $end = $answer.Refused
    if (-not $answer.Came) { $end = 'no answer came' }
    if ($end) { Write-DetailLog -Kind 'FACT' -Text "the answer to '$Line': $end" }
    return $answer
}

# True when the switch stands at a place: '' outside its configuration, 'config' in it, or inside a port or a VLAN
# ("ethernet1/1/5", "vlan713"): its prompt then names an interface that ends in the same number.
function Test-SwitchPlace {
    param($Talk, [string]$Place)
    if (-not $Talk.Open) { return $false }
    if ($Place -notmatch '\A(ethernet|vlan)(\S+)\z') { return ("$($Talk.Mode)" -ceq $Place) }
    return ("$($Talk.Mode)" -match "\Aconf-if-[A-Za-z-]*$([regex]::Escape($Matches[2]))\z")
}

# Types one line of the configuration, and only at its own place: @{ Ok; May; Why }. $From: where the switch must stand for
# the line; $To: where it must stand after it. A switch that stands anywhere else gets nothing: a line of a port that is
# typed outside its port could take a setting off the switch as a whole. May says whether the line can be in effect now:
# not when the switch refused it or it was not typed; it can when it was taken, and also when no answer came to it.
function Send-SwitchLine {
    param($Talk, [string]$Line, [string]$From, [string]$To)
    if (-not (Test-SwitchPlace -Talk $Talk -Place $From)) {
        return @{ Ok = $false; May = $false; Why = "'$Line' was not typed: the prompt says '$($Talk.Mode)'" }
    }
    $answer = Read-SwitchAnswer -Talk $Talk -Line $Line
    if ($answer.Refused) { return @{ Ok = $false; May = $false; Why = "the switch refused '$Line': $($answer.Refused.TrimEnd('.'))" } }
    if (-not $answer.Came) { return @{ Ok = $false; May = $true; Why = "no answer came to '$Line': $($Talk.Why)" } }
    if (Test-SwitchPlace -Talk $Talk -Place $To) { return @{ Ok = $true; May = $true; Why = '' } }
    return @{ Ok = $false; May = $true; Why = "after '$Line' the prompt says '$($Talk.Mode)'" }
}
