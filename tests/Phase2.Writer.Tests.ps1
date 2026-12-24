# Step 2, the account that writes to Active Directory (S-ADUSER-01 to S-ADUSER-08). Task 2.2a reads what the
# signed-in account may write before anything is written. When it may not, another account is asked for at the
# console: its sign-in is checked first, only the writes are made as that account, and its password is nowhere in
# what the wizard shows or saves. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Marker = 'Marker-Of-A-Typed-Password-771'
    # The mocks of this file: the password prompt gives the marker (or what HVSecretText holds), and the write notes
    # the account it was made as ('' = the signed-in account).
    function script:Install-WriterMocks {
        $global:HVWriters = @()
        $global:HVWriteAsked = @()
        $global:HVSignIns = @()
        $global:HVSecretText = $script:Marker
        Mock Read-GuestSecret {
            $secret = New-Object System.Security.SecureString
            foreach ($c in "$global:HVSecretText".ToCharArray()) { $secret.AppendChar($c) }
            return $secret
        }
        Mock Add-DirectoryDelegation {
            $who = ''
            if ($Credential) { $who = "$($Credential.UserName)" }
            $global:HVWriters += $who
            Set-HVDelegation -Name $Name -Spns $Spns -Flag $Flag
        }
    }
    $script:Accounts = @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3')
    $script:NamePrompt = '  Account for the changes (DOMAIN\name; Enter = none)'
}
AfterAll { $global:HVWriters = $null; $global:HVWriteAsked = $null; $global:HVSignIns = $null; $global:HVSecretText = $null; Restore-HVEnvironment }

