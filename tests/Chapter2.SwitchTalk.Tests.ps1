# Step 13 of chapter 2, task 13.7: the conversation with a switch, over a real program (S-SWTALK-1 to S-SWTALK-7).
# PROPOSALS, from the independent reviews of the task on 22 December 2026. The other tests of the task answer in place of
# the connection; here its four parts run as they are: a program is started, typed to, read and ended. The program is not
# ssh and reaches nothing: a small script of this test that writes a prompt and answers lines as a switch does.
# No test starts ssh or reaches a switch. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:TalkFolder = Join-Path ([System.IO.Path]::GetTempPath()) "hvtalk-$([guid]::NewGuid().ToString('N'))"
    $null = [System.IO.Directory]::CreateDirectory($script:TalkFolder)
    # The stand-in program: notes how it was started and each line that it gets, and answers in pieces of a few signs.
    # A line "hang" gets no answer and no prompt until its input is closed (what is typed after it is noted as "more", sign
    # by sign), "leave" ends it in the middle of an answer,
    # "exit" ends it as a logout; "trap" gets an answer that stands still for a moment after the prompt of another switch;
    # behind the prompt after "noisy" comes a message of the switch, and an empty line gets the prompt again.
    $program = @(
        'param([string]$Notes)'
        '$out = [Console]::OpenStandardOutput(); $in = [Console]::OpenStandardInput()'
        'function Put([string]$t) { $b = [Text.Encoding]::ASCII.GetBytes($t); $out.Write($b, 0, $b.Length); $out.Flush() }'
        'function Say([string]$t) { foreach ($p in [regex]::Matches($t, "(?s).{1,7}")) { Put $p.Value } }'
        'function Hear {'
        '    $l = ""; while (($c = $in.ReadByte()) -ge 0) { if ($c -eq 10) { return $l }; $l += [char]$c }; return $null'
        '}'
        'Say "`r`nWelcome to 10.10.50.251`r`n% of nothing is a refusal here`r`n{E}[1mtor-a#{E}[0m ".Replace("{E}", [string][char]27)'
        'while ($null -ne ($line = Hear)) {'
        '    [IO.File]::AppendAllText($Notes, (($line.ToCharArray() | ForEach-Object { [int]$_ }) -join " ") + "`n")'
        '    if ($line -eq "hang") {'
        '        while ($in.ReadByte() -ge 0) { [IO.File]::AppendAllText($Notes, "more`n") }; [IO.File]::AppendAllText($Notes, "over`n"); exit 255'
        '    }'
        '    if ($line -eq "leave") { Say "$line`r`nhalf an ans"; exit 255 }'
        '    if ($line -eq "exit") { exit 0 }'
        '    if ($line -eq "trap") { Say "$line`r`ntor-b#"; Start-Sleep -Milliseconds 600; Say "`r`nthe rest`r`ntor-a# "; continue }'
        '    if ($line -eq "bad") { Say "$line`r`n% Error: Unrecognized command.`r`ntor-a# "; continue }'
        '    if ($line -eq "worse") { Say "$line`r`nIllegal command line`r`ntor-a# "; continue }'
        '    if ($line -eq "careful") { Say "$line`r`n% Warning: a new size can drop frames.`r`ntor-a# "; continue }'
        '    if ($line -eq "noisy") { Say "$line`r`ntor-a# <165>1 the link of port 5 is down`r`n"; continue }'
        '    if ($line -eq "") { Say "`r`ntor-a# "; continue }'
        '    Say "$line`r`nfirst line   `r`n second line`r`ntor-a# "'
        '}'
    )
    [System.IO.File]::WriteAllLines((Join-Path $script:TalkFolder 'program.ps1'), [string[]]$program)
    $of = { param($name) '"' + (Join-Path $script:TalkFolder $name) + '"' }
    $start = "@powershell.exe -NoProfile -ExecutionPolicy Bypass -File $(& $of 'program.ps1') -Notes $(& $of 'typed.txt')"
    [System.IO.File]::WriteAllLines((Join-Path $script:TalkFolder 'client.cmd'), [string[]]@("@echo %* > $(& $of 'told.txt')", $start))
    # What the program got, one text for each line, from the numbers of its signs.
    function script:Get-TalkTyped {
        $lines = @((Get-TalkFile -Name 'typed.txt') -split "`n" | Where-Object { $_ })
        foreach ($line in $lines) { -join @($line -split ' ' | ForEach-Object { [char][int]$_ }) }
    }
    # A file as it is at this moment, also while the program writes it.
    function script:Get-TalkFile {
        param([string]$Name)
        $file = [System.IO.File]::Open((Join-Path $script:TalkFolder $Name), 'Open', 'Read', 'ReadWrite')
        try { return (New-Object System.IO.StreamReader $file).ReadToEnd() } finally { $file.Dispose() }
    }
    $script:TalkWaits = $script:SwitchWaits
}
AfterAll {
    if ($script:TalkFolder -like '*hvtalk-*') { Remove-Item -LiteralPath $script:TalkFolder -Recurse -Force -ErrorAction SilentlyContinue }
    Restore-HVEnvironment
}

