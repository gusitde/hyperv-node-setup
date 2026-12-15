# Phase 5 (Move VMs), the gates of Invoke-PhaseMove, one by one in the order of the design: this server is a cluster node, the folder of
# the wizard is open to others, Hyper-V does not run, no cluster is named, the link has an error, no node is usable; then the record
# that cannot be read. Each is a FAIL line, exit 1, no changing command, no question, and the record file stays as it was. The rules of a
# usable node (the INFO line of each node that is not) and a session that cannot ask are here too. Fictional names only.

BeforeDiscovery { $script:GateCases = @(1..6 | ForEach-Object { @{ N = $_ } }) }
BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Breaks gate $From and every gate after it, so that the first FAIL line shows which gate comes first. Returns the settings to use.
    function script:Break-Gates {
        param([int]$From)
        $W = $global:HVWorld
        $extra = @{}
        if ($From -le 1) { $W.ClusterService = 'Running' }
        if ($From -le 2) { $W.OpenWriters = @('BUILTIN\Users may write to the folder itself') }
        if ($From -le 3) { $W.FeatureState = 'Available' }
        if ($From -le 4) { $extra.ClusterName = '' }
        if ($From -le 5) { $W.ClusterResult.Error = "'AZL-OLD' was not found in DNS." }
        if ($From -le 6) { foreach ($row in @($W.ClusterResult.Nodes)) { Set-HVNodeUnasked -W $W -Node "$($row.Name)" -Kind 'Down' } }
        return $extra
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The gates of phase 5, in the order of the design' {
    BeforeEach { Initialize-HVP5; $script:Before = Get-HVP5Snapshot }

    It 'gate <N>: one FAIL line, exit 1, no changing command, no question, nothing written' -ForEach $script:GateCases {
        $extra = Break-Gates -From $N
        Invoke-HVP5 -Extra $extra | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
        (Get-HVLineMatch (Get-HVP5GatePattern -N $N)).Count | Should -Be 1
        Get-HVP5Changes | Should -Be ''
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVP5Snapshot | Should -Be $script:Before
    }
    It 'the WARN line about Microsoft and live moves comes first, before any gate can fail' {
        $extra = Break-Gates -From 1
        $null = Invoke-HVP5 -Extra $extra
        (Get-HVLineMatch '^WARN Microsoft does not support live migration').Count | Should -Be 1
        $global:HVLines[0] | Should -Match '^WARN Microsoft does not support live migration'
        $global:HVLines[1] | Should -Match '^FAIL This server is a node'
    }
    It 'an earlier gate hides the later ones: with gates <N> and after broken, only gate <N> is reported' -ForEach @(
        @{ N = 2 }, @{ N = 3 }, @{ N = 4 }, @{ N = 5 }
    ) {
        $null = Invoke-HVP5 -Extra (Break-Gates -From $N)
        $found = @(1..6 | Where-Object { (Get-HVLineMatch (Get-HVP5GatePattern -N $_)).Count -gt 0 })
        $found | Should -Be @($N)
    }
    It 'the cluster that the link names is read only after the three gates of this server (no cluster call before them)' {
        $null = Invoke-HVP5 -Extra (Break-Gates -From 3)
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
    }
    It 'with every gate passed the phase goes on: no FAIL line, the page is shown' {
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 0
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 1
    }
}

Describe 'The record that cannot be read' {
    BeforeEach { Initialize-HVP5 -Proof 'proven' }

    It 'a record that is <Kind>: FAIL that names the file, exit 1, the file is not touched, nothing is changed or asked' -ForEach @(
        @{ Kind = 'cut off'; Text = '{ "_computer": "HV-NODE-01", "proof": { "cluster": "AZL-OLD", ' }
        @{ Kind = 'no JSON'; Text = 'this is not a record' }
        @{ Kind = 'empty'; Text = '' }
    ) {
        $path = Set-HVMoveRecord -Text $Text
        $bytes = [System.IO.File]::ReadAllBytes($path)
        Invoke-HVP5 -Answers @('1') | Should -Be 1
        $fail = @(Get-HVLineMatch '^FAIL ')
        $fail.Count | Should -Be 1
        $fail[0] | Should -Match ('^FAIL The record of the moves ' + [regex]::Escape($path) + ' cannot be read \(')
        $fail[0] | Should -Match 'It is never taken for an empty record and never written over: put .+\.bak in its place, or move the broken file away'
        $fail[0] | Should -Match 'then start phase 5 again\.$'
        [System.IO.File]::ReadAllBytes($path) | Should -Be $bytes
        Test-Path -LiteralPath "$path.tmp" | Should -BeFalse
        Test-Path -LiteralPath "$path.bak" | Should -BeFalse
        Get-HVP5Changes | Should -Be ''
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 0
    }
    It 'a record that is there and cannot be opened (no permission): the same FAIL, exit 1' -Skip:$IsWindows {
        $path = Get-HVMoveRecordPath
        Set-HVMoveRecordBlock -Part 'read'
        Invoke-HVP5 | Should -Be 1
        (Get-HVLineMatch ('^FAIL The record of the moves ' + [regex]::Escape($path) + ' cannot be read')).Count | Should -Be 1
        Set-HVMoveRecordBlock -Part 'none'
        Get-HVP5Changes | Should -Be ''
    }
    It 'a broken record stops the phase before the cluster commands are offered (C.1 is not asked, nothing is installed)' {
        $global:HVWorld.ClusterTools = $false
        $null = Set-HVMoveRecord -Text '{ cut'
        Invoke-HVP5 | Should -Be 1
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
        (Get-HVConsoleMatch 'C\.1').Count | Should -Be 0
    }
    It 'a broken record does not hide a gate before it: with no cluster named the FAIL is the one of the gate' {
        $null = Set-HVMoveRecord -Text '{ cut'
        Invoke-HVP5 -Extra @{ ClusterName = '' } | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL No cluster is named').Count | Should -Be 1
    }
}

