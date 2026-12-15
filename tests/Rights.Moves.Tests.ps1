# The rights are read for the account that moves (HyperVNode/Rights, the start of flows I and O of phase 5, the record of the moves):
# the proof of the path names the account that made it, the row of the path is a PASS only for that account, and a move starts with
# the rights of the signed-in account, before anything is asked. The scenarios S-RIGHTS-7 to S-RIGHTS-12, one case each, named after
# its id. Given is the set-up, When the action, Then and As measured by the assertions. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The rows of a move, each a PASS, with -Change: key -> @(result, found, do) for the rows that are not. -Out: the six rows of flow O.
    function global:New-HVMoveRights {
        param([hashtable]$Change = @{}, [switch]$Out)
        $keys = @('Domain', 'Acted', 'Session', 'NodeAdmin', 'HyperV', 'Cluster', 'Admin')
        if ($Out) { $keys = @($keys | Where-Object { $_ -ne 'Acted' }) }
        return @(foreach ($key in $keys) {
                if ($Change.ContainsKey($key)) { New-RightsRow -Key $key -Result $Change[$key][0] -Found $Change[$key][1] -Do $Change[$key][2] }
                else { New-RightsRow -Key $key -Result 'PASS' -Found "tested for $key" }
            })
    }
    # The log of the run as a list, and the groups of the account as the log names them.
    function global:Install-HVRightsLog {
        $global:HVRightsLog = New-Object System.Collections.ArrayList
        Mock Write-DetailLog { [void]$global:HVRightsLog.Add("$Kind $Text") }
        Mock Get-DetailAccountGroups { 'CORP\Domain Users; BUILTIN\Administrators' }
    }
    # How often the changing commands of phase 5 ran in the last run.
    function global:Get-HVRightsChanges {
        return (@($global:HVInChanging | ForEach-Object { @(Get-HVMoveCalls -Name $_).Count }) | Measure-Object -Sum).Sum
    }
    $global:HVRightsOk = '^OK Your account CORP\\hvadmin has every right that a move of VMs needs and that could be tested \({0} of {0}\)\.$'
    $global:HVRightsScope = '^INFO (In the domain|On the cluster|On this server): '
}
AfterAll {
    Close-DetailLog
    foreach ($name in 'New-HVMoveRights', 'Install-HVRightsLog', 'Get-HVRightsChanges') {
        Remove-Item -Path "function:global:$name" -ErrorAction SilentlyContinue
    }
    foreach ($name in 'HVRightsLog', 'HVRightsOk', 'HVRightsScope', 'HVPathProof') {
        Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue
    }
    Restore-HVEnvironment
}

Describe 'The proof of the path and the account that made it' {
    It 'S-RIGHTS-7: the proof of the path names the account that made it, and the record keeps the name' {
        Initialize-HVMoveTest
        $record = Read-MoveRecord
        Set-MoveProof -Record $record -Cluster 'AZL-OLD' -Node 'AZL-N1' -Care 'proven' -Method 'copy'
        $record.Proof.by | Should -Be 'CORP\hvadmin'
        Save-MoveRecord -Record $record | Should -BeTrue
        (Read-MoveRecord).Proof.by | Should -Be 'CORP\hvadmin'
        $saved = @{ cluster = 'AZL-OLD'; node = 'AZL-N1'; at = '2026-12-08 09:41 UTC+01:00' }
        (ConvertTo-MoveProof -Proof $saved).by | Should -Be '' -Because 'a record of an earlier version names no account'
        foreach ($bad in @('op', 'CORP\a\b', "CORP\op`nFAIL x", "$('C' * 61)\op", 7)) {
            $saved.by = $bad
            (ConvertTo-MoveProof -Proof $saved).by | Should -Be '' -Because 'what is no account name is not read from the record'
        }
        $saved.by = 'CORP\Second Operator'
        (ConvertTo-MoveProof -Proof $saved).by | Should -Be 'CORP\Second Operator'
    }

    It 'S-RIGHTS-8: the path is a PASS only for the account that proved it: another account, or a proof that names none, is NOT KNOWN' {
        Reset-HV
        Install-HVMocks
        $at = '2026-12-08 09:41 UTC+01:00'
        $global:HVPathProof = @{ cluster = 'AZL-OLD'; node = 'AZL-N1'; at = $at; by = 'CORP\hvadmin' }
        Mock Read-MoveRecord { @{ State = 'ok'; Proof = $global:HVPathProof } }
        $row = Get-RightsPathRow
        $row.Result | Should -Be 'PASS'
        $row.Found | Should -Be "proved by the move of a test VM on $at, by this account"
        $global:HVWorld.Account = 'corp\HVADMIN'
        (Get-RightsPathRow).Result | Should -Be 'PASS' -Because 'Windows does not tell the case of an account name apart'
        $global:HVWorld.Account = 'CORP\second'
        $row = Get-RightsPathRow
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -Be "proved by the move of a test VM on $at, by CORP\hvadmin, not by this account"
        $row.Do | Should -Match 'choose phase 5 and "Prove the path"'
        $global:HVPathProof.by = ''
        $row = Get-RightsPathRow
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -Be "proved by the move of a test VM on $at, the record does not say by which account"
        $global:HVPathProof = $null
        $row = Get-RightsPathRow
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -Be 'only the move of a test VM proves it, and none is on record'
    }
}

