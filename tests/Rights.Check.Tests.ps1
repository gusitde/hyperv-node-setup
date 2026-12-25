# "Check the rights" (S-RIGHTS-01 to S-RIGHTS-06, S-RIGHTS-15, S-RIGHTS-16): one row per right for every step, with one of three results.
# PASS only when the right was tested and is there; a right that could not be tested is NOT KNOWN and never counts
# as there. It only reads. The entry of the first page is the letter R. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The mocks of this file. HVRights holds what the stand-ins answer: Block (Get-MoveAccountBlock), Shares (the nodes
    # whose administrators' share does not open), Tools, Access (the rows of the cluster's access list; $null = it
    # cannot be read) and Proof (the proof in the record of the moves).
    function script:Install-RightsMocks {
        $global:HVRights = @{ Block = @{ Why = ''; Unread = '' }; Closed = @(); Tools = $false; Access = @(); Proof = $null }
        Mock Get-MoveAccountBlock { $global:HVRights.Block }
        Mock Test-NodeAdminShare { -not ($global:HVRights.Closed -contains (Get-HVShortName -Name $Fqdn)) }
        Mock Test-ClusterTools { [bool]$global:HVRights.Tools }
        Mock Get-ClusterAccessRows { if ($null -eq $global:HVRights.Access) { throw 'no access' }; @($global:HVRights.Access) }
        Mock Get-RightsRowSid { "$($Row.Sid)" }
        Mock Get-MoveTokenSids { @('S-1-5-21-11-22-33-513', 'S-1-5-21-11-22-33-1104', 'S-1-5-32-544') }
        Mock Read-MoveRecord { @{ State = $(if ($global:HVRights.Proof) { 'ok' } else { 'none' }); Proof = $global:HVRights.Proof; Moves = @() } }
    }
    function script:New-AccessRow {
        param([string]$Sid, [string]$Rights = 'Full', [string]$Type = 'Allow')
        return [pscustomobject]@{ Sid = $Sid; IdentityReference = "name of $Sid"; AccessControlType = $Type; ClusterRights = $Rights }
    }
    function script:Get-Row { param([object[]]$Rows, [string]$Key) return @($Rows | Where-Object { $_.Key -eq $Key })[0] }
    function script:Get-Cfg { return (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) }
    $script:Keys = @('Write', 'Grant', 'Versions', 'Os', 'Admin', 'Domain', 'Acted', 'Session', 'NodeAdmin', 'HyperV', 'Cluster', 'Path')
    $script:Other = 'Have a domain administrator at the console for step 2: task 2.2a asks for the account there. ' +
        'Or let a domain administrator run the commands that step 2 saves.'
    $script:NodeGroup = "Have the cluster's administrator put the account into the Administrators group of each node."
    $script:ByGroup = "the cluster's access list gives full control to the Administrators group of its nodes, " +
        'and the account is not shown to be in that group on every node'
}
AfterAll { $global:HVRights = $null; Restore-HVEnvironment }