Describe 'The nodes that phase 5 uses' {
    # The list of the nodes is shown here by the proof of earlier versions, which chooses a destination among them: every flow takes
    # its nodes from the same list. (The proof of this version reads the rights of the account on every node first: Rights.Scope.)
    BeforeEach { Initialize-HVP5 -Proof 'proven'; Install-HVOldProof }

    It 'a node that <Name> is not used: an INFO line with the reason, never asked, never a destination, the phase goes on' -ForEach @(
        @{ Name = 'the cluster shows as Down'; Why = 'the cluster shows it as Down'
            Break = { param($W) Set-HVNodeUnasked -W $W -Node 'AZL-N2' -Kind 'Down' } }
        @{ Name = 'does not confirm it is a node'; Why = 'it did not confirm that it is a node of the cluster \('
            Break = { param($W) Set-HVNodeSays -W $W -Node 'AZL-N2' -Refuses } }
        @{ Name = 'lacks the delegation to this host'; Why = 'constrained delegation from AZL-N2 to this host is missing \(phase 2\)\.'
            Break = { param($W) $W.AD['AZL-N2'].Targets = @() } }
        @{ Name = 'lacks the delegation from this host'; Why = 'constrained delegation from this host to AZL-N2 is missing \(phase 2\)\.'
            Break = { param($W) $W.AD['HV-NODE-01'].Targets = @($W.AD['HV-NODE-01'].Targets | Where-Object { "$_" -notmatch 'azl-n2' }) } }
        @{ Name = 'has live migration off'; Why = 'live migration is off there\.'
            Break = { param($W) $W.Nodes['azl-n2.corp.example'].Host.VirtualMachineMigrationEnabled = $false } }
        @{ Name = 'cannot be read'; Why = 'its settings could not be read \(RPC server unavailable\)\.'
            Break = { param($W) $W.Nodes['azl-n2.corp.example'].CimThrow = 'RPC server unavailable' } }
        @{ Name = 'signs in with CredSSP'
            Why = 'it signs in to live migration with CredSSP, not with Kerberos: a move that is started here cannot sign in there\.'
            Break = { param($W) $W.Nodes['azl-n2.corp.example'].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP' } }
        @{ Name = 'names no sign-in method'
            Why = 'it signs in to live migration with no method that it names, not with Kerberos: a move that is started here cannot sign in there\.'
            Break = { param($W) $W.Nodes['azl-n2.corp.example'].Host.VirtualMachineMigrationAuthenticationType = '' } }
    ) {
        & $Break $global:HVWorld
        Invoke-HVP5 -Answers @('1', '1', '1', 'n') | Should -Be 2
        (Get-HVLineMatch ('^INFO AZL-N2 is not used by phase 5: ' + $Why)).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 0
        (Get-HVConsoleMatch '^\s+1\) AZL-N1 \(azl-n1\.corp\.example\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^\s+2\) AZL-N3 \(azl-n3\.corp\.example\)$').Count | Should -Be 1
        (Get-HVConsoleMatch 'AZL-N2 \(azl-n2').Count | Should -Be 0
        Should -Invoke Get-VM -Times 0 -Exactly -ParameterFilter { "$ComputerName" -like 'azl-n2*' }
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { "$ComputerName" -like 'azl-n2*' -and "$ClassName" -eq 'Win32_Service' }
        Get-HVP5Changes | Should -Be ''
    }
    It 'a node whose TCP 6600 and 445 do not answer is a source for flow I and no destination for the proof' {
        $global:HVWorld.Ports['azl-n1.corp.example:6600'] = $false
        $global:HVWorld.Ports['azl-n1.corp.example:445'] = $false
        Invoke-HVP5 -Answers @('1', '1', '1', 'n') | Should -Be 2
        $off = '^INFO AZL-N1 is not offered as the destination: it does not answer on TCP 6600 and 445 from this server: ' +
            'it cannot take a VM from here\.$'
        (Get-HVLineMatch $off).Count | Should -Be 1
        (Get-HVConsoleMatch 'AZL-N1 \(azl-n1').Count | Should -Be 0
        (Get-HVLineMatch '^INFO AZL-N1 is not used').Count | Should -Be 0
        Clear-HVRun
        Invoke-HVP5 -Answers @('2') -Keys @('Esc') | Should -Be 2
        (Get-HVConsoleMatch '(?m)^APP-SQL01 +AZL-N1 +Running').Count | Should -Be 1
        (Get-HVConsoleMatch '(?m)^APP-WEB01 +AZL-N1 +Running').Count | Should -Be 1
    }
    It 'a node that is not used leaves its VMs out of flow I (the list is read from usable nodes only)' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Down'
        Invoke-HVP5 -Answers @('2') -Keys @('Esc') | Should -Be 2
        (Get-HVConsoleMatch '(?m)^APP-SQL01 +AZL-N1').Count | Should -Be 1
        (Get-HVConsoleMatch 'APP-DB02').Count | Should -Be 0
    }
}

Describe 'A session that cannot ask' {
    BeforeEach { Initialize-HVP5 -Proof 'proven'; Set-HVCanAsk $false; $script:Before = Get-HVP5Snapshot }

    It 'shows the page, says that nothing is moved, ends with 0: no question, no changing command, nothing written' {
        Invoke-HVP5 | Should -Be 0
        $said = '^INFO This session cannot ask: nothing is moved\. Start Setup-HyperVNode\.ps1 at the console of the server and choose phase 5\.$'
        (Get-HVLineMatch $said).Count | Should -Be 1
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 1
        $global:HVLines[-1] | Should -Match $said
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $script:Before
        (Get-HVConsoleMatch 'What would you like to do\?').Count | Should -Be 0
    }
    It 'with no record yet the run does not make one' {
        Remove-Item -LiteralPath (Get-HVMoveRecordPath)
        Invoke-HVP5 | Should -Be 0
        Test-Path -LiteralPath (Get-HVMoveRecordPath) | Should -BeFalse
    }
    It 'the gates still stop it: a cluster node ends with the FAIL line and 1, not with the INFO line' {
        $global:HVWorld.ClusterService = 'Running'
        Invoke-HVP5 | Should -Be 1
        (Get-HVLineMatch (Get-HVP5GatePattern -N 1)).Count | Should -Be 1
        (Get-HVLineMatch '^INFO This session cannot ask').Count | Should -Be 0
    }
    It 'a record that cannot be read ends with 1 and the FAIL line' {
        $null = Set-HVMoveRecord -Text '{ cut'
        Invoke-HVP5 | Should -Be 1
        (Get-HVLineMatch '^FAIL The record of the moves ').Count | Should -Be 1
    }
}

Describe 'The functions of the gates (their contract in the design)' {
    BeforeEach { Initialize-HVP5 -Proof 'proven'; $script:Run = New-MoveRun -Cfg (New-HVP5Cfg) }

    It 'Test-MovePhaseGates returns nothing when every gate passes and fills the run: the cluster, its commands name, this server, the nodes' {
        Test-MovePhaseGates -Run $script:Run | Should -BeNullOrEmpty
        $script:Run.Cluster | Should -Be 'AZL-OLD'
        $script:Run.ClusterAddress | Should -Be 'azl-old.corp.example'
        $script:Run.HostFqdn | Should -Be 'hv-node-01.corp.example'
        @($script:Run.Nodes | ForEach-Object { $_.Name }) | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3')
        @($script:Run.Others).Count | Should -Be 0
    }
    It 'Test-MovePhaseGates returns 1 when a gate fails, and writes its FAIL line' {
        $null = Break-Gates -From 5
        Test-MovePhaseGates -Run $script:Run | Should -Be 1
        (Get-HVLineMatch (Get-HVP5GatePattern -N 5)).Count | Should -Be 1
    }
    It 'Invoke-ClusterToolsFlow returns nothing when the commands are there, 2 after a no, 0 for a session that cannot ask' {
        Invoke-ClusterToolsFlow -Run $script:Run | Should -BeNullOrEmpty
        $global:HVWorld.ClusterTools = $false
        Set-HVAnswers @('n')
        Invoke-ClusterToolsFlow -Run $script:Run | Should -Be 2
        Set-HVCanAsk $false
        Invoke-ClusterToolsFlow -Run $script:Run | Should -Be 0
    }
}
