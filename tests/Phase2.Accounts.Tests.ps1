# Phase 2, the account steps (2.3 this host, 2.4 / 2.4a-c the nodes, 2.5 the tickets): every account is explained, asked
# with y/N, written and read back from the domain controller it was written to; a no skips that account and the phase
# goes on to "not complete". The record file keeps one entry per written account.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2: the accounts are written, one step each' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'a yes to every question writes the four accounts in order, then refreshes the tickets once, exit 0' {
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1
        Test-HVCallOrder @('Add-DirectoryDelegation', 'Invoke-TicketPurge') | Should -BeTrue
        Get-HVCallCount 'Read-Answer' | Should -Be 6 -Because 'the go question, 2.3, 2.4a, 2.4b, 2.4c and 2.5; 2.6 only reads'
        (Get-HVLineMatch '^OK Phase 2 is complete: this host and the cluster can move VMs to each other\. No cluster node was changed\.$').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: constrained delegation is set both ways for all 3 node\(s\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4a|4b|4c|5|6) +.* OK ').Count | Should -Be 6
        (Get-HVConsoleMatch '^  2\.[12] +.* DONE ').Count | Should -Be 2
    }
    It 'each account is read back from the domain controller it was written to' {
        Invoke-HVLinkRun | Should -Be 0
        Should -Invoke Add-DirectoryDelegation -Times 4 -Exactly -ParameterFilter { $Server -eq 'dc01.corp.example' -and $Domain -eq 'corp.example' }
        foreach ($a in 'HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3') {
            Should -Invoke Get-DirectoryComputer -Times 1 -ParameterFilter { $Name -eq $a -and $Server -eq 'dc01.corp.example' } -Because $a
        }
        (Get-HVLineMatch '^OK checked: HV-NODE-01 read back from dc01\.corp\.example: 12 of 12 name\(s\) present, "any authentication protocol" set$').Count |
            Should -Be 1
        (Get-HVLineMatch '^OK checked: AZL-N2 read back from dc01\.corp\.example: 4 of 4 name\(s\) present').Count | Should -Be 1
        (Get-HVLineMatch '^OK written to AZL-N3$').Count | Should -Be 1
    }
    It 'a write that Active Directory does not keep fails the step: the read-back finds the names missing, exit 3' {
        $global:HVAdIgnore = $true
        Invoke-HVLinkRun | Should -Be 3
        $text = '^FAIL Step 2\.3 Account HV-NODE-01 failed: the step ran, but its result is not there: HV-NODE-01 read back from dc01\.corp\.example: ' +
            '0 of 12 name\(s\) present, "any authentication protocol" NOT set$'
        (Get-HVLineMatch $text).Count | Should -Be 1
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 0
    }
    It 'phase 2 writes no scan and no report and does not call phase 4' {
        Mock Invoke-PhaseReport { Add-HVCall 'Invoke-PhaseReport'; 0 }
        Invoke-HVLinkRun | Should -Be 0
        Get-HVCallCount 'Invoke-PhaseReport' | Should -Be 0
        foreach ($f in 'HyperV-Node.report.html', 'HyperV-Node.scan.json', 'HyperV-Node.vms.csv') {
            Test-Path -LiteralPath (Join-Path (Get-HVFolder) $f) | Should -BeFalse -Because $f
        }
    }
    It 'a no to the go question changes nothing and ends with exit 2' {
        Set-HVAnswers @('n')
        Invoke-HVLinkRun | Should -Be 2
        @($global:HVAdCalls).Count | Should -Be 0
        (Get-HVLineMatch '^INFO Nothing was changed\.$').Count | Should -Be 1
    }
    It 'a node account that only lacks the flag: its step writes no names, the others are DONE' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]4096
        Save-PhaseResult -Phase 2 -Code 0
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('AZL-N2 +0 flag=True')
        (Get-HVConsoleMatch '^  2\.4b +Account AZL-N2 +OK ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4a|4c) +.* DONE ').Count | Should -Be 3
        $text = '^OK checked: AZL-N2 read back from dc01\.corp\.example: 0 of 0 name\(s\) present, "any authentication protocol" set$'
        (Get-HVLineMatch $text).Count | Should -Be 1
    }
}