Describe 'Step 2: the account that writes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-WriterMocks
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $script:Record = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json'
        $script:Commands = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
    }

    It 'S-ADUSER-01: the signed-in account may write: task 2.2a asks nothing, and every change is written as that account' {
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVWriteAsked) | Should -Be @($script:Accounts | ForEach-Object { ">$_" })
        @($global:HVPrompts | Where-Object { $_ -ceq $script:NamePrompt }).Count | Should -Be 0
        @($global:HVWriters) | Should -Be @('', '', '', '')
        (Get-HVConsoleMatch '^  2\.2a +Validate the account +OK ').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the changes are written as CORP\\hvadmin$').Count | Should -Be 1
        $by = @(Get-Content -LiteralPath $script:Record -Raw | ConvertFrom-Json | ForEach-Object { $_.by } | Select-Object -Unique)
        $by | Should -Be @('CORP\hvadmin')
    }
    It 'S-ADUSER-01: task 2.2a is not needed when nothing is to be written' {
        Invoke-HVLinkRun | Should -Be 0
        $global:HVWriteAsked = @()
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVWriteAsked).Count | Should -Be 0
    }
    It 'S-ADUSER-02: it may not write: another account is asked for, signed in, and every write is made as that account' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        Invoke-HVLinkRun -Answers 'y', '1', 'CORP\adm.one' | Should -Be 0
        $warn = '^WARN Active Directory does not let the account CORP\\hvadmin change the delegation settings of ' +
            'HV-NODE-01, AZL-N1, AZL-N2, AZL-N3\.$'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        @($global:HVSignIns) | Should -Be @('CORP\adm.one')
        (Get-HVLineMatch '^OK signed in to Active Directory as CORP\\adm\.one$').Count | Should -Be 1
        @($global:HVWriters) | Should -Be @('CORP\adm.one', 'CORP\adm.one', 'CORP\adm.one', 'CORP\adm.one')
        @($global:HVWriteAsked | Where-Object { $_ -like 'CORP\adm.one>*' }).Count | Should -Be 4
        (Get-HVLineMatch '^OK checked: the changes are written as CORP\\adm\.one$').Count | Should -Be 1
    }
    It 'S-ADUSER-04: the task text and the record of the change name the other account; the read-back and the tickets are the wizard''s own' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        Invoke-HVLinkRun -Answers 'y', '1', 'CORP\adm.one' | Should -Be 0
        $as = '*Written on the domain controller dc01.corp.example, as CORP\adm.one, through ADSI*'
        @($global:HVConsole | Where-Object { $_ -like $as }).Count | Should -Be 4
        @(Get-Content -LiteralPath $script:Record -Raw | ConvertFrom-Json | ForEach-Object { $_.by } | Select-Object -Unique) | Should -Be @('CORP\adm.one')
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1
        (Get-HVLineMatch '^OK Step 2 is complete').Count | Should -Be 1
    }
    It 'S-ADUSER-03: the password is nowhere in what is shown, in the record or in the commands file' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $global:HVWorld.AdFail = 'AZL-N3'
        $null = Invoke-HVLinkRun -Answers 'y', '1', 'CORP\adm.one'
        @($global:HVConsole | Where-Object { "$_" -like "*$($script:Marker)*" }).Count | Should -Be 0
        @($global:HVLines | Where-Object { "$_" -like "*$($script:Marker)*" }).Count | Should -Be 0
        @($global:HVPrompts | Where-Object { "$_" -like "*$($script:Marker)*" }).Count | Should -Be 0
        foreach ($file in @(Get-ChildItem -LiteralPath (Get-HVFolder) -File)) {
            (Get-Content -LiteralPath $file.FullName -Raw) | Should -Not -Match ([regex]::Escape($script:Marker))
        }
        Test-Path -LiteralPath $script:Commands | Should -BeTrue
    }
    It 'S-ADUSER-05: a sign-in that fails is said and asked once more; the second one works' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $global:HVWorld.SignInFault = @{ 'CORP\adm.typo' = 'the name or the password is not right' }
        Invoke-HVLinkRun -Answers 'y', '1', 'CORP\adm.typo', 'CORP\adm.one' | Should -Be 0
        (Get-HVLineMatch '^WARN The sign-in did not work: the name or the password is not right\. Nothing was written\.$').Count | Should -Be 1
        @($global:HVSignIns) | Should -Be @('CORP\adm.typo', 'CORP\adm.one')
        @($global:HVWriters | Select-Object -Unique) | Should -Be @('CORP\adm.one')
    }
    It 'S-ADUSER-05: after two failed sign-ins nothing is written, the task fails, and the commands file is saved' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $global:HVWorld.SignInFault = @{ 'CORP\adm.typo' = 'the name or the password is not right' }
        Invoke-HVLinkRun -Answers 'y', '1', 'CORP\adm.typo', 'CORP\adm.typo' | Should -Be 3
        @($global:HVSignIns).Count | Should -Be 2
        @($global:HVWriters).Count | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -ceq $script:NamePrompt }).Count | Should -Be 2
        $text = '^FAIL Task 2\.2a Validate the account failed: Active Directory does not let the account CORP\\hvadmin change the delegation ' +
            'settings of HV-NODE-01, AZL-N1, AZL-N2, AZL-N3: nothing was written\. Domain Admins may make this change\. The commands for a domain ' +
            'administrator are saved in .*HyperV-Node\.delegation-commands\.txt; after they ran, choose step 2 again: '
        (Get-HVLineMatch $text).Count | Should -Be 1
        Test-Path -LiteralPath $script:Commands | Should -BeTrue
        Test-Path -LiteralPath $script:Record | Should -BeFalse
    }
    It 'S-ADUSER-05: <Label> is no sign-in try: nothing is sent to Active Directory' -ForEach @(
        @{ Label = 'a name that is not the name of an account'; Name = 'adm;one'; Secret = 'x'; Said = 'that is not the name of an account' }
        @{ Label = 'an empty password'; Name = 'CORP\adm.one'; Secret = ''; Said = 'no password was typed' }
    ) {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $global:HVSecretText = $Secret
        Invoke-HVLinkRun -Answers 'y', '1', $Name, '' | Should -Be 3
        @($global:HVSignIns).Count | Should -Be 0
        @($global:HVWriters).Count | Should -Be 0
        @($global:HVLines | Where-Object { $_ -like "WARN The sign-in did not work: $Said*" }).Count | Should -Be 1
    }
    It 'S-ADUSER-06: no name is typed: the task fails, nothing is written, and the commands for a domain administrator are saved' {
        $global:HVWorld.NoWrite = @{ '' = @('AZL-N2') }
        Invoke-HVLinkRun -Answers 'y', '1', '' | Should -Be 3
        @($global:HVWriters).Count | Should -Be 0
        $fail = '^FAIL Task 2\.2a Validate the account failed: Active Directory does not let the account CORP\\hvadmin change ' +
            'the delegation settings of AZL-N2: '
        (Get-HVLineMatch $fail).Count | Should -Be 1
        @(Get-Content -LiteralPath $script:Commands | Where-Object { $_ -like 'Set-ADComputer -Identity*' }).Count | Should -Be 4
    }
    It 'S-ADUSER-06: the other account may not write either: the task fails, and it is named' {
        $global:HVWorld.NoWrite = @{ '' = '*'; 'CORP\adm.one' = @('AZL-N1') }
        Invoke-HVLinkRun -Answers 'y', '1', 'CORP\adm.one' | Should -Be 3
        @($global:HVWriters).Count | Should -Be 0
        $fail = '^FAIL Task 2\.2a Validate the account failed: Active Directory does not let the account CORP\\adm\.one change ' +
            'the delegation settings of AZL-N1: '
        (Get-HVLineMatch $fail).Count | Should -Be 1
    }
    It 'S-ADUSER-07: after a failed task 2.2a the answer r starts it again, and another account can be named then' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        Invoke-HVLinkRun -Answers 'y', '1', '', 'r', '1', 'CORP\adm.one' | Should -Be 0
        @($global:HVWriters | Select-Object -Unique) | Should -Be @('CORP\adm.one')
        (Get-HVConsoleMatch '^  2\.2a +Validate the account +OK ').Count | Should -Be 1
    }
    It 'S-ADUSER-07: Active Directory refuses a write: the answer r asks for another account and writes that change again as it' {
        $global:HVWorld.AdFail = 'AZL-N2'
        Mock Add-DirectoryDelegation {
            $who = ''
            if ($Credential) { $who = "$($Credential.UserName)"; $global:HVWorld.AdFail = '' }
            $global:HVWriters += $who
            Set-HVDelegation -Name $Name -Spns $Spns -Flag $Flag
        }
        Invoke-HVLinkRun -Answers 'y', 'y', 'y', 'y', 'r', 'CORP\adm.one' | Should -Be 0
        @($global:HVWriters) | Should -Be @('', '', '', 'CORP\adm.one', 'CORP\adm.one')
        (Get-HVLineMatch '^FAIL Task 2\.4b Account AZL-N2 failed: Active Directory refused the change of the computer account AZL-N2 ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.4b +Account AZL-N2 +OK ').Count | Should -Be 1
        $by = @((Get-Content -LiteralPath $script:Record -Raw | ConvertFrom-Json) | ForEach-Object { $_ })   # 5.1 hands the list on as one piece
        @($by | Where-Object { $_.account -eq 'AZL-N2' })[0].by | Should -Be 'CORP\adm.one'
        @($by | Where-Object { $_.account -eq 'AZL-N1' })[0].by | Should -Be 'CORP\hvadmin'
    }
    It 'S-ADUSER-08: an account that is not an administrator of the domain gets the warning about the right, and the step goes on' {
        $global:HVWorld.WriterAdmin = 'no'
        Invoke-HVLinkRun | Should -Be 0
        $text = '^WARN CORP\\hvadmin is not a member of the domain''s Administrators, Domain Admins or Enterprise Admins\. Setting delegation also ' +
            'needs the right "Enable computer and user accounts to be trusted for delegation", '
        (Get-HVLineMatch $text).Count | Should -Be 1
    }
    It 'S-ADUSER-08: what could not be read is said, never taken as a yes, and the write shows it' {
        $global:HVWorld.NoWrite = @{ '' = 'unread' }
        $global:HVWorld.WriterAdmin = 'unknown'
        Invoke-HVLinkRun | Should -Be 0
        $warn = '^WARN What CORP\\hvadmin may write on HV-NODE-01, AZL-N1, AZL-N2, AZL-N3 could not be read from Active Directory: '
        (Get-HVLineMatch $warn).Count | Should -Be 1
        (Get-HVLineMatch '^WARN CORP\\hvadmin could not be read as a member of ').Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -ceq $script:NamePrompt }).Count | Should -Be 0
    }
}

