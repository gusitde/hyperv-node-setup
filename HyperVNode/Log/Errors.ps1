# What the detail log says about the run itself: the settings in effect, the begin and the end of every
# step, and the full error of a step that failed or of an error that reached the top of the wizard. Each
# function returns at once without an open detail log, and an error inside it closes the detail log
# (Stop-DetailLog) and never reaches the wizard.

# A setting whose value is a secret is never written: its name says so (no setting of the table is one
# today; a password is never a setting).
function Test-DetailSecretKey {
    param([string]$Key)
    return ($Key -match '(?i)password|secret|token|credential')
}

# The value of one setting as the detail log writes it.
function Format-DetailSetting {
    param($Spec, $Cfg)
    if (Test-DetailSecretKey -Key $Spec.Key) { return '(not shown)' }
    return (Format-SettingValue -Spec $Spec -Value $Cfg.($Spec.Key))
}

# The settings in effect once they are read: where they come from, what the run was asked to do, one
# FACT line per setting with the place its value comes from, the free space of the data drive; then the
# Windows event logs of the run are looked up (Log/Events.ps1).
function Write-DetailSettings {
    param($Cfg)
    if (-not (Test-DetailLogOpen)) { return }
    try {
        Write-DetailLog -Kind 'FACT' -Text "settings from: $($Cfg.Source)"
        Write-DetailLog -Kind 'FACT' -Text ('run: Phase {0}, CheckReady {1}, ConfigFile {2}' -f $Cfg.Phase, $Cfg.CheckReady, $Cfg.ConfigFile)
        foreach ($spec in @($script:Settings)) {
            $from = Get-SettingOrigin -Cfg $Cfg -Key $spec.Key
            Write-DetailLog -Kind 'FACT' -Text "setting $($spec.Key) = $(Format-DetailSetting -Spec $spec -Cfg $Cfg) ($from)"
        }
        $free = Read-DetailFact -Read { Get-DetailFreeSpace -Drive "$($Cfg.DriveLetter):" }
        Write-DetailLog -Kind 'FACT' -Text "free space of the data drive: $free"
        Initialize-DetailEvents -Names @($Cfg.EventLogs) -Skip @($Cfg.EventLogsSkip) -Max ([int]$Cfg.EventMaxPerRead) -NodeSeconds ([int]$Cfg.EventNodeSeconds)
    }
    catch { Stop-DetailLog -Why (Get-DetailWhy $_) }
}

# The question of a setting that is not asked because it was given (by the command line, a settings
# file or the saved answers), with its value as the answer.
function Write-DetailSettingGiven {
    param($Cfg, [string]$Key)
    if (-not (Test-DetailLogOpen)) { return }
    try {
        $spec = Get-SettingSpec $Key
        Write-DetailLog -Kind 'ASK' -Text "$($spec.Ask)"
        $from = Get-SettingOrigin -Cfg $Cfg -Key $Key
        Write-DetailLog -Kind 'ANSWER' -Text "given ($from), not asked: $(Format-DetailSetting -Spec $spec -Cfg $Cfg)"
    }
    catch { Stop-DetailLog -Why (Get-DetailWhy $_) }
}

# The begin of a step: its id and name; its time starts here (the window for the events of a failure).
function Write-DetailStepBegin {
    param($Step)
    if (-not (Test-DetailLogOpen)) { return }
    $script:DetailLog.StepUtc = [DateTime]::UtcNow
    $script:DetailLog.StepLocal = [DateTime]::Now
    $script:DetailLog.StepAsked = Get-AnswerSeconds
    Write-DetailLog -Kind 'STEP' -Text "begin $($Step.Id) $($Step.Name)"
}

# The end of a step: its result word (OK, FAIL, SKIP, STOP), its seconds since its begin, of them the
# seconds that its questions waited for an answer (Get-AnswerSeconds: the results table leaves them out),
# and its detail.
function Write-DetailStepEnd {
    param($Step, $Row)
    if (-not (Test-DetailLogOpen)) { return }
    try {
        $since = $script:DetailLog.StepUtc
        if ($null -eq $since) { $since = [DateTime]::UtcNow }
        $text = 'end   {0} {1}: {2} in {3} s' -f $Step.Id, $Step.Name, $Row.Result, (Format-Number ([DateTime]::UtcNow - $since).TotalSeconds 1)
        $waited = '0.0'
        if ($null -ne $script:DetailLog.StepAsked) { $waited = Format-Number ((Get-AnswerSeconds) - [double]$script:DetailLog.StepAsked) 1 }
        if ($waited -ne '0.0') { $text += " (of it $waited s waiting for answers)" }
        if ("$($Row.Detail)") { $text += " ($($Row.Detail))" }
        Write-DetailLog -Kind 'STEP' -Text $text
    }
    catch { Stop-DetailLog -Why (Get-DetailWhy $_) }
}

