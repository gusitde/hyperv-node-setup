# The rights of a task, scoped and then scanned (HyperVNode/Rights/Scope.ps1): first what the task needs, place by place, then
# the signed-in account read against it. The scenarios S-RIGHTS-1 to S-RIGHTS-6, S-RIGHTS-14 and S-RIGHTS-17, one case each, named
# after its id. Given is the set-up, When the action, Then and As measured by the assertions. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The seven rows of a move, each a PASS, with -Change: key -> @(result, found, do) for the rows that are not.
    function global:New-HVScopeRows {
        param([hashtable]$Change = @{})
        return @(foreach ($key in @('Domain', 'Acted', 'Session', 'NodeAdmin', 'HyperV', 'Cluster', 'Admin')) {
                if ($Change.ContainsKey($key)) { New-RightsRow -Key $key -Result $Change[$key][0] -Found $Change[$key][1] -Do $Change[$key][2] }
                else { New-RightsRow -Key $key -Result 'PASS' -Found "tested for $key" }
            })
    }
}
AfterAll {
    Close-DetailLog
    Remove-Item -Path function:global:New-HVScopeRows -ErrorAction SilentlyContinue
    Remove-Variable -Name HVScopeLog -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The rights of a task: the scope, then the scan of the signed-in account' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
        $global:HVScopeLog = New-Object System.Collections.ArrayList
        Mock Write-DetailLog { [void]$global:HVScopeLog.Add("$Kind $Text") }
        Mock Get-DetailAccountGroups { 'CORP\Domain Users; CORP\HV-Operators; BUILTIN\Administrators' }
        $script:For = 'the proof of the path'
    }

    It 'S-RIGHTS-1: the scope says each right in exact words, place by place: the domain, the cluster, this server' {
        Test-RightsScope -Rows (New-HVScopeRows) -For $script:For | Should -BeTrue
        $needs = @(Get-HVLineMatch '^INFO (In the domain|On the cluster|On this server): ')
        $needs.Count | Should -Be 7
        $first = 'INFO In the domain: an account of the domain of this server and of the cluster is signed in ' +
            '(a plain domain user: no domain administrator).'
        $needs[0] | Should -Be $first
        $needs[3] | Should -Be 'INFO On the cluster: the account is a member of the local group Administrators of every node.'
        $full = 'INFO On the cluster: the account has full control in the access list of the cluster (Grant-ClusterAccess -User <account> -Full).'
        $needs[5] | Should -Be $full
        $last = 'INFO On this server: the account is a member of the local group Administrators, and this window was started as administrator.'
        $needs[6] | Should -Be $last
        (Test-HVInOrder @('THE RIGHTS THIS NEEDS', 'In the domain', 'On the cluster', 'On this server', 'WHAT YOUR ACCOUNT HAS')) | Should -BeTrue
    }

    It 'S-RIGHTS-2: every right is there: one OK line, and nothing asks for a domain administrator' {
        Test-RightsScope -Rows (New-HVScopeRows) -For $script:For | Should -BeTrue
        $ok = '^OK Your account .+ has every right that the proof of the path needs and that could be tested \(7 of 7\)\.$'
        @(Get-HVLineMatch $ok).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_.StartsWith('FAIL ') -or $_.StartsWith('WARN ') }).Count | Should -Be 0
    }

    It 'S-RIGHTS-3: a right is not found: it is named with its place, what was found, what is needed and how it is given, as a warning' {
        $do = "Have the cluster's administrator put the account into the Administrators group of each node."
        $rows = New-HVScopeRows -Change @{
            NodeAdmin = @('FAIL', "the administrators' share of AZL-N2 does not open", $do)
            HyperV    = @('NOT KNOWN', 'AZL-N2 is Down', 'Validate again when it is up.') }
        Test-RightsScope -Rows $rows -For $script:For | Should -BeFalse
        $missing = "WARN MISSING. On the cluster: Administrator of every node. The administrators' share of AZL-N2 does not open. " +
            "Needed: the account is a member of the local group Administrators of every node. $do"
        @($global:HVLines | Where-Object { $_ -eq $missing }).Count | Should -Be 1
        $untested = 'WARN NOT TESTED. On the cluster: May read Hyper-V on every node. AZL-N2 is Down. Validate again when it is up.'
        @($global:HVLines | Where-Object { $_ -eq $untested }).Count | Should -Be 1
        $end = '^WARN The scan did not find 1 of the 7 rights that the proof of the path needs for your account .+\. Nothing was changed\. ' +
            'A domain administrator is not needed: the rights named above are\.$'
        @(Get-HVLineMatch $end).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_.StartsWith('FAIL ') }).Count | Should -Be 0 -Because 'the scan is one reading: it ends no task by itself'
    }

    It 'S-RIGHTS-14: a session that cannot ask: a right that the scan did not find is a FAIL there, nothing is asked, and the code is 1' {
        $rows = New-HVScopeRows -Change @{ Cluster = @('FAIL', "the cluster's access list gives it: read", 'Grant it.') }
        Set-HVCanAsk $false
        Confirm-RightsScope -Rows $rows -For $script:For | Should -Be 1
        $said = 'FAIL This session cannot ask, so the proof of the path does not start without the rights that the scan did not find: ' +
            'run the wizard at the console.'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
        @(Get-HVConsoleMatch 'although the scan did not find').Count | Should -Be 0
        Set-HVCanAsk $true
        Confirm-RightsScope -Rows (New-HVScopeRows) -For $script:For | Should -Be 0 -Because 'with every right there, nothing is asked'
        @(Get-HVConsoleMatch 'although the scan did not find').Count | Should -Be 0
    }

    It 'S-RIGHTS-17: what was found ends with a full stop already (an error text of Windows): the line gets no second one' {
        $rows = New-HVScopeRows -Change @{ HyperV = @('FAIL', 'AZL-N2: Access is denied.', 'The account must be an administrator of the node.') }
        $null = Test-RightsScope -Rows $rows -For $script:For
        $line = @(Get-HVLineMatch '^WARN MISSING\. On the cluster: May read Hyper-V on every node\. ')
        $line.Count | Should -Be 1
        $line[0] | Should -Match 'AZL-N2: Access is denied\. Needed: '
        $line[0] | Should -Not -Match '\.\.'
        ConvertTo-SentenceText 'it is off' | Should -Be 'It is off.'
        ConvertTo-SentenceText '' | Should -Be ''
    }

    It 'S-RIGHTS-5: a cluster that refuses the account: the rights on the cluster are a FAIL with the refusal, and no other name is asked for' {
        $why = "'azl-old' refuses the account CORP\op: it must be an administrator on the cluster nodes"
        Mock Find-Cluster { @{ Error = "$why." } }
        Mock Request-WizardCluster { throw 'a cluster name was asked for' }
        $read = Read-RightsLink -Cfg @{ ClusterName = 'azl-old' } -Running $true
        $read.Refused | Should -BeTrue
        $read.Why | Should -Be $why
        $rows = @(Get-RightsRefusedRows -Why $read.Why)
        @($rows | Where-Object { $_.Result -eq 'FAIL' } | ForEach-Object { $_.Key }) | Should -Be @('Session', 'NodeAdmin', 'HyperV', 'Cluster')
        @($rows | Where-Object { $_.Result -eq 'FAIL' -and $_.Found -eq $why -and $_.Do -match 'Administrators group of each node' }).Count | Should -Be 4
        @($rows | Where-Object { $_.Result -eq 'NOT KNOWN' } | ForEach-Object { $_.Key }) | Should -Be @('Write', 'Grant', 'Versions')
        Mock Find-Cluster { @{ Error = "'azl-old' was not found in DNS or Active Directory." } }
        Get-RightsRefusal -Cfg @{ ClusterName = 'azl-old' } | Should -Be ''
        Get-RightsRefusal -Cfg @{ ClusterName = '' } | Should -Be ''
    }

    It 'S-RIGHTS-6: step 5 is refused by the cluster: after the FAIL line the rights it needs are said, place by place' {
        Mock Test-ThisIsClusterNode { $false }
        Mock Stop-AtOpenFolder { $false }
        Mock Test-HyperVMissing { $false }
        Mock Request-MoveCluster { $null }
        Mock Get-ClusterLink { @{ Error = "'azl-old' refuses the account CORP\op: it must be an administrator on the cluster nodes." } }
        Test-MovePhaseGates -Run (New-MoveRun -Cfg @{ ClusterName = 'azl-old' }) | Should -Be 1
        @(Get-HVLineMatch "^FAIL The link with azl-old: 'azl-old' refuses the account ").Count | Should -Be 1
        @(Get-HVLineMatch '^INFO (In the domain|On the cluster|On this server): ').Count | Should -Be 7
        @(Get-HVLineMatch '^INFO The cluster refused your account .+ the rights on the cluster are missing\. Helper R of the first page ').Count | Should -Be 1
        Mock Get-ClusterLink { @{ Error = "'azl-old' was not found in DNS or Active Directory." } }
        Clear-HVRun
        Test-MovePhaseGates -Run (New-MoveRun -Cfg @{ ClusterName = 'azl-old' }) | Should -Be 1
        @(Get-HVLineMatch '^INFO (In the domain|On the cluster|On this server): ').Count | Should -Be 0
    }

    It 'S-RIGHTS-4: the log of the run holds the groups of the account and every right as it was read' {
        $rows = New-HVScopeRows -Change @{ Cluster = @('FAIL', "the cluster's access list gives it: read", 'Grant it.') }
        $null = Test-RightsScope -Rows $rows -For $script:For
        $groups = '^FACT rights read for .+; its groups: CORP\\Domain Users; CORP\\HV-Operators; BUILTIN\\Administrators$'
        @($global:HVScopeLog | Where-Object { $_ -match $groups }).Count | Should -Be 1
        @($global:HVScopeLog | Where-Object { $_ -match "^FACT right '" }).Count | Should -Be 7
        $one = "FACT right 'Full control of the cluster' (On the cluster): FAIL: the cluster's access list gives it: read"
        @($global:HVScopeLog | Where-Object { $_ -eq $one }).Count | Should -Be 1
    }
}
