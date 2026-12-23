# Step 16 of chapter 2, task 16.3 for real: what the new server needs in Azure before it joins (S-ADD-15, S-ADD-32 to S-ADD-36). Every run is
# task 16.1, task 16.2 and then task 16.3, as the step runs them. The stand-in: Helpers/Extra.JoinAzure.ps1. No test reaches a real
# server, a real directory or Azure. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The three tasks in one run: the first cluster of the list, the first server that is no node of it yet, and then the answers of the test.
    function script:Invoke-AzureRun {
        param([string[]]$Answers = @('y'))
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVFit.Asked) { $list.Clear() }
        return (Invoke-HVEntryRun -Key 16 -Ids '16.1', '16.2', '16.3' -Answers (@('1', '1') + @($Answers)))
    }
    function script:Get-AzureRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '16.3' })[0] }
    function script:Get-AzureSaid { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AzureShown { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVFit', 'HVJoinAzure', 'HVLab'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16, task 16.3: Azure for the new server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoinAzure
        Install-HVJoinAzureMocks
    }

    # Given the new server is registered and connected, holds none of the three roles, and one of its four extensions does not come; When
    # task 16.3 runs and is answered with yes; Then three roles are given and noted one by one, the missing extension reads MISSING
    # after the wait of half an hour, and nothing is installed by hand; So that the join never starts on a server that Azure has not
    # made ready; As measured by three calls of the role stand-in, for the identity of the new server alone; three entries in
    # the record; no request that changes Azure otherwise; and the row, which reads GAPS and names the line of the extensions.
    It 'S-ADD-15: the three roles are given and noted, and an extension that does not come reads MISSING after the wait' {
        $global:HVJoinAzure.Extensions['AZN-02'].Remove('TelemetryAndDiagnostics')
        $run = Invoke-AzureRun
        $run.Exit | Should -Be 1
        (Get-AzureRow $run).Result | Should -Be 'GAPS'
        (Get-AzureRow $run).Detail | Should -Be '1 of 3 lines are OK; MISSING: E-2; NOT CHECKED: E-3'
        @($global:HVJoinAzure.Given) | Should -Be @($global:HVNodeRoles[0, 1, 2] | ForEach-Object { "$_ to the-identity on rg-azl-old" })
        $noted = @(Get-HVGiven)
        @($noted | ForEach-Object { "$($_.what)|$($_.name)|$($_.to)|$($_.id)" }) |
            Should -Be @($global:HVNodeRoles | ForEach-Object { "role|$_|the identity of AZN-02|the-identity" })
        $global:HVJoinAzure.Slept | Should -Be 1800
        $text = Get-AzureSaid
        $text | Should -Match 'WARN the extensions are not in after 30 minutes'
        $text | Should -Match 'OK E-1 the identity of AZN-02 holds all three on the resource group rg-azl-old\.'
        $text | Should -Match 'FAIL E-2 MISSING: TelemetryAndDiagnostics is not there\. Azure puts them on the server, this wizard installs none by hand\.'
        $text | Should -Match 'WARN E-3 NOT CHECKED: Azure does not list on both, the server and AZN-01: TelemetryAndDiagnostics\.'
        [regex]::Matches((Get-AzureShown), 'Give 3 role\(s\) to AZN-02 on the resource group rg-azl-old\?').Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match '\[y/N\]' }).Count | Should -Be 1
        Should -Invoke Invoke-AzRestMethod -Times 0 -Exactly
    }

    # Given a release, in which no run on real servers has shown how a server joins; When step 16 comes to task 16.3; Then the task is left out
    # with the first point that is open and the number of the others, nothing is asked, and nothing in Azure is given or waited for;
    # So that a customer is never the first to try what cannot be taken back; As measured by the row, the prompts and the calls.
    It 'S-ADD-32: a release does not offer the task before a run on real servers has shown what it rests on' {
        Set-HVLab -Release
        $run = Invoke-AzureRun
        (Get-AzureRow $run).Result | Should -Be 'SKIP'
        (Get-AzureRow $run).Detail |
            Should -Be 'this version does not offer it yet: no run on real servers has shown that a server joins a cluster that runs (and 1 more)'
        $global:HVJoinAzure.Given.Count | Should -Be 0
        $global:HVJoinAzure.Slept | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -match '\[y/N\]' }) | Should -BeNullOrEmpty
        @(Get-HVGiven) | Should -BeNullOrEmpty
    }

    # Given a server that holds the three roles already, and an extension that is listed only at the third look; When task 16.3 runs; Then it asks
    # and gives nothing, waits two looks, and the three lines read OK with the versions of both; So that the step can be chosen
    # again at any time; As measured by the lines, the wait, the calls, and a head without the mark of a change.
    It 'S-ADD-33: with every role held nothing is asked or given, and an extension that comes late is waited for' {
        $global:HVJoinAzure.Roles['the-identity'] = @($global:HVNodeRoles)
        $global:HVJoinAzure.Late = @{ EdgeRemoteSupport = 2 }
        $run = Invoke-AzureRun -Answers @()
        $run.Exit | Should -Be 0
        (Get-AzureRow $run).Detail | Should -Be '3 of 3 lines are OK'
        $global:HVJoinAzure.Given.Count | Should -Be 0
        $global:HVJoinAzure.Slept | Should -Be 120
        $text = Get-AzureSaid
        $text | Should -Match 'extensions on AZN-02: .*EdgeRemoteSupport not there yet'
        $text | Should -Match 'OK E-3 LcmController 30\.2611\.0\.1243, .+ EdgeRemoteSupport 1\.1\.61\.0, as on AZN-01\.'
        $shown = Get-AzureShown
        $shown | Should -Match 'TASK 3/3 16\.3 Azure for the new server (?!\[CHANGES)'
        $shown | Should -Match 'Now: AZN-02 holds all three roles on rg-azl-old\. The node AZN-01 holds all three\.'
        @($global:HVLines | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given a line of the tasks before is open: a drive less in the server, a storage job in the cluster, a cluster of two nodes without a storage
    # network, or a cluster of one node without one; When the step comes to task 16.3; Then it is left out and names the lines,
    # except for the last case, for task 16.4 makes that network after it; So that no change is made for a join that must not
    # happen, and a first server is no dead end; As measured by the row and the roles given.
    It 'S-ADD-34: an open line of the tasks before leaves it out: <Why>' -ForEach @(
        @{ Why = 'a drive less'; Want = 'nothing is begun for the join while a line of tasks 16.1 and 16.2 is open: N-3'
            Do = { $global:HVFit.Seen.Drives = @($global:HVFit.Seen.Drives | Select-Object -Skip 1) } }
        @{ Why = 'a storage job'; Want = 'nothing is begun for the join while a line of tasks 16.1 and 16.2 is open: C-5'
            Do = { $global:HVJoin.Storage.Jobs = 1 } }
        @{ Why = 'two nodes and no storage network'; Want = 'nothing is begun for the join while a line of tasks 16.1 and 16.2 is open: C-6'
            Do = { $global:HVJoin.Network.Intents = @($global:HVJoin.Network.Intents[0])
                $global:HVJoin.Base.Nodes += @{ Name = 'AZN-03'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1233' } } }
        @{ Why = 'one node and no storage network'; Want = ''; Do = { $global:HVJoin.Network.Intents = @($global:HVJoin.Network.Intents[0]) } }) {
        . $Do
        $row = Get-AzureRow (Invoke-AzureRun)
        if ($Want) {
            $row.Result | Should -Be 'SKIP'
            $row.Detail | Should -Be $Want
            $global:HVJoinAzure.Given.Count | Should -Be 0
            return
        }
        $row.Result | Should -Be 'OK'
        $global:HVJoinAzure.Given.Count | Should -Be 3
    }

    # Given another version on one side, an extension that failed, a node that lacks a role, or a read of Azure that fails; When task 16.3 judges the
    # server; Then the line names both versions, the state or the reason, a part that was not read is NOT CHECKED and never OK, and no
    # version is changed; So that the cluster is not asked to take a server that Azure would refuse; As measured by the lines.
    It 'S-ADD-35: a line says what differs or could not be read: <Why>' -ForEach @(
        @{ Why = 'another version'; Row = '2 of 3 lines are OK; MISSING: E-3'
            Do = { $global:HVJoinAzure.Extensions['AZN-02']['TelemetryAndDiagnostics'] = '2.0.56.0' }
            Want = 'FAIL E-3 MISSING: TelemetryAndDiagnostics is 2\.0\.56\.0, on AZN-01 2\.0\.58\.0\. Raise the older one at its machine in Azure' }
        @{ Why = 'the same version in fewer parts'; Row = '3 of 3 lines are OK'
            Do = { $global:HVJoinAzure.Extensions['AZN-02']['TelemetryAndDiagnostics'] = '2.0.58' }; Want = 'OK E-3 ' }
        @{ Why = 'an extension that failed'; Row = '2 of 3 lines are OK; MISSING: E-2'; Do = { $global:HVJoinAzure.States = @{ LcmController = 'Failed' } }
            Want = 'WARN an extension did not install .+ FAIL E-2 MISSING: LcmController reads Failed\.' }
        @{ Why = 'the extensions cannot be read'; Row = '1 of 3 lines are OK; NOT CHECKED: E-2, E-3'
            Do = { $global:HVJoinAzure.Fails = @{ Extensions = 'Azure answered 503' } }
            Want = 'WARN E-2 NOT CHECKED: it could not be read: Azure answered 503\..+ WARN E-3 NOT CHECKED: .*the extensions of AZN-02 were not read' }
        @{ Why = 'the node lacks a role'; Row = '3 of 3 lines are OK'
            Do = { $global:HVJoinAzure.Roles['the-node'] = @($global:HVNodeRoles[0, 1]) }; Want = 'OK E-1 '
            Shown = 'The node AZN-01 itself does not hold: Azure Stack HCI Connected InfraVMs\. Microsoft''s page names it' }
        @{ Why = 'the roles of the node cannot be read'; Row = '3 of 3 lines are OK'
            Do = { $global:HVJoinAzure.Fails = @{ 'Roles the-node' = 'Azure answered 403' } }; Want = 'OK E-1 '
            Shown = 'The roles of the node AZN-01 could not be read \(Azure answered 403\), so they are not compared' }) {
        . $Do
        $run = Invoke-AzureRun
        (Get-AzureRow $run).Detail | Should -Be $Row
        (Get-AzureSaid) | Should -Match $Want
        if ($Shown) { (Get-AzureShown) | Should -Match $Shown }
        Should -Invoke Invoke-AzRestMethod -Times 0 -Exactly
    }

    # Given Azure refuses one of the three roles, and the task is then tried again with r; or somebody else gives one of the roles while the question
    # stands; When the task gives the roles; Then what was given before the refusal is noted, the second try gives only what is
    # missing, and a role that is there by then is not given; So that nothing is given twice and nothing without a note; As
    # measured by the calls, in their order, and the record.
    It 'S-ADD-36: a role that Azure refuses fails the task, and the next try gives only what is missing' {
        $global:HVJoinAzure.Refused = $global:HVNodeRoles[1]
        $run = Invoke-AzureRun -Answers 'y', 'r'
        (Get-AzureRow $run).Result | Should -Be 'OK'
        (Get-AzureSaid) | Should -Match 'FAIL Task 16\.3 .+ failed: the role Key Vault Secrets User was not given: The client has no permission'
        @($global:HVJoinAzure.Given) | Should -Be @($global:HVNodeRoles | ForEach-Object { "$_ to the-identity on rg-azl-old" })
        @(Get-HVGiven).Count | Should -Be 3
        Set-HVJoinAzure
        $asked = { $Question -like 'Give 3 role*' }
        Mock Read-YesNo { $global:HVJoinAzure.Roles['the-identity'] = @($global:HVNodeRoles[0]); return $true } -ParameterFilter $asked
        $null = Invoke-AzureRun -Answers @()
        @($global:HVJoinAzure.Given) | Should -Be @($global:HVNodeRoles[1, 2] | ForEach-Object { "$_ to the-identity on rg-azl-old" })
    }
}
