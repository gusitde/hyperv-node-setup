# Phase 2, when Active Directory refuses a change: the sentence (the reason of Active Directory, who may make the change,
# the file of commands with ONLY the changes still open, what phase 2 does afterwards), the exit code 3, and the accounts
# that were written before, which stay written and are in the record file.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2: a refused step' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $script:Commands = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
    }

    It 'the refused step ends the phase with exit 3; the accounts before it stay written, the ones after it are not tried' {
        $global:HVWorld.AdFail = 'AZL-N2'
        Invoke-HVLinkRun | Should -Be 3
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True')
        @($global:HVWorld.AD['HV-NODE-01'].Targets).Count | Should -Be 12
        @($global:HVWorld.AD['AZL-N1'].Targets).Count | Should -Be 4
        @($global:HVWorld.AD['AZL-N2'].Targets).Count | Should -Be 0
        @($global:HVWorld.AD['AZL-N3'].Targets).Count | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 0
        (Get-HVConsoleMatch '^  2\.4b +Account AZL-N2 +FAIL ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4a) +.* OK ').Count | Should -Be 2
    }
    It 'the sentence: the reason of Active Directory, who may make the change, the file, and what phase 2 does afterwards' {
        $global:HVWorld.AdFail = 'AZL-N2'
        $null = Invoke-HVLinkRun
        $text = '^FAIL Step 2\.4b Account AZL-N2 failed: Active Directory refused the change of the computer account AZL-N2 ' +
            '\(Insufficient access rights to perform the operation\.\)\. The account CORP\\hvadmin may not set delegation: Domain Admins may\. '
        (Get-HVLineMatch $text).Count | Should -Be 1
        $file = 'The commands for a domain administrator are saved in .*HyperV-Node\.delegation-commands\.txt; after they ran, ' +
            "choose phase 2 again: it then refreshes this host's Kerberos tickets and checks every node\.$"
        (Get-HVLineMatch $file).Count | Should -Be 1
        (Get-HVLineMatch 'Already changed').Count | Should -Be 0
    }
    It 'the commands file holds only the changes that are still open' {
        $global:HVWorld.AdFail = 'AZL-N2'
        $null = Invoke-HVLinkRun
        Test-Path -LiteralPath $script:Commands | Should -BeTrue
        $c = @(Get-Content -LiteralPath $script:Commands)
        @($c | Where-Object { $_ -like "Set-ADComputer -Identity 'AZL-N2`$'*" }).Count | Should -Be 1
        @($c | Where-Object { $_ -like "Set-ADComputer -Identity 'AZL-N3`$'*" }).Count | Should -Be 1
        @($c | Where-Object { $_ -like "*'HV-NODE-01`$'*" -or $_ -like "*'AZL-N1`$'*" }).Count | Should -Be 0 -Because 'these two were written'
        @($c | Where-Object { $_ -like 'Set-ADAccountControl*' }).Count | Should -Be 2
        $c[-2] | Should -Be '# Then, on HV-NODE-01: start Setup-HyperVNode.ps1 and choose phase 2 again.'
    }
    It 'the accounts written before the refusal are in the record file, the refused one is not' {
        $global:HVWorld.AdFail = 'AZL-N2'
        $null = Invoke-HVLinkRun
        @(Get-HVRecord | ForEach-Object account) | Should -Be @('HV-NODE-01', 'AZL-N1')
    }
    It 'the first account refused: every change is open, no record, exit 3' {
        $global:HVWorld.AdFail = '*'
        Invoke-HVLinkRun | Should -Be 3
        @(Get-HVRecord).Count | Should -Be 0
        @(Get-Content -LiteralPath $script:Commands | Where-Object { $_ -like 'Set-ADComputer*' }).Count | Should -Be 4
    }
    It 'a message with the word referral adds the sentence about a writable copy; another message does not' {
        $global:HVAdRefusal = 'A referral was returned from the server.'
        $global:HVWorld.AdFail = 'AZL-N1'
        $null = Invoke-HVLinkRun
        (Get-HVLineMatch '^FAIL Step 2\.4a .*\(A referral was returned from the server\.\)').Count | Should -Be 1
        (Get-HVLineMatch 'A referral means that the domain controller that answered holds no writable copy of the account\.').Count | Should -Be 1
        $global:HVAdRefusal = 'Access is denied.'
        $null = Invoke-HVLinkRun
        (Get-HVLineMatch 'refused the change of the computer account AZL-N1 \(Access is denied\.\)').Count | Should -Be 1
        (Get-HVLineMatch 'A referral means').Count | Should -Be 0
    }
}

Describe 'Get-LinkRefusalText' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $script:Ctx = @{ Link = $link; Done = @('HV-NODE-01') }
        $script:Change = $link.Changes[1]
    }

    It 'takes the reason from the innermost exception, first line only' {
        $inner = New-Object System.InvalidOperationException "The server says no`nsecond line"
        $outer = New-Object System.Exception 'outer wrapper', $inner
        $problem = New-Object System.Management.Automation.ErrorRecord $outer, 'Id', 'NotSpecified', $null
        $text = Get-LinkRefusalText -Ctx $script:Ctx -Change $script:Change -Problem $problem
        $text | Should -Match '^Active Directory refused the change of the computer account AZL-N1 \(The server says no\)\. '
        $text | Should -Not -Match 'second line|outer wrapper'
    }
    It 'the file has only the open changes: those that are not in Done' {
        $problem = New-HVCimError -Message 'denied' -ErrorId 'Id'
        $null = Get-LinkRefusalText -Ctx $script:Ctx -Change $script:Change -Problem $problem
        $c = @(Get-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'))
        @($c | Where-Object { $_ -like 'Set-ADComputer*' }).Count | Should -Be 3
        @($c | Where-Object { $_ -like "*'HV-NODE-01`$'*" }).Count | Should -Be 0
    }
    It 'a file that cannot be saved leaves out the sentence about the file' {
        $global:HVAnswersPath = '/nonexistent-hv-folder/deeper/HyperV-Node.answers.json'
        $problem = New-HVCimError -Message 'denied' -ErrorId 'Id'
        $text = Get-LinkRefusalText -Ctx $script:Ctx -Change $script:Change -Problem $problem
        $text | Should -Match 'may not set delegation: Domain Admins may\.$'
        $text | Should -Not -Match 'saved in'
    }
}
