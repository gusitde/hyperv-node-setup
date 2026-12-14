# The rights of a task, scoped and then scanned (HyperVNode/Rights/Scope.ps1): first what the task needs, place by place, then
# the signed-in account read against it. The scenarios S-RIGHTS-1 to S-RIGHTS-4, one case each, named after its id. Given is the
# set-up, When the action, Then and As measured by the assertions. Fictional names only. ASCII only.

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

    It 'S-RIGHTS-3: a right is missing: it is named with its place, what was found, what is needed and how it is given' {
        $do = "Have the cluster's administrator put the account into the Administrators group of each node."
        $rows = New-HVScopeRows -Change @{
            NodeAdmin = @('FAIL', "the administrators' share of AZL-N2 does not open", $do)
            HyperV    = @('NOT KNOWN', 'AZL-N2 is Down', 'Validate again when it is up.') }
        Test-RightsScope -Rows $rows -For $script:For | Should -BeFalse
        $missing = "FAIL MISSING. On the cluster: Administrator of every node. The administrators' share of AZL-N2 does not open. " +
            "Needed: the account is a member of the local group Administrators of every node. $do"
        @($global:HVLines | Where-Object { $_ -eq $missing }).Count | Should -Be 1
        $untested = 'WARN NOT TESTED. On the cluster: May read Hyper-V on every node. AZL-N2 is Down. Validate again when it is up.'
        @($global:HVLines | Where-Object { $_ -eq $untested }).Count | Should -Be 1
        $end = '^FAIL The rights of your account .+ are not enough for the proof of the path: 1 of 7 are missing\. Nothing was changed\. ' +
            'A domain administrator is not needed: the rights named above are\.$'
        @(Get-HVLineMatch $end).Count | Should -Be 1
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