Describe 'A move starts with the rights of the signed-in account' {
    It 'S-RIGHTS-9: from the cluster: the seven rights are read before the list; all there is one OK line, and the flow goes on' {
        $null = Initialize-HVIn
        Install-HVRightsLog
        $global:HVWorld.Rights = New-HVMoveRights
        $null = Invoke-HVIn
        @(Get-HVLineMatch ($global:HVRightsOk -f 7)).Count | Should -Be 1
        @(Get-HVLineMatch $global:HVRightsScope).Count | Should -Be 0 -Because 'the scope and the table are shown when a right is not there'
        (Test-HVInOrder @('has every right that a move of VMs needs', 'The list is read now from the cluster')) | Should -BeTrue
        Should -Invoke Get-RightsMoveRows -Times 1 -Exactly -ParameterFilter { -not $NoActing }
        @($global:HVRightsLog | Where-Object { $_ -eq 'FACT rights read for CORP\hvadmin; its groups: CORP\Domain Users; BUILTIN\Administrators' }).Count |
            Should -Be 1
        @($global:HVRightsLog | Where-Object { $_ -match "^FACT right '" }).Count | Should -Be 7
    }

    It 'S-RIGHTS-10: to the cluster: six rights, without the one that a server may act for the account; all there is one OK line' {
        Initialize-HVOut
        $global:HVWorld.Rights = New-HVMoveRights -Out
        $null = Invoke-HVOutRun
        @(Get-HVLineMatch ($global:HVRightsOk -f 6)).Count | Should -Be 1
        @(Get-HVLineMatch $global:HVRightsScope).Count | Should -Be 0
        Should -Invoke Get-RightsMoveRows -Times 1 -Exactly -ParameterFilter { $NoActing }
        Mock Get-MoveAccountBlock { throw 'the right that a server may act for the account was read' }
        Mock Get-ClusterLinkHostDomain { @{ Domain = 'corp.example'; Error = '' } }
        Mock Get-RightsNodeAdminRow { New-RightsRow -Key 'NodeAdmin' -Result 'PASS' -Found 'opens' }
        Mock Get-RightsSessionRow { New-RightsRow -Key 'Session' -Result 'PASS' -Found 'answered' }
        Mock Get-RightsHyperVRow { New-RightsRow -Key 'HyperV' -Result 'PASS' -Found 'read' }
        Mock Get-RightsClusterRow { New-RightsRow -Key 'Cluster' -Result 'PASS' -Found 'full' }
        $real = Get-Command -Name Get-RightsMoveRows -CommandType Function
        @(& $real -Link @{ Nodes = @() } -NoActing | ForEach-Object { $_.Key }) | Should -Be @('Domain', 'Session', 'NodeAdmin', 'HyperV', 'Cluster', 'Admin')
    }

    It 'S-RIGHTS-11: a right is missing: the move ends before anything is asked, with the right, its place and how it is given' {
        $do = "Have the cluster's administrator give the account full control of the cluster (Grant-ClusterAccess -Full)."
        $change = @{ Cluster = @('FAIL', "the cluster's access list gives it: none", $do) }
        $missing = "FAIL MISSING. On the cluster: Full control of the cluster. The cluster's access list gives it: none. " +
            "Needed: the account has full control in the access list of the cluster (Grant-ClusterAccess -User <account> -Full). $do"
        $null = Initialize-HVIn -NoProof
        $global:HVWorld.Rights = New-HVMoveRights -Change $change
        Invoke-HVIn | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq $missing }).Count | Should -Be 1
        @(Get-HVLineMatch $global:HVRightsScope).Count | Should -Be 7
        $end = '^FAIL The rights of your account CORP\\hvadmin are not enough for a move of VMs: 1 of 7 are missing\. Nothing was changed\. '
        @(Get-HVLineMatch $end).Count | Should -Be 1
        @(Get-HVConsoleMatch 'although the path is not proven|The list is read now from the cluster').Count | Should -Be 0
        Get-HVRightsChanges | Should -Be 0
        Initialize-HVOut
        $global:HVWorld.Rights = New-HVMoveRights -Out -Change $change
        Invoke-HVOutRun | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq $missing }).Count | Should -Be 1
        @(Get-HVLineMatch '^FAIL The rights of your account CORP\\hvadmin are not enough for a move of VMs: 1 of 6 are missing\.').Count | Should -Be 1
        Get-HVRightsChanges | Should -Be 0
    }

    It 'S-RIGHTS-12: the cluster refuses the account at phase 5: the log of the run names the groups of the account' {
        Reset-HV
        Install-HVMocks
        Install-HVRightsLog
        Mock Test-ThisIsClusterNode { $false }
        Mock Stop-AtOpenFolder { $false }
        Mock Test-HyperVMissing { $false }
        Mock Request-MoveCluster { $null }
        Mock Get-ClusterLink { @{ Error = "'azl-old' refuses the account CORP\hvadmin: it must be an administrator on the cluster nodes." } }
        Test-MovePhaseGates -Run (New-MoveRun -Cfg @{ ClusterName = 'azl-old' }) | Should -Be 1
        $said = 'FACT the cluster refused CORP\hvadmin; its groups: CORP\Domain Users; BUILTIN\Administrators'
        @($global:HVRightsLog | Where-Object { $_ -eq $said }).Count | Should -Be 1
    }
}