Describe 'Phase 2: a no at one account step' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
    }

    It 'that account is SKIPPED, the others are written, the proof says which is still to change, exit 1 not complete' {
        Set-HVAnswers @('y', 'y', 'n', 'y', 'y', 'y')
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        (Get-HVConsoleMatch '^  2\.4a +Account AZL-N1 +SKIP ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4b|4c) +.* OK ').Count | Should -Be 3
        (Get-HVLineMatch '^INFO 2\.4a Account AZL-N1: not done, by your answer\. Nothing was changed by this step\.$').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the link is NOT complete yet: still to change: AZL-N1$').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete: some accounts are still to change\. Choose phase 2 again when you are ready\.$').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 0
        (Get-HVConsoleMatch 'AZL-N1 +0 of 4 name\(s\) +NO').Count | Should -Be 1
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1 -Because 'the accounts that were written need the new tickets'
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'a no at every account step: nothing is written, exit 1, the proof names all four' {
        Set-HVAnswers @('y', 'n', 'n', 'n', 'n', 'y')
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
        (Get-HVConsoleMatch '^  2\.(3|4a|4b|4c) +.* SKIP ').Count | Should -Be 4
        (Get-HVLineMatch '^OK checked: the link is NOT complete yet: still to change: HV-NODE-01, AZL-N1, AZL-N2, AZL-N3$').Count | Should -Be 1
    }
    It 'the phase can be chosen again: the account that was skipped is then written, and it ends complete' {
        Set-HVAnswers @('y', 'y', 'n', 'y', 'y', 'y')
        Invoke-HVLinkRun | Should -Be 1
        Set-HVDefaultAnswer 'yes'
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('AZL-N1 +4 flag=True')
        (Get-HVConsoleMatch '^  2\.4a +Account AZL-N1 +OK ').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 1
    }
}

Describe 'Phase 2: each account step is explained before it is asked' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AD['AZL-N2'].Targets = @('cifs/azl-n1')
        $null = Invoke-HVLinkRun
    }

    It 'the head of 2.3: the step, what it changes, the names that are added, why, and the command' {
        (Get-HVConsoleMatch '^  STEP 2/7  2\.3  Account HV-NODE-01  \[CHANGES ACTIVE DIRECTORY\]$').Count | Should -Be 1
        (Get-HVConsoleMatch '^      What: adds 12 name\(s\) to the list "may delegate to" of the computer account HV-NODE-01:$').Count | Should -Be 1
        (Get-HVConsoleMatch '^            the file service \(cifs\) and the migration service of AZL-N1, AZL-N2, AZL-N3, by short and by full name\.$').Count |
            Should -Be 1
        (Get-HVConsoleMatch '^            Sets "use any authentication protocol" on HV-NODE-01\.$').Count | Should -Be 1
        (Get-HVConsoleMatch '^            Written on the domain controller dc01\.corp\.example, as CORP\\hvadmin, through ADSI').Count | Should -Be 4
        (Get-HVConsoleMatch '^            The names, each written as service/computer:$').Count | Should -Be 4
        (Get-HVConsoleMatch '^              Microsoft Virtual System Migration Service: AZL-N1, azl-n1\.corp\.example, AZL-N2, azl-n2\.corp\.example,$').Count |
            Should -Be 1
        (Get-HVConsoleMatch '^ {58}AZL-N3, azl-n3\.corp\.example$').Count | Should -Be 1
        (Get-HVConsoleMatch '^              cifs: AZL-N1, azl-n1\.corp\.example, AZL-N2, azl-n2\.corp\.example, AZL-N3, azl-n3\.corp\.example$').Count |
            Should -Be 1
        (Get-HVConsoleMatch '^      Why:  a move is started by an administrator').Count | Should -Be 1
        (Get-HVConsoleMatch '^            What it allows in effect: whoever controls HV-NODE-01 \(its system account\) can then act on those nodes').Count |
            Should -Be 1
        $command = "^      Command: Set-ADComputer -Identity 'HV-NODE-01\$' -Add @\{ 'msDS-AllowedToDelegateTo' = <the names> \}; " +
            "Set-ADAccountControl -Identity 'HV-NODE-01\$' -TrustedToAuthForDelegation \`$true$"
        (Get-HVConsoleMatch $command).Count | Should -Be 1
    }
    It 'the question of each account names the account' {
        foreach ($a in 'HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3') {
            (Get-HVConsoleMatch "Make this change on $a in Active Directory\?").Count | Should -BeGreaterThan 0 -Because $a
        }
    }
    It 'an account that is trusted as "Kerberos only" today: its step says that the setting then holds for those services too' {
        (Get-HVConsoleMatch 'That account is trusted for other services today as "Kerberos only": the setting then holds for those too\.').Count |
            Should -Be 1
    }
}

Describe 'The record of what was written (HyperV-Node.delegation-record.json)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'one entry per written account: account, added, flagSet, at, by, server' {
        Invoke-HVLinkRun | Should -Be 0
        $record = @(Get-HVRecord)
        $record.Count | Should -Be 4
        @($record | ForEach-Object account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3')
        @($record[0].added).Count | Should -Be 12
        @($record[1].added).Count | Should -Be 4
        $record[0].flagSet | Should -BeTrue
        $record[0].by | Should -Be 'CORP\hvadmin'
        $record[0].server | Should -Be 'dc01.corp.example'
        $record[0].at | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d$'
    }
    It 'an account that was skipped has no entry, and a later run adds to the file' {
        Set-HVAnswers @('y', 'y', 'n', 'y', 'y', 'y')
        $null = Invoke-HVLinkRun
        @(Get-HVRecord | ForEach-Object account) | Should -Be @('HV-NODE-01', 'AZL-N2', 'AZL-N3')
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-HVLinkRun
        @(Get-HVRecord | ForEach-Object account) | Should -Be @('HV-NODE-01', 'AZL-N2', 'AZL-N3', 'AZL-N1')
    }
    It 'a dry run writes no record' {
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
    }
}