Describe 'Step 13, task 13.7: the conversation with a switch' {
    BeforeEach {
        Reset-HV; Install-HVMocks
        Mock Get-ChapterTwoSwitchClient { Join-Path $script:TalkFolder 'client.cmd' }
        [System.IO.File]::WriteAllText((Join-Path $script:TalkFolder 'typed.txt'), '')
        $script:SwitchWaits = @{ Whole = 60; Silent = 20; Hidden = 1; End = 5; Quiet = 200 }
    }
    AfterEach {
        if ($script:Talk) { $null = Close-SwitchTalk -Talk $script:Talk; $script:Talk = $null }
        $script:SwitchWaits = $script:TalkWaits
    }

    # Given a program in the place of ssh that writes a banner, a prompt with colour codes, and its answers in pieces of
    # seven signs; When the conversation opens, five lines are typed and it is closed; Then the program was told to
    # use the wizard's own file of identities, to ask about an unknown switch, to try no key, to ask a password once and
    # to end a connection without a sign of life; the prompt is found, each answer holds the lines of the switch alone, a
    # refusal is named and a warning is none, neither the banner nor the prompt of another switch in an answer counts for
    # anything, the program got exactly the signs that were typed, and it ends by itself with 0; So that what is judged is
    # what the switch wrote; As measured by what the program was told, what it got, and the answers.
    It 'S-SWTALK-1: a line is typed after the prompt, and its answer holds what the switch wrote and nothing else' {
        $talk = $script:Talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        "$($talk.Open)|$($talk.Name)|$($talk.Mode)|$($talk.Why)" | Should -Be 'True|tor-a||'
        $told = Get-TalkFile -Name 'told.txt'
        $told | Should -Match ('\A-tt -o UserKnownHostsFile.HyperV-Node\.switch-hosts\.txt .*StrictHostKeyChecking.ask -o PubkeyAuthentication.no .* ' +
            'admin@10\.10\.50\.251\s*\z')
        $told | Should -Match '-o NumberOfPasswordPrompts.1 .*-o ServerAliveInterval.15 -o ServerAliveCountMax.4 '
        $answer = Read-SwitchAnswer -Talk $talk -Line 'show version | no-more'
        "$($answer.Came)|$($answer.Refused)|$($answer.Lines -join '/')" | Should -Be 'True||first line/ second line'
        (Read-SwitchAnswer -Talk $talk -Line 'bad').Refused | Should -Be '% Error: Unrecognized command.'
        (Read-SwitchAnswer -Talk $talk -Line 'worse').Refused | Should -Be 'Illegal command line'
        (Read-SwitchAnswer -Talk $talk -Line 'careful').Refused | Should -Be ''
        (Read-SwitchAnswer -Talk $talk -Line 'trap').Lines -join '/' | Should -Be 'tor-b#/the rest'
        Close-SwitchTalk -Talk $talk | Should -Be 0
        @(Get-TalkTyped) | Should -Be @('show version | no-more', 'bad', 'worse', 'careful', 'trap', 'exit')
        Close-SwitchTalk -Talk $talk | Should -Be 0
    }

    # Given the same program, which ends in the middle of an answer; When a line is typed; Then the answer did not come,
    # the conversation is over, the next line is not typed, and the end code of the program is told; So that a half
    # answer is never taken for a whole one; As measured by the answer, what the program got, and the code.
    It 'S-SWTALK-2: a connection that ends in the middle of an answer is over: nothing more is typed' {
        $talk = $script:Talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        $answer = Read-SwitchAnswer -Talk $talk -Line 'leave'
        "$($answer.Came)|$($answer.Lines -join '/')|$($talk.Open)|$($talk.Why)" | Should -Be 'False|half an ans|False|the connection ended'
        $next = Send-SwitchLine -Talk $talk -Line 'mtu 9216' -From '' -To ''
        "$($next.Ok)|$($next.May)" | Should -Be 'False|False'
        Close-SwitchTalk -Talk $talk | Should -Be 255
        (Get-TalkFile -Name 'typed.txt').Trim() | Should -Be '108 101 97 118 101'
    }

    # Given the same program, which stops answering; When a line is typed; Then the wizard waits no longer than its limit
    # for a silent switch, says that no prompt came, and ends the program that it started, by its own number; So that a
    # hanging switch never holds the wizard and leaves nothing running; As measured by the time, the words, and the
    # program itself.
    It 'S-SWTALK-3: a switch that stops answering is given up in time, and the program that was started is ended' {
        $script:SwitchWaits = @{ Whole = 60; Silent = 2; End = 1; Quiet = 200 }
        $talk = $script:Talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        $run = $talk.Wire.Run.Id; $typedIn = $talk.Wire.Run.StandardInput.BaseStream
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $answer = Read-SwitchAnswer -Talk $talk -Line 'hang'
        "$($answer.Came)|$($talk.Open)|$($talk.Why)" | Should -Be 'False|False|no prompt came in time'
        $null = Close-SwitchTalk -Talk $talk
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 15
        @(Get-Process -Id $run -ErrorAction SilentlyContinue).Count | Should -Be 0
        $typedIn.CanWrite | Should -BeFalse
        # the program behind it notes that its input was closed: nothing of it is left running
        while ($watch.Elapsed.TotalSeconds -lt 30 -and (Get-TalkFile -Name 'typed.txt') -notmatch 'over') { [System.Threading.Thread]::Sleep(100) }
        Get-TalkFile -Name 'typed.txt' | Should -Match 'over'
    }

    # Given a program named ssh.exe in the first folder of the search path, as Git and other products bring one; When the
    # task looks for its client; Then it takes the one in the system folder of Windows, or none when it is not there,
    # and never the first one; So that a person types the password of a switch into the ssh of Windows and into nothing
    # else; As measured by the path that is found.
    It 'S-SWTALK-4: ssh is the one in the system folder of Windows, never a program of that name on the search path' {
        $first = Join-Path $script:TalkFolder 'first'
        $null = [System.IO.Directory]::CreateDirectory($first)
        [System.IO.File]::WriteAllText((Join-Path $first 'ssh.exe'), 'not a program')
        $was = $env:PATH
        try { $env:PATH = "$first;$was"; $found = & (Get-Command -Name Get-ChapterTwoSwitchClient -CommandType Function) }
        finally { $env:PATH = $was }
        $own = Join-Path ([Environment]::SystemDirectory) 'OpenSSH\ssh.exe'
        $found | Should -Be @('', $own)[[int][System.IO.File]::Exists($own)]
    }

    # Given a console window of its own that is set to UTF-8, and in the place of ssh a program that sets this console to
    # raw, as the ssh of Windows does once the session is open; When the switch shows its first prompt; Then the screen
    # returns to the start of a line by itself again and Ctrl+C is a signal again, also while lines are typed; the first
    # line reaches the switch without a mark of that encoding before it; and after the end the console is as it was
    # before; So that the lines of the wizard can be read in Windows PowerShell, a person can stop a task that hangs, and
    # the first command is not refused; As measured by the modes of the console at each of these moments, and the signs
    # that arrived.
    It 'S-SWTALK-5: the console is put back as soon as the switch showed its prompt, and is as before at the end' {
        $program = Join-Path $PSScriptRoot 'Helpers/Program.SwitchConsole.ps1'
        $exe = (Get-Process -Id $PID).Path
        $raw = '@powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + $program + '" -Act ssh -Folder "' + $script:TalkFolder + '"'
        [System.IO.File]::WriteAllLines((Join-Path $script:TalkFolder 'raw.cmd'), [string[]]@($raw))
        $told = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Act watch -Root "{1}" -Folder "{2}"' -f $program, $global:HVRoot, $script:TalkFolder
        $run = Start-Process -FilePath $exe -ArgumentList $told -WindowStyle Hidden -PassThru
        if (-not $run.WaitForExit(90000)) { $run.Kill(); throw 'the console of the test did not end in time' }
        $modes = @{}
        foreach ($line in [System.IO.File]::ReadAllLines((Join-Path $script:TalkFolder 'modes.txt'))) {
            $name, $value = $line -split '=', 2
            $modes[$name] = $value
        }
        "$($modes.error)|$($modes.answer)|$($modes.exit)" | Should -Be '|an answer|0'
        -join @((Get-TalkFile -Name 'first.txt') -split ' ' | ForEach-Object { [char][int]$_ }) | Should -Be 'show version'
        foreach ($when in 'prompt', 'line') {
            $keys, $screen = @($modes[$when] -split ' ' | ForEach-Object { [int]$_ })
            "$when $($keys -band 1) $($screen -band 8)" | Should -Be "$when 1 0"
        }
        $modes.after | Should -Be $modes.before
    }

    # Given a switch that writes a message right behind its prompt, as one does whose session shows the messages about its
    # links, and then waits; When a line is typed; Then the wizard types an empty line, once, the switch shows its prompt
    # again, the answer is whole and the next line gets its own answer; and a switch that answers nothing at all gets no
    # empty line; So that a message about the link of a port never leaves that port half set; As measured by the answers
    # and what the program got.
    It 'S-SWTALK-6: a message behind the prompt does not end the conversation' {
        $talk = $script:Talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        $answer = Read-SwitchAnswer -Talk $talk -Line 'noisy'
        "$($answer.Came)|$($answer.Refused)|$($answer.Lines -join '/')" | Should -Be 'True||tor-a# <165>1 the link of port 5 is down/'
        (Read-SwitchAnswer -Talk $talk -Line 'show version').Lines -join '/' | Should -Be 'first line/ second line'
        $script:SwitchWaits.Silent = 3
        (Read-SwitchAnswer -Talk $talk -Line 'hang').Came | Should -BeFalse
        (Get-TalkFile -Name 'typed.txt') -split "`n" | ForEach-Object { @($_ -split ' ').Count } | Should -Be @(5, 1, 12, 4, 1)
    }

    # Given a person who presses Ctrl+C while ssh still waits for the switch, or for the password: no conversation is open yet;
    # When the task is stopped there; Then the program that was started is ended and the console is put back, once; So that
    # nothing keeps running after the wizard, and what the console shows next looks right; As measured by the program itself
    # and the calls for the console.
    It 'S-SWTALK-7: a task that is stopped before the first prompt ends ssh and puts the console back' {
        $script:SwitchWaits.End = 1
        Mock Set-SwitchConsole { }
        Mock Wait-SwitchPrompt { $script:TalkStarted = $Talk.Wire.Run.Id; throw 'stopped from outside' }
        { Open-SwitchTalk -Address '10.10.50.251' -User 'admin' } | Should -Throw 'stopped from outside'
        @(Get-Process -Id $script:TalkStarted -ErrorAction SilentlyContinue).Count | Should -Be 0
        Should -Invoke Set-SwitchConsole -Times 1 -Exactly -ParameterFilter { $When -eq 'end' }
    }
}