# The steps of a phase that did not run: DONE (not needed, the server was so already) and LEFT (not reached).
function Write-DetailStepRows {
    param([object[]]$Rows)
    if (-not (Test-DetailLogOpen)) { return }
    $why = @{ DONE = 'not run: nothing to do, the server is so already'; LEFT = 'not run: the phase ended before it' }
    foreach ($row in @($Rows | Where-Object { $_ -and $why.ContainsKey("$($_.Result)") })) {
        Write-DetailLog -Kind 'STEP' -Text "$($row.Id) $($row.Name): $($row.Result) ($($why["$($row.Result)"]))"
    }
}

# Every exception of an error, from the outer one to the innermost: its type and its message.
function Get-DetailExceptionLines {
    param($Exception)
    $lines = @()
    $n = 0
    for ($e = $Exception; $null -ne $e -and $n -lt 12; $e = $e.InnerException) {
        $n++
        $lines += ('exception {0}: {1}: {2}' -f $n, $e.GetType().FullName, ("$($e.Message)" -replace '\s*\r?\n\s*', ' '))
    }
    return $lines
}

# Where an error came from: the command, its script file and line number, and the line itself. An error
# that the script throws itself (throw) names no command.
function Get-DetailPlaceLines {
    param($Invocation)
    if ($null -eq $Invocation) { return @('command: not known') }
    $command = "$($Invocation.MyCommand)"
    if (-not $command) { $command = '(none: the script threw it, at the line below)' }
    return @("command: $command", "at: $($Invocation.ScriptName):$($Invocation.ScriptLineNumber)",
        "line: $("$($Invocation.Line)".Trim())")
}

# A code (an exit code of the wizard or of a program, an error number) in decimal and in hex, as Windows
# writes it: -1058471934 is 0xC0E90002.
function Format-DetailCode {
    param([long]$Code)
    return ('{0} (0x{1:X8})' -f $Code, ($Code -band [long]4294967295))
}

# The codes of an error: every number after the word "code" in its texts, and the number of a Windows
# error (Win32Exception), each in decimal and in hex. Empty when there is none.
function Get-DetailCodeLines {
    param([string[]]$Texts, $Exception)
    $codes = @(foreach ($text in @($Texts)) { [regex]::Matches("$text", '(?i)\bcode\s*:?\s*(-?\d{1,11})\b') | ForEach-Object { $_.Groups[1].Value } })
    for ($e = $Exception; $null -ne $e; $e = $e.InnerException) {
        if ($e -is [System.ComponentModel.Win32Exception]) { $codes += "$($e.NativeErrorCode)" }
    }
    $codes = @($codes | Where-Object { [long]$_ -ge [int]::MinValue -and [long]$_ -le [uint32]::MaxValue } | Select-Object -Unique)
    if ($codes.Count -eq 0) { return @() }
    return @('codes: ' + (@($codes | ForEach-Object { Format-DetailCode ([long]$_) }) -join ', '))
}

# The full error as lines: the exceptions, the codes in them, the error id, the category, the target (cut at
# 300 characters), the command and its place, the script stack trace. Without an error record: the message.
function Get-DetailErrorLines {
    param($ErrorRecord, [string]$Message)
    if ($null -eq $ErrorRecord) { return @("message: $Message") + @(Get-DetailCodeLines -Texts @($Message)) }
    $lines = @(Get-DetailExceptionLines -Exception $ErrorRecord.Exception)
    $texts = @($Message) + @(for ($e = $ErrorRecord.Exception; $null -ne $e; $e = $e.InnerException) { "$($e.Message)" })
    $lines += @(Get-DetailCodeLines -Texts $texts -Exception $ErrorRecord.Exception)
    $lines += "error id: $($ErrorRecord.FullyQualifiedErrorId)"
    $lines += "category: $($ErrorRecord.CategoryInfo)"
    $lines += "target: $(Limit-DetailText -Text "$($ErrorRecord.TargetObject)" -Max 300)"
    $lines += @(Get-DetailPlaceLines -Invocation $ErrorRecord.InvocationInfo)
    $lines += 'script stack trace:'
    $lines += @("$($ErrorRecord.ScriptStackTrace)" -split '\r?\n' | Where-Object { $_ } | ForEach-Object { "  $_" })
    return $lines
}

# A failure: the full error (ERROR), for a step also what Windows logged since the step began (EVENT,
# Log/Events.ps1) and, for a step that failed on a node ($Node: Name, Fqdn), what the node logged
# (Log/EventsNode.ps1); then one line on the console that names the detail log.
function Write-DetailFailure {
    param([string]$What, $ErrorRecord, [string]$Message, [switch]$Events, $Node = $null)
    if (-not (Test-DetailLogOpen)) { return }
    try {
        Write-DetailLog -Kind 'ERROR' -Text ((@($What) + @(Get-DetailErrorLines -ErrorRecord $ErrorRecord -Message $Message)) -join "`n")
        if ($Events) { Write-DetailStepEvents }
        if ($Events -and $Node -and "$($Node.Fqdn)") { Write-DetailNodeEvents -Node $Node }
    }
    catch { Stop-DetailLog -Why (Get-DetailWhy $_) }
    if (Test-DetailLogOpen) { Write-Line 'INFO' "The full error is in $(Get-DetailLogPath)" }
}
