# How the wizard asks: explanations, yes or no, a numbered list. The habits are the same everywhere:
# numbered lists, the default in [ ], a typed yes for anything that erases.

# True when somebody can answer: a session with a desktop, or a window that came over SSH (Test-SshWindow), in which the
# questions are still answered.
# After 40 empty answers in a row, or when a question cannot be shown at all, nobody is there. And
# nobody is asked when PowerShell was started with -NonInteractive in a console window: that is how
# a scheduled task says that no person sits at it, also when it runs in the session of a signed-in
# user. An editor starts its own console that way too, and can ask (Test-StartedNonInteractive).
$script:EmptyAnswers = 0
$script:TypedAnswers = 0
function Test-CanAsk {
    if ($script:EmptyAnswers -ge 40) { return $false }
    if (-not (Test-DesktopSession) -and -not (Test-SshWindow)) { return $false }
    return (-not (Test-StartedNonInteractive))
}

# The word that confirms a change: yes in English, in any case, with spaces around it allowed.
# Nothing else confirms: not y, not ja, not an empty line.
function Test-Yes {
    param([string]$Answer)
    return ("$Answer".Trim() -ieq 'yes')
}

# The seconds that the questions of this run waited for an answer (Read-Answer): the time of a task in
# the results table leaves them out (Invoke-FlowStepRun).
$script:AnswerSeconds = 0.0
function Get-AnswerSeconds { return [double]$script:AnswerSeconds }

# One typed answer. In a session that cannot ask nothing is shown and no answer is waited for (a
# scheduled task would wait for ever). A question that cannot be shown counts as no answer, and nothing is asked after
# it; empty answers are counted, so that a session without a person cannot go round for ever, and
# typed ones too (the first page looks at them). The prompt can carry a saved value in [ ]: it is
# shown cleaned (ConvertTo-ShownText). The wait is added to $script:AnswerSeconds.
function Read-Answer {
    param([string]$Prompt)
    Write-DetailLog -Kind 'ASK' -Text $Prompt.Trim()
    if (-not (Test-CanAsk)) { Write-DetailLog -Kind 'ANSWER' -Text 'nobody can answer'; return '' }
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    try { $answer = Read-Host -Prompt (ConvertTo-ShownText $Prompt) }
    catch {
        Write-Line 'INFO' "This session cannot answer questions ($($_.Exception.Message)): taken as no answer."
        Write-DetailLog -Kind 'ANSWER' -Text "nobody can answer ($($_.Exception.GetType().Name))"
        $script:EmptyAnswers = 40
        return ''
    }
    finally { $script:AnswerSeconds += $watch.Elapsed.TotalSeconds }
    if ("$answer".Trim()) { $script:EmptyAnswers = 0; $script:TypedAnswers++ } else { $script:EmptyAnswers++ }
    Write-DetailAnswer -Prompt $Prompt -Answer $answer
    return $answer
}

# Typed-ahead keys must not answer the next question: a task can run for minutes, and what was
# typed meanwhile would be taken by the next prompt at once.
function Clear-PendingInput {
    try {
        if (-not (Test-InputRedirected)) { $Host.UI.RawUI.FlushInputBuffer() }
    }
    catch { $null = $_ }
}

# The keys that somebody typed into this window meanwhile, as text: they are taken, and no question gets them. '' without a keyboard. Key-up events are
# read too, for a read of the next key-down alone would wait.
function Read-PendingKeys {
    $text = ''
    try {
        if (Test-InputRedirected) { return '' }
        while ($Host.UI.RawUI.KeyAvailable) { $text += "$($Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown,IncludeKeyUp').Character)" }
    }
    catch { $null = $_ }
    return $text
}

# The line of a question. Like every text here it is broken between its words in a narrower window (Core/Window.ps1).
function Write-Question {
    param([string]$Question)
    Write-Host ''
    Write-Host (Format-ScreenText ('  ' + (ConvertTo-ShownText $Question))) -ForegroundColor White
}

# Explanation lines under a title or a question.
function Write-Explain {
    param([string[]]$Text)
    foreach ($line in @(Join-SentenceLines -Lines $Text)) {
        Write-Host (Format-ScreenText ('  ' + (ConvertTo-ShownText "$line"))) -ForegroundColor DarkGray
    }
}