Describe 'Check the rights: the rows' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-RightsMocks
        Add-HVCluster -W $global:HVWorld
    }

    It 'S-RIGHTS-01: every right has its row in every run, in the order of the table, with the steps that need it' {
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        @($rows | ForEach-Object { $_.Key }) | Should -Be $script:Keys
        @($rows | ForEach-Object { $_.Phase }) | Should -Be @('2', '2', 'all', 'all', 'all', '2 to 5', '5', '2 to 5', '2 to 5', '3 to 5', '5', '5')
        @($rows | Where-Object { $_.Result -notin 'PASS', 'FAIL', 'NOT KNOWN' }).Count | Should -Be 0
    }
    It 'S-RIGHTS-01: with everything there and proved, every row is a PASS and the exit code is 0' {
        $global:HVRights.Tools = $true
        $global:HVRights.Access = @(New-AccessRow -Sid 'S-1-5-32-544')
        $global:HVRights.Proof = @{ at = '2026-12-09 10:55'; by = 'CORP\hvadmin'; cluster = 'AZL-OLD' }
        Invoke-CheckRights -Cfg (Get-Cfg) | Should -Be 0
        (Get-HVLineMatch '^OK Every row was tested and is a PASS: 12 of 12\.$').Count | Should -Be 1
        (Get-HVLineMatch '^(FAIL|WARN) ').Count | Should -Be 0
        $global:HVRights.Proof.cluster = 'AZL-NEXT'
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Path'
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -Match 'with the cluster AZL-NEXT, not with AZL-OLD$'
    }
    It 'S-RIGHTS-02: on day 0 the cluster commands and the proof of the path are not there: NOT KNOWN, never PASS, exit code 1' {
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        (Get-Row $rows 'Cluster').Result | Should -Be 'NOT KNOWN'
        (Get-Row $rows 'Cluster').Found | Should -Be 'the cluster commands are not on this server yet'
        (Get-Row $rows 'Path').Result | Should -Be 'NOT KNOWN'
        @($rows | Where-Object { $_.Result -eq 'PASS' }).Count | Should -Be 10
        Clear-HVRun
        Invoke-CheckRights -Cfg (Get-Cfg) | Should -Be 1
        $count = '^WARN 10 of 12 rows are a PASS\. FAIL: 0\. Could not be tested: 2\. A row that could not be tested is not counted as a PASS\.$'
        (Get-HVLineMatch $count).Count | Should -Be 1
    }
    It 'S-RIGHTS-02: Hyper-V is not on this server yet: what it reads on the nodes is NOT KNOWN' {
        Mock Get-HyperVRoleState { 'Available' }
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'HyperV'
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Do | Should -Be 'Step 1 brings them: check the rights again after it.'
    }
    It 'S-RIGHTS-02: no cluster is named: this server is still tested, and nothing on the cluster''s side counts as there' {
        $global:HVCanAsk = $false
        $rows = @(Get-RightsRows -Cfg (New-HVCfg))
        (Get-Row $rows 'Admin').Result | Should -Be 'PASS'
        (Get-Row $rows 'Domain').Result | Should -Be 'PASS'
        foreach ($key in 'Write', 'Grant', 'Versions', 'Session', 'NodeAdmin', 'HyperV', 'Cluster') {
            (Get-Row $rows $key).Result | Should -Be 'NOT KNOWN'
            (Get-Row $rows $key).Found | Should -Be 'no cluster is named yet'
        }
    }
    It 'S-RIGHTS-02: a local account is signed in: that is a FAIL, and every other right is NOT KNOWN' {
        $global:HVWorld.Account = "$env:COMPUTERNAME\localadmin"
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        (Get-Row $rows 'Domain').Result | Should -Be 'FAIL'
        @($rows | Where-Object { $_.Key -notin 'Os', 'Admin', 'Domain' } | ForEach-Object { $_.Result } | Select-Object -Unique) | Should -Be @('NOT KNOWN')
        $rows.Count | Should -Be 12
    }
    It 'S-RIGHTS-03: Active Directory does not let the account change some computer accounts: FAIL, they are named' {
        $global:HVWorld.NoWrite = @{ '' = @('AZL-N1', 'AZL-N3') }
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Write'
        $row.Result | Should -Be 'FAIL'
        $row.Found | Should -Be 'Active Directory does not let it change: AZL-N1, AZL-N3'
        $row.Do | Should -Be $script:Other
    }
    It 'S-RIGHTS-03: what it may write could not be read: NOT KNOWN' {
        $global:HVWorld.NoWrite = @{ '' = 'unread' }
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Write').Result | Should -Be 'NOT KNOWN'
    }
    It 'S-RIGHTS-03: the right to set delegation is a PASS only for an administrator of the domain; <Admin> gives NOT KNOWN' -ForEach @(
        @{ Admin = 'no'; Found = "not a member of the domain's Administrators, Domain Admins or Enterprise Admins; *" }
        @{ Admin = 'unknown'; Found = 'its groups could not be read from Active Directory; *' }
    ) {
        $global:HVWorld.WriterAdmin = $Admin
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Grant'
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -BeLike $Found
        $row.Do | Should -Be $script:Other
    }
    It 'S-RIGHTS-03: nothing is left to write: step 2 needs no right in Active Directory any more' {
        Set-HVDefaultAnswer 'yes'
        Invoke-HVLinkRun | Should -Be 0
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $global:HVWorld.WriterAdmin = 'no'
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        (Get-Row $rows 'Write').Result | Should -Be 'PASS'
        (Get-Row $rows 'Grant').Result | Should -Be 'PASS'
        (Get-Row $rows 'Grant').Found | Should -Be 'nothing is left to write: the delegation is set both ways'
    }
    It 'S-RIGHTS-03: the account that a server may not act for: <Label>' -ForEach @(
        @{ Label = 'marked sensitive'; Block = @{ Why = "is marked 'sensitive and cannot be delegated'"; Unread = '' }; Result = 'FAIL' }
        @{ Label = 'not read'; Block = @{ Why = ''; Unread = 'the directory does not answer' }; Result = 'NOT KNOWN' }
    ) {
        $global:HVRights.Block = $Block
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Acted').Result | Should -Be $Result
    }
    It 'S-RIGHTS-03: the administrators'' share of a node does not open: FAIL for that node; the cluster row follows it and names the node group' {
        $global:HVRights.Closed = @('AZL-N2')
        $global:HVRights.Tools = $true
        $global:HVRights.Access = @(New-AccessRow -Sid 'S-1-5-32-544')
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        (Get-Row $rows 'NodeAdmin').Result | Should -Be 'FAIL'
        (Get-Row $rows 'NodeAdmin').Found | Should -Be "the administrators' share of AZL-N2 does not open"
        (Get-Row $rows 'Cluster').Result | Should -Be 'FAIL'
        (Get-Row $rows 'Cluster').Found | Should -Be $script:ByGroup
        (Get-Row $rows 'Cluster').Do | Should -Be $script:NodeGroup
    }
    It 'S-RIGHTS-03: the cluster''s access list: <Label>' -ForEach @(
        @{ Label = 'full control by a group of the account'; Rows = @(, @('S-1-5-21-11-22-33-1104', 'Full', 'Allow')); Result = 'PASS' }
        @{ Label = 'read only'; Rows = @(, @('S-1-5-21-11-22-33-1104', 'Read', 'Allow')); Result = 'FAIL' }
        @{ Label = 'a row that denies wins'; Rows = @(@('S-1-5-32-544', 'Full', 'Allow'), @('S-1-5-21-11-22-33-513', 'Full', 'Deny')); Result = 'FAIL' }
        @{ Label = 'rows for other accounts only'; Rows = @(, @('S-1-5-21-11-22-33-9999', 'Full', 'Allow')); Result = 'FAIL' }
    ) {
        $global:HVRights.Tools = $true
        $global:HVRights.Access = @($Rows | ForEach-Object { New-AccessRow -Sid $_[0] -Rights $_[1] -Type $_[2] })
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Cluster').Result | Should -Be $Result
    }
    It 'S-RIGHTS-03: the cluster''s access list cannot be read: NOT KNOWN' {
        $global:HVRights.Tools = $true
        $global:HVRights.Access = $null
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Cluster').Result | Should -Be 'NOT KNOWN'
    }
    It 'S-RIGHTS-15: a node does not answer: the cluster row follows the row of the nodes'' administrators, and names the node group' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind Refused
        $global:HVRights.Tools = $true
        $global:HVRights.Access = @(New-AccessRow -Sid 'S-1-5-32-544')
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        (Get-Row $rows 'NodeAdmin').Result | Should -Be 'NOT KNOWN'
        $row = Get-Row $rows 'Cluster'
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -Be $script:ByGroup
        $row.Do | Should -Be $script:NodeGroup
        $global:HVRights.Access = @((New-AccessRow -Sid 'S-1-5-32-544'), (New-AccessRow -Sid 'S-1-5-21-11-22-33-1104'))
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Cluster').Result | Should -Be 'PASS' -Because 'a name of the account itself needs no node group'
    }
    It 'S-RIGHTS-16: a node was not read and the others run another edition: the two rights of step 2 are NOT KNOWN, never a FAIL' {
        Set-HVTwoEditions -W $global:HVWorld
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind Port
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        $why = 'VMs move by copy between this server and the nodes that were read (two editions of Windows), so it is not needed for them; ' +
            'not read: AZL-N2'
        foreach ($key in 'Write', 'Grant') {
            (Get-Row $rows $key).Result | Should -Be 'NOT KNOWN'
            (Get-Row $rows $key).Found | Should -Be $why
            (Get-Row $rows $key).Do | Should -Be 'Validate again when every node answers.'
        }
        $null = Write-RightsRows -Rows $rows
        @(Get-HVLineMatch '^WARN Does the signed-in account have the rights in the domain that step 2 needs\? NOT KNOWN\.$').Count | Should -Be 1
    }
    It 'S-RIGHTS-04: every row that is not a PASS says what to do, and has its line under the table' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $global:HVWorld.WriterAdmin = 'no'
        $rows = @(Get-RightsRows -Cfg (Get-Cfg))
        @($rows | Where-Object { $_.Result -ne 'PASS' -and -not $_.Do }).Count | Should -Be 0
        Clear-HVRun
        Invoke-CheckRights -Cfg (Get-Cfg) | Should -Be 1
        $fail = '^FAIL May write the delegation settings of the computer accounts \(step 2\): FAIL\. Active Directory does not let it '
        (Get-HVLineMatch $fail).Count | Should -Be 1
        (Get-HVLineMatch '^WARN Holds the right to set delegation \(step 2\): NOT KNOWN\. Not a member of ').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Full control of the cluster \(step 5\): NOT KNOWN\. ').Count | Should -Be 1
    }
    It 'S-RIGHTS-05: the run says as which account and when it checked, and that nothing was changed' {
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        (Get-HVLineMatch '^INFO Checked as CORP\\hvadmin at .+\. Nothing was changed\.$').Count | Should -Be 1
    }
    It 'S-RIGHTS-06: it only reads: nothing is written to Active Directory, no ticket is thrown away, no file is saved' {
        $before = @(Get-ChildItem -LiteralPath (Get-HVFolder) -File | ForEach-Object { $_.Name })
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-ChildItem -LiteralPath (Get-HVFolder) -File | ForEach-Object { $_.Name }) | Should -Be $before
    }
}

