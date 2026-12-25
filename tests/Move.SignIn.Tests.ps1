# Moves by copy with an account whose sign-in at other servers ends after four hours: a member of the group Protected Users (S-SIGNEND-1 for
# step 16, S-SIGNEND-2 for step 5). The stand-ins: Helpers/Extra.Across.ps1, Extra.AcrossCut.ps1 and Extra.Move*.ps1. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $two = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $two 'Parts.psd1')).Parts)) { . (Join-Path $two $part) }
    $script:Group = @('S-1-5-21-111-222-333-513', 'S-1-5-21-111-222-333-525')
    $script:Asked = 'Move VMs by copy with this account all the same\?'
    $script:Said = 'is a member of the group Protected Users: Windows ends its sign-in at other servers after four hours, and gives it no new one'
    $script:Why = 'the sign-in of \S+ at other servers ends after four hours, and nobody said yes to that'
}
AfterAll {
    Remove-Variable -Name 'HVAcross' -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'A copy and a sign-in that ends after four hours' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # Given an account in the group Protected Users, and one that is not; When VMs are marked in step 16; Then the first one is told that its
    # sign-in ends after four hours and is asked once, before any other question: with Enter no VM is changed and each has its line, with y the
    # move goes on; and the other account hears nothing of it; So that no VM stays off in the night because the session that copied it could
    # not go on; As measured by the lines, the questions, the results and the calls.
    It 'S-SIGNEND-1: step 16 asks before it copies with an account whose sign-in ends, and a no moves nothing' {
        $all = @('y', 'y', 'y', 'y', 'y', 'yes')
        $cases = @(@{ Sids = $script:Group; Answers = @('y', '') + $all; Moved = $false; Told = 1 },
            @{ Sids = $script:Group; Answers = @('y', 'y') + @($all | Select-Object -Skip 1); Moved = $true; Told = 1 },
            @{ Sids = @($script:Group[0], 'S-1-5-32-525'); Answers = $all; Moved = $true; Told = 0 })
        foreach ($case in $cases) {
            Set-HVAcross
            Install-HVAcrossMocks
            Clear-HVRun
            $global:HVAcross.Sids = $case.Sids
            $run = Invoke-HVAcrossRun -Answers $case.Answers
            $text = Get-HVAcrossText
            $asked = Get-HVAcrossAsked
            [regex]::Matches($text, $script:Said).Count | Should -Be $case.Told -Because $text
            [regex]::Matches($asked, $script:Asked).Count | Should -Be $case.Told -Because $asked
            (@(@($global:HVAcross.Calls) -like 'copy *').Count -gt 0) | Should -Be $case.Moved -Because (@($global:HVAcross.Calls) -join ' | ')
            if ($case.Moved) { $run.Exit | Should -Be 0 -Because $text; continue }
            $text | Should -Match "APP-VM-01 \(now on AZL-N1\): not moved: $($script:Why)" -Because $text
            $asked | Should -Not -Match 'Shut running VMs down for their move\?' -Because $asked
            @($global:HVAcross.Calls).Count | Should -Be 0 -Because (@($global:HVAcross.Calls) -join ' | ')
        }
    }

    # Given a run of step 5 with an account in the group Protected Users; When its VMs are marked; Then a run that copies is asked once, before
    # the shut-down question, and with Enter its list ends before its first VM; and neither a live run, nor the wizard's own test VM, nor
    # another account is asked; So that the same holds for the VMs of this server; As measured by the questions and by what ended the list.
    It 'S-SIGNEND-2: step 5 asks the same for a run that copies, and for no other' {
        $rows = @([pscustomobject]@{ name = 'APP-VM-01'; state = 'Running' })
        $cases = @(@{ Method = 'copy'; Sids = $script:Group; Answers = @(''); Ends = $true; Shut = 0 },
            @{ Method = 'copy'; Sids = $script:Group; Answers = @('y', 'y', ''); Ends = $false; Shut = 1; Asked = 1 },
            @{ Method = 'copy'; Sids = $script:Group; Answers = @('y'); Ends = $false; Shut = 1; Proving = $true },
            @{ Method = 'live'; Sids = $script:Group; Answers = @('y'); Ends = $false; Shut = 0 },
            @{ Method = 'copy'; Sids = @($script:Group[0]); Answers = @('y', ''); Ends = $false; Shut = 1 })
        foreach ($case in $cases) {
            Clear-HVRun
            $global:HVSignSids = $case.Sids
            Mock Get-MoveTokenSids { @($global:HVSignSids) }
            $run = New-MoveRun -Cfg $null
            $run.Cluster = 'CLU-01'
            $run.Proving = [bool]$case.Proving
            $run.Record = @{ Proof = @{ cluster = 'CLU-01'; method = $case.Method }; Moves = @() }
            Set-HVAnswers $case.Answers
            Set-MoveRunLive -Run $run -Rows $rows
            $because = "$($case.Method), proving $($run.Proving): $($global:HVConsole -join ' / ')"
            [bool]$run.Ended | Should -Be $case.Ends -Because $because
            if ($case.Ends) { $run.Ended | Should -Match $script:Why -Because $because }
            @(Get-HVConsoleMatch $script:Asked).Count | Should -Be ([int]$case.Ends + [int]$case.Asked) -Because $because
            @(Get-HVConsoleMatch 'Shut running VMs down for their move\?').Count | Should -Be $case.Shut -Because $because
        }
        Remove-Variable -Name 'HVSignSids' -Scope Global -ErrorAction SilentlyContinue
    }
}
