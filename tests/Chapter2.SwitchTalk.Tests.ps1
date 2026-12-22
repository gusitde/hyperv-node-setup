# Step 13 of chapter 2, task 13.7: the conversation with a switch, over a real program (S-SWTALK-1 to S-SWTALK-3).
# PROPOSALS, from the independent review of the task on 22 December 2026. The other tests of the task answer in place of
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
    # A line "hang" gets no answer and no prompt until its input is closed, "leave" ends it in the middle of an answer,
    # "exit" ends it as a logout; "trap" gets an answer that stands still for a moment after the prompt of another switch.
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
        '    if ($line -eq "hang") { while ($in.ReadByte() -ge 0) { }; [IO.File]::AppendAllText($Notes, "over`n"); exit 255 }'
        '    if ($line -eq "leave") { Say "$line`r`nhalf an ans"; exit 255 }'
        '    if ($line -eq "exit") { exit 0 }'
        '    if ($line -eq "trap") { Say "$line`r`ntor-b#"; Start-Sleep -Milliseconds 600; Say "`r`nthe rest`r`ntor-a# "; continue }'
        '    if ($line -eq "bad") { Say "$line`r`n% Error: Unrecognized command.`r`ntor-a# "; continue }'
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
    function script:Get-TalkFile { param([string]$Name) return ([System.IO.File]::ReadAllText((Join-Path $script:TalkFolder $Name))) }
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
        $script:SwitchWaits = @{ Whole = 60; Silent = 20; End = 5; Quiet = 200 }
    }
    AfterEach { $script:SwitchWaits = $script:TalkWaits }

    # Given a program in the place of ssh that writes a banner, a prompt with colour codes, and its answers in pieces of
    # seven signs; When the conversation opens, three lines are typed and it is closed; Then the program was told to
    # use the wizard's own file of identities, to ask about an unknown switch and to try no key; the prompt is found,
    # each answer holds the lines of the switch alone, a refusal is named, neither the banner nor the prompt of another
    # switch in an answer counts for anything, the program got exactly the signs that were typed, and it ends by itself
    # with 0; So that what is judged is what the switch wrote; As measured by what the program was told, what it got,
    # and the answers.
    It 'S-SWTALK-1: a line is typed after the prompt, and its answer holds what the switch wrote and nothing else' {
        $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        "$($talk.Open)|$($talk.Name)|$($talk.Mode)|$($talk.Why)" | Should -Be 'True|tor-a||'
        $told = Get-TalkFile -Name 'told.txt'
        $told | Should -Match ('\A-tt -o UserKnownHostsFile.HyperV-Node\.switch-hosts\.txt .*StrictHostKeyChecking.ask -o PubkeyAuthentication.no .* ' +
            'admin@10\.10\.50\.251\s*\z')
        $answer = Read-SwitchAnswer -Talk $talk -Line 'show version | no-more'
        "$($answer.Came)|$($answer.Refused)|$($answer.Lines -join '/')" | Should -Be 'True||first line/ second line'
        (Read-SwitchAnswer -Talk $talk -Line 'bad').Refused | Should -Be '% Error: Unrecognized command.'
        (Read-SwitchAnswer -Talk $talk -Line 'trap').Lines -join '/' | Should -Be 'tor-b#/the rest'
        Close-SwitchTalk -Talk $talk | Should -Be 0
        @(Get-TalkTyped) | Should -Be @('show version | no-more', 'bad', 'trap', 'exit')
        Close-SwitchTalk -Talk $talk | Should -Be 0
    }

    # Given the same program, which ends in the middle of an answer; When a line is typed; Then the answer did not come,
    # the conversation is over, the next line is not typed, and the end code of the program is told; So that a half
    # answer is never taken for a whole one; As measured by the answer, what the program got, and the code.
    It 'S-SWTALK-2: a connection that ends in the middle of an answer is over: nothing more is typed' {
        $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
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
        $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        $run = $talk.Wire.Run.Id
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $answer = Read-SwitchAnswer -Talk $talk -Line 'hang'
        "$($answer.Came)|$($talk.Open)|$($talk.Why)" | Should -Be 'False|False|no prompt came in time'
        $null = Close-SwitchTalk -Talk $talk
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 15
        @(Get-Process -Id $run -ErrorAction SilentlyContinue).Count | Should -Be 0
        # the program behind it notes that its input was closed: nothing of it is left running
        while ($watch.Elapsed.TotalSeconds -lt 30 -and (Get-TalkFile -Name 'typed.txt') -notmatch 'over') { [System.Threading.Thread]::Sleep(100) }
        Get-TalkFile -Name 'typed.txt' | Should -Match 'over'
    }
}