# The title of a stage of the run (a step, its dry run, an entry of the first page), with a rule
# after it. The head of a list of facts inside a stage is Write-Section (Core/Console.ps1).
function Write-Title {
    param([string]$Text)
    $Text = ConvertTo-ShownText $Text
    Write-Host ''
    Write-Host ("-- $Text " + ('-' * [math]::Max(2, 74 - $Text.Length))) -ForegroundColor Cyan
    Write-DetailLog -Kind 'LINE' -Text "-- $Text"
}

# One question answered with yes or no. Returns $true for yes. Enter takes the default. A session
# that cannot answer gives no: a silent answer never confirms anything.
function Read-YesNo {
    param([string]$Question, [string[]]$Why = @(), [bool]$DefaultYes = $false)
    Clear-PendingInput
    $hint = 'y/N'
    if ($DefaultYes) { $hint = 'Y/n' }
    for ($try = 1; $try -le 3; $try++) {
        Write-Question $Question
        Write-Explain $Why
        Write-DetailLog -Kind 'ASK' -Text $Question
        $answer = "$(Read-Answer "  > [$hint]")".Trim()
        if ($answer -eq '') { return ($DefaultYes -and (Test-CanAsk)) }
        if ($answer -match '^(y|yes)$') { return $true }
        if ($answer -match '^(n|no)$') { return $false }
        Write-Line 'WARN' 'Answer y or n.'
    }
    return $false
}

# The confirmation of a task that erases: the word yes, typed in full. Returns $true for yes.
function Read-TypedYes {
    param([string]$Question, [string[]]$Why = @())
    Clear-PendingInput
    Write-Question $Question
    Write-Explain $Why
    Write-DetailLog -Kind 'ASK' -Text $Question
    return (Test-Yes (Read-Answer '  Type yes (in English; YES, Yes or yes) to do it (anything else: not done)'))
}

# The confirmation of a task that names what it acts on: the name itself is typed (a node, a cluster, a
# service tag, a sign-in name), so that the wrong one cannot be meant. Returns $true for the exact word.
function Read-TypedWord {
    param([string]$Question, [string]$Hint, [string]$Word)
    Clear-PendingInput
    Write-Question $Question
    Write-DetailLog -Kind 'ASK' -Text $Question
    return ("$(Read-Answer "  Type $Hint to do it (anything else: not done)")".Trim() -ieq $Word)
}

# The marks of a list that shows how far the work is: the sign in the left margin of a line, and the colour of
# the line. The check mark is the root sign (U+221A): every font of a Windows console has it.
$script:ChoiceMarks = @{ done = @{ Sign = [string][char]0x221A; Color = 'Green' }; stopped = @{ Sign = '!'; Color = 'Yellow' }
    dry = @{ Sign = '~'; Color = 'Cyan' } }

# What the marks mean, as one line under such a list.
function Get-ChoiceMarkLegend {
    return "Marks: $($script:ChoiceMarks.done.Sign) done   ! not complete, stopped or failed   ~ has dry-run tasks   no mark: not run yet"
}

# The lines of a numbered list: its options, and the options that have a key of their own: after the numbered
# ones, or before them with $KeysFirst (the first page shows its helpers first). A heading can stand before an
# option or a key: $Heading names it by the number or the key that the line shows, with the text of the heading
# (an empty text gives a blank line alone). The first line of the list gets no blank line before its heading.
# $Mark names a line the same way, with done, stopped or dry: the line then carries its sign in the left margin
# and its colour ($script:ChoiceMarks). A line that is not named looks as it always did.
function Write-ChoiceList {
    param([string[]]$Options, [int]$From, [string[]]$Key, [string[]]$KeyText, [hashtable]$Heading, [hashtable]$Mark = @{}, [switch]$KeysFirst)
    $numbers = @(for ($i = 0; $i -lt $Options.Count; $i++) { "$($i + $From)" })
    $labels = $numbers + @($Key)
    $texts = @($Options) + @($KeyText)
    if ($KeysFirst) { $labels = @($Key) + $numbers; $texts = @($KeyText) + @($Options) }
    for ($i = 0; $i -lt $labels.Count; $i++) {
        if ($Heading.ContainsKey("$($labels[$i])")) {
            if ($i -gt 0) { Write-Host '' }
            if ("$($Heading["$($labels[$i])"])") { Write-Host ('  ' + (ConvertTo-ShownText "$($Heading["$($labels[$i])"])")) -ForegroundColor Cyan }
        }
        $line = '    {0,2}) {1}' -f $labels[$i], (ConvertTo-ShownText "$($texts[$i])")
        $sign = $script:ChoiceMarks["$($Mark["$($labels[$i])"])"]
        if ($sign) { Write-Host (Format-ScreenText -Text (" $($sign.Sign) " + $line.Substring(3)) -Indent 8) -ForegroundColor $sign.Color }
        else { Write-Host (Format-ScreenText -Text $line -Indent 8) }
    }
}