Describe 'Step 2: the three ways to make the changes, and the rights that the moves need' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-WriterMocks
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $script:Commands = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
        $script:Way = 'How shall the changes in Active Directory be made?'
        # The domain administrator who runs the saved commands elsewhere: when the wizard asks whether they ran, the
        # changes of the plan are in the stand-in directory (HVAdminRan says how often that is still to happen).
        $global:HVPlanned = @((Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true -ForWrite $true).Changes)
        $global:HVAdminRan = 0
        Mock Read-Answer -ParameterFilter { $Prompt -like '*the commands ran*' } {
            if ($global:HVAdminRan -gt 0) {
                $global:HVAdminRan--
                foreach ($c in $global:HVPlanned) { $null = Set-HVDelegation -Name $c.Account -Spns $c.Add -Flag $c.Flag }
            }
            Get-HVNextAnswer -Prompt $Prompt
        }
    }
    AfterAll { $global:HVPlanned = $null; $global:HVAdminRan = $null }

    It 'S-ADUSER-09: the validated account is the first way: nothing is asked, and it is said that it was validated' {
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVConsole | Where-Object { "$_" -like "*$($script:Way)*" }).Count | Should -Be 0
        (Get-HVLineMatch '^OK validated: the account CORP\\hvadmin has the rights on the nodes that the moves need$').Count | Should -Be 1
    }
    It 'S-ADUSER-09: an account that may not write gets the choice: another account, the commands file, or stop' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        Invoke-HVLinkRun -Answers 'y', '3' | Should -Be 3
        @($global:HVConsole | Where-Object { "$_" -like "*$($script:Way)*" }).Count | Should -Be 1
        @($global:HVConsole | Where-Object { "$_" -match '^\s+[123]\) (Sign in here as another account|Save the commands|Stop here)' }).Count | Should -Be 3
        @($global:HVWriters).Count | Should -Be 0
        Test-Path -LiteralPath $script:Commands | Should -BeTrue
    }
    It 'S-ADUSER-10: the commands file: the wizard writes nothing, waits, reads back that the changes were made, and completes the step' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $global:HVAdminRan = 1
        Invoke-HVLinkRun -Answers 'y', '2', '' | Should -Be 0
        @($global:HVWriters).Count | Should -Be 0
        (Get-HVLineMatch '^INFO The commands are saved in .*HyperV-Node\.delegation-commands\.txt\.$').Count | Should -Be 1
        (Get-HVLineMatch '^OK read back from dc01\.corp\.example: every change of the commands is there$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4a|4b|4c) +Account .* SKIP ').Count | Should -Be 4
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1
        (Get-HVLineMatch '^OK Step 2 is complete').Count | Should -Be 1
        @(Get-Content -LiteralPath $script:Commands | Where-Object { $_ -like 'Set-ADComputer -Identity*' }).Count | Should -Be 4
    }
    It 'S-ADUSER-11: the commands did not run yet: it says what is not there, and s stops with the step not complete' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        Invoke-HVLinkRun -Answers 'y', '2', '', 's' | Should -Be 1
        $warn = '^WARN Not there yet, read from dc01\.corp\.example: HV-NODE-01 \(0 of 12 name\(s\), "any authentication protocol" not set\); AZL-N1 '
        (Get-HVLineMatch $warn).Count | Should -Be 1
        @($global:HVWriters).Count | Should -Be 0
        (Get-HVLineMatch '^OK Step 2 is complete').Count | Should -Be 0
        (Get-HVLineMatch '^WARN Step 2 is not complete: some accounts are still to change\.').Count | Should -Be 1
    }
    It 'S-ADUSER-12: a right that the moves need is missing on a node: it is said at the link, and the link is made all the same' {
        $global:HVWorld.ShareClosed = @('AZL-N2')
        Invoke-HVLinkRun | Should -Be 0
        $warn = '^WARN For the moves: Administrator of every node: FAIL\. The administrators'' share of AZL-N2 does not open\. '
        (Get-HVLineMatch $warn).Count | Should -Be 1
        (Get-HVLineMatch '^OK validated: the account ').Count | Should -Be 0
    }
}