Describe 'Check the rights: the helper R of the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Invoke-CheckRights { Add-HVCall 'Invoke-CheckRights'; 0 }
    }

    It 'the letter <Answer> chooses it, and the steps keep their numbers' -ForEach @(@{ Answer = 'R' }, @{ Answer = 'r' }) {
        Set-HVAnswers @($Answer)
        $entry = Read-FirstPageChoice -Cfg (New-HVCfg)
        $entry.Action | Should -Be 'rights'
        Invoke-FirstPageEntry -Entry $entry -Cfg (New-HVCfg) | Should -Be 0
        Get-HVCallCount 'Invoke-CheckRights' | Should -Be 1
        $line = '     R) Day 0: validate this server and this account before anything else (it only reads)'
        @($global:HVConsole | Where-Object { $_ -ceq $line }).Count | Should -Be 1
        @($global:HVConsole | Where-Object { $_ -match '^     X\) Exit$' }).Count | Should -Be 1
        @(Get-FirstPageEntries -State @{}).Count | Should -Be 18
    }
    It 'an answer that is neither a number of the list nor a letter is asked again, and the letters are named' {
        Set-HVAnswers @('q', 'R')
        (Read-FirstPageChoice -Cfg (New-HVCfg)).Action | Should -Be 'rights'
        (Get-HVLineMatch '^WARN Choose 1 to 18, or R, D, T, P, F, S, L, U, I, C or X\.$').Count | Should -Be 1
    }
    It 'a list without a letter is as it was: only its numbers are taken' {
        Set-HVAnswers @('R', '2')
        Read-Choice -Question 'Which?' -Options 'one', 'two', 'three' | Should -Be 1
        (Get-HVLineMatch '^WARN Choose 1 to 3\.$').Count | Should -Be 1
    }
}