# The keys of a list in words, for the sentence after a wrong answer: "R or X", "R, L or X". Three or more
# numbers in a row are said as one range: "7 to 18".
function Get-ChoiceKeyText {
    param([string[]]$Key)
    $parts = @()
    for ($i = 0; $i -lt $Key.Count; $i++) {
        $j = $i
        while (($j + 1) -lt $Key.Count -and "$($Key[$j])$($Key[$j + 1])" -match '^\d+$' -and [int]$Key[$j + 1] -eq [int]$Key[$j] + 1) { $j++ }
        if ($j - $i -ge 2) { $parts += "$($Key[$i]) to $($Key[$j])"; $i = $j }
        else { $parts += "$($Key[$i])" }
    }
    if ($parts.Count -le 2) { return ($parts -join ' or ') }
    return ((@($parts[0..($parts.Count - 2)]) -join ', ') + ' or ' + $parts[-1])
}

# A numbered list. Returns the index of the chosen option (from 0), or -1 when no usable answer
# came. Enter takes the default, shown in [ ]. The numbers start at $From. $Key and $KeyText add
# options that are chosen by their own key (a letter, or a number outside the list): the first returns
# the index after the last option, the second the one after that. They are shown after the numbered
# options, or before them with $KeysFirst (the first page: its helpers, then its steps). $Heading puts a
# heading before an option or a key (Write-ChoiceList): the first page uses it for its groups. $Mark marks
# lines as done, stopped or dry, and $Foot is shown under the list: the first page uses them for the state
# of the work.
function Read-Choice {
    param([string]$Question, [string[]]$Options, [int]$Default = -1, [int]$From = 1, [string[]]$Key = @(), [string[]]$KeyText = @(),
        [hashtable]$Heading = @{}, [hashtable]$Mark = @{}, [string[]]$Foot = @(), [switch]$KeysFirst)
    Clear-PendingInput
    Write-Question $Question
    Write-Host ''
    Write-ChoiceList -Options $Options -From $From -Key $Key -KeyText $KeyText -Heading $Heading -Mark $Mark -KeysFirst:$KeysFirst
    if (@($Foot).Count -gt 0) { Write-Host '' }
    Write-Explain $Foot
    $range = "$From to $($Options.Count - 1 + $From)"
    if (@($Key).Count -gt 0) { $range += ", or $(Get-ChoiceKeyText -Key @($Key))" }
    Write-Host ''
    Write-DetailChoice -Question $Question -Options $Options -From $From -Key $Key -KeyText $KeyText -KeysFirst:$KeysFirst
    $hint = ''
    $last = $Options.Count - 1 + $From
    if ($Default -ge 0) { $hint = " [$($Default + $From)]" }
    for ($try = 1; $try -le 3; $try++) {
        $answer = "$(Read-Answer "    choice #$hint")".Trim()
        if ($answer -eq '' -and $Default -ge 0) { return $Default }
        if ($answer -match '^\d+$' -and [int]$answer -ge $From -and [int]$answer -le $last) { return ([int]$answer - $From) }
        for ($k = 0; $k -lt @($Key).Count; $k++) { if ($answer -ieq $Key[$k]) { return ($Options.Count + $k) } }
        Write-Line 'WARN' "Choose $range."
    }
    return -1
}