Describe 'The reads behind task 2.2a' {
    BeforeAll { Reset-HV }

    It 'a sign-in is made signed and encrypted, as the account that was typed, and never without a place to sign in to' -Skip:($env:OS -ne 'Windows_NT') {
        $secret = New-Object System.Security.SecureString
        foreach ($c in 'x1'.ToCharArray()) { $secret.AppendChar($c) }
        $credential = New-Object System.Management.Automation.PSCredential('CORP\adm.one', $secret)
        $entry = New-DirectoryRootEntry -Root 'dc01.corp.example' -Credential $credential
        "$($entry.psbase.AuthenticationType)" | Should -Be 'Secure, Signing, Sealing'
        $entry.psbase.Username | Should -Be 'CORP\adm.one'
        $entry.psbase.Path | Should -Be 'LDAP://dc01.corp.example'
        { New-DirectoryRootEntry -Root '' -Credential $credential } | Should -Throw '*no domain and no domain controller is known*'
    }
    # The read is a method: a property would hide the error.
    It 'a sign-in that cannot be made is never taken as one that worked' -Skip:($env:OS -ne 'Windows_NT') {
        $secret = New-Object System.Security.SecureString
        foreach ($c in 'x1'.ToCharArray()) { $secret.AppendChar($c) }
        $credential = New-Object System.Management.Automation.PSCredential('CORP\adm.one', $secret)
        Test-DirectorySignIn -Root '127.0.0.1:1' -Credential $credential | Should -Not -BeNullOrEmpty
    }
    It 'a failed sign-in is said by its code, never by the text of the error: <Code>' -ForEach @(
        @{ Code = -2147023570; Said = 'the name or the password is not right' }
        @{ Code = -2147022987; Said = 'that account is locked out' }
        @{ Code = -2147016646; Said = 'the domain controller did not answer' }
        @{ Code = -2147467259; Said = 'Active Directory did not take the sign-in (error 0x80004005)' }
    ) {
        $inner = New-Object System.Runtime.InteropServices.COMException('TEXT-OF-WINDOWS', $Code)
        $record = New-Object System.Management.Automation.ErrorRecord($inner, 'x', 'NotSpecified', $null)
        Get-DirectorySignInFault -Problem $record | Should -Be $Said
    }
    It 'the groups that hold the right by default: the domain''s Administrators, Domain Admins, Enterprise Admins, and no other' {
        Test-DelegationAdminSid -Sid 'S-1-5-32-544' | Should -BeTrue
        Test-DelegationAdminSid -Sid 'S-1-5-21-11-22-33-512' | Should -BeTrue
        Test-DelegationAdminSid -Sid 'S-1-5-21-11-22-33-519' | Should -BeTrue
        Test-DelegationAdminSid -Sid 'S-1-5-21-11-22-33-513' | Should -BeFalse
        Test-DelegationAdminSid -Sid 'S-1-5-21-11-22-33-5120' | Should -BeFalse
        Test-DelegationAdminSid -Sid 'S-1-5-32-545' | Should -BeFalse
    }
    It 'the name of an account: DOMAIN\name, name@domain or a name alone; nothing that could act as more' {
        foreach ($good in 'CORP\adm.one', 'adm.one@corp.example', 'adm-one', 'CORP\svc hv') { Test-LinkWriterName -Name $good | Should -BeTrue }
        foreach ($bad in '', 'adm;one', 'CORP\adm\one', 'a b@corp.example', "adm`none", 'adm"one') { Test-LinkWriterName -Name $bad | Should -BeFalse }
    }
}
