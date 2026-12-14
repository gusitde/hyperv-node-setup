# Phase 5 (Move VMs), the page: the title, the WARN line about Microsoft and live moves (always), the WARN lines of the run in the order of
# the design (older than the cluster, Azure Local's cloud layer, the account, a repair that was not safe), the record lines (missing,
# another computer's, readable), the state lines (the proof, the test VM, the VMs that came from the cluster) and the choice. The page
# changes nothing: no changing command, no record written. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The numbered choices of a "What would you like to do?" list, as printed.
    function script:Get-Choices { return @($global:HVConsole | ForEach-Object { if ("$_" -match '^\s+(\d)\) (.+)$') { $Matches[2] } }) }
    $script:LiveWarn = "^WARN Microsoft does not support live migration between Windows Server and Azure Local, in either direction\. " +
        "Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all\. " +
        "This wizard moves a running VM with Hyper-V's own commands only after your yes\.$"
}
AfterAll { Restore-HVEnvironment }

Describe 'The top of the page' {
    BeforeEach { Initialize-HVP5 -Proof 'proven'; $script:Before = Get-HVP5Snapshot }

    It 'the title, the four lines that say what the phase does, then the WARN line, then the record line' {
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        $text = @($global:HVConsole | ForEach-Object { "$_" })
        $text[1] | Should -Match '^-- Phase 5 - Move VMs -+$'
        $text[2] | Should -Be '  Moves VMs between the cluster and this server, with their disks: while they run where Windows moves them directly,'
        $text[3] | Should -Be '  shut down and by copy where it does not. Between two editions (Windows Server and Azure Local) every move is by copy,'
        $text[4] | Should -Be '  told by the editions, and Hyper-V is not asked; between servers of one edition Hyper-V itself is asked which.'
        $text[5] | Should -Be '  Each VM is checked, explained and asked on its own.'
        $text[6] | Should -Match '^  WARN  Microsoft does not support live migration'
        $text[7] | Should -Match '^  INFO  The record of the moves: '
    }
    It 'the WARN line about Microsoft and live moves says what Microsoft supports in each direction' {
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch $script:LiveWarn).Count | Should -Be 1
        (Get-HVLineMatch '^WARN ').Count | Should -Be 1
    }
    It 'the WARN line is there on every run of the page: also with a session that cannot ask' {
        Set-HVCanAsk $false
        $null = Invoke-HVP5
        (Get-HVLineMatch '^WARN Microsoft does not support live migration between Windows Server and Azure Local, in either direction\.').Count |
            Should -Be 1
    }
    It 'the page choice: the three flows and the way back, in this order' {
        $null = Invoke-HVP5 -Answers @('4')
        Get-Choices | Should -Be @('Prove the path: move the test VM to a cluster node and back', 'Move VMs from the cluster to this server',
            'Move VMs from this server to the cluster', 'Back to the first page')
        Get-HVP5Questions | Should -Be @('What would you like to do?')
    }
    It 'Back to the first page: nothing is changed or written, the exit code is 2 (stopped by the operator: nothing was done)' {
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $script:Before
    }
    It 'no usable answer to the choice (three times): exit 2, nothing is changed' {
        Invoke-HVP5 -Answers @('x', '9', '') | Should -Be 2
        (Get-HVLineMatch '^WARN Choose 1 to 4\.$').Count | Should -Be 3
        Get-HVP5Changes | Should -Be ''
    }
    It 'the chosen flow (<Flow>) runs once: without the proof it asks once, a no is the phase code 2, the page is not asked again' -ForEach @(
        @{ Flow = 'from the cluster'; Pick = '2' }, @{ Flow = 'to the cluster'; Pick = '3' }
    ) {
        $null = Set-HVMoveProof -NoProof
        Invoke-HVP5 -Answers @($Pick, 'n') | Should -Be 2
        (Get-HVLineMatch '^WARN The path is not proven for AZL-OLD: the test VM has not made the trip to a node and back\. ').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 0
        Get-HVP5Questions | Should -Be @('What would you like to do?', 'Move VMs although the path is not proven?')
        Get-HVP5Changes | Should -Be ''
    }
}

Describe 'The warnings of the run' {
    BeforeEach { Initialize-HVP5 -Proof 'proven' }

    It 'this server runs an older Windows than a node: one WARN line with both builds and the rule for the cluster commands' {
        $global:HVWorld.HostBuild = '20348'
        $null = Invoke-HVP5 -Answers @('4')
        $want = "^WARN This server runs Windows build 20348, older than AZL-N1 \(build 25398\)\. Microsoft warns that older cluster commands may " +
            "not manage a newer cluster\. A VM's cluster role is therefore only removed or made from here after 'Prove the path' has shown it " +
            "with the test VM\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'the same build, or a newer one, gives no such WARN line' -ForEach @(@{ Build = '25398' }, @{ Build = '26100' }) {
        $global:HVWorld.HostBuild = $Build
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN This server runs Windows build').Count | Should -Be 0
    }
    It 'the newest build is on a node that is not used: the WARN line names the usable node with the newest build, not the other' {
        $W = $global:HVWorld
        $W.HostBuild = '20348'
        $W.Nodes['azl-n2.corp.example'].Cap.Build = '26100'
        Set-HVNodeUnasked -W $W -Node 'AZL-N2' -Kind 'Down'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN This server runs Windows build 20348, older than AZL-N2').Count | Should -Be 0
        (Get-HVLineMatch '^WARN This server runs Windows build 20348, older than AZL-N1 \(build 25398\)\.').Count | Should -Be 1
    }
    It 'the newest build is on a usable node: the WARN line names that node and its build' {
        $global:HVWorld.HostBuild = '20348'
        $global:HVWorld.Nodes['azl-n2.corp.example'].Cap.Build = '26100'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN This server runs Windows build 20348, older than AZL-N2 \(build 26100\)\.').Count | Should -Be 1
    }
    It "the cloud layer on a node that is not used does not count: no WARN line" {
        $global:HVWorld.Nodes['azl-n2.corp.example'].Wssd = $true
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Down'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch "^WARN .*cloud layer").Count | Should -Be 0
    }
    It "Azure Local's cloud layer on a node: the WARN line names the nodes and says what Microsoft does not support" {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Wssd = $true
        $null = Invoke-HVP5 -Answers @('4')
        $want = "^WARN Azure Local's cloud layer \(MOC\) runs on this cluster \(the service wssdagent is on AZL-N1\)\. Microsoft does not support " +
            "moving an Azure Local VM \(one made in Azure\) out of its cluster or moving its storage: such a VM can become unmanageable from " +
            "Azure, and there is no supported way to turn a moved VM back into an Azure Local VM\. This server cannot see which VMs were made " +
            "in Azure\. VMs of AKS on this cluster may not be known by their name: check each VM before you mark it\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It "Azure Local's cloud layer that cannot be read: the WARN line says it is taken as running" {
        $global:HVWorld.Nodes['azl-n2.corp.example'].CimFails = @{ Win32_Service = 'Access is denied.' }
        $null = Invoke-HVP5 -Answers @('4')
        $want = "^WARN It could not be read whether Azure Local's cloud layer \(MOC\) runs on this cluster \(AZL-N2: Access is denied\.\): it is " +
            "taken as running\. Microsoft does not support moving an Azure Local VM"
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'no cloud layer: no such WARN line' {
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch "^WARN .*cloud layer").Count | Should -Be 0
    }
    It 'a signed-in account that cannot be delegated: an INFO line says which flows do not run with it, the page goes on' {
        Set-HVMoveAccount -W $global:HVWorld -ProtectedUsers
        $null = Invoke-HVP5 -Answers @('4')
        $want = "^INFO Your account CORP\\hvadmin is a member of the group Protected Users: Active Directory never lets a server act for it\. " +
            "'Prove the path' and 'Move VMs from the cluster to this server' need that and do not run with it; 'Move VMs from this server to " +
            "the cluster' does\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 1
    }
    It 'an account that could not be read: a WARN line with the likely cause of 0x8009030E' {
        Set-HVMoveAccount -W $global:HVWorld -FlagFails 'The directory does not answer.'
        $null = Invoke-HVP5 -Answers @('4')
        $want = '^WARN It could not be read whether your account can be delegated \(The directory does not answer\.\)\. If a move fails with ' +
            '0x8009030E, that is the likely cause\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'a repair that changed a running VM: the WARN line says the wizard repairs no cards on this cluster any more' {
        $null = Set-HVMoveProof -Care 'proven' -Repair @{ cluster = 'AZL-OLD'; node = 'AZL-N1'; at = '2026-12-08 11:00' }
        $null = Invoke-HVP5 -Answers @('4')
        $want = "^WARN On 2026-12-08 11:00, repairing Hyper-V's report for a move with AZL-N1 changed the running VM\. The wizard does not repair " +
            "cards on this cluster any more: a VM whose card needs another switch, or must be disconnected, is not moved\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'a repair noted for another cluster gives no WARN line' {
        $null = Set-HVMoveProof -Care 'proven' -Repair @{ cluster = 'OTHER-CLUSTER'; node = 'X1'; at = '2026-12-08 11:00' }
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN On .*repairing Hyper-V').Count | Should -Be 0
    }
    It 'all four apply: they come in the order older, cloud layer, account, repair, and all after the record line and before the state' {
        $W = $global:HVWorld
        $W.HostBuild = '20348'; $W.Nodes['azl-n1.corp.example'].Wssd = $true
        Set-HVMoveAccount -W $W -Sensitive
        $null = Set-HVMoveProof -Care 'proven' -Repair @{ cluster = 'AZL-OLD'; node = 'AZL-N1'; at = '2026-12-08 11:00' }
        $null = Invoke-HVP5 -Answers @('4')
        $first = @{ record = '^INFO The record of the moves'; older = '^WARN This server runs'; cloud = "^WARN Azure Local's cloud"
            account = '^INFO Your account CORP'; repair = '^WARN On 2026-12-08 11:00' }
        $order = @($global:HVLines | ForEach-Object { foreach ($k in $first.Keys) { if ($_ -match $first[$k]) { $k } } })
        $order | Should -Be @('record', 'older', 'cloud', 'account', 'repair')
    }
}

Describe 'The record on the page' {
    BeforeEach { Initialize-HVP5 }

    It 'no record yet: the INFO lines say where it will be and that it is made with the first move; the page does not write it' {
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        $path = Get-HVMoveRecordPath
        (Get-HVLineMatch ('^INFO The record of the moves: ' + [regex]::Escape($path) + '$')).Count | Should -Be 1
        (Get-HVLineMatch '^INFO It is made with the first move\. Keep it with the script: a new version needs it in its folder\.$').Count | Should -Be 1
        Test-Path -LiteralPath $path | Should -BeFalse
    }
    It 'a readable record: only the line with its place, no hint about a first move, no WARN line' {
        $null = Set-HVMoveProof -Care 'proven'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO It is made with the first move').Count | Should -Be 0
        (Get-HVLineMatch '^WARN .* was written on ').Count | Should -Be 0
    }
    It "another computer's record: a WARN line, it is not used (the path is not proven), and the file is not changed" {
        $path = Set-HVMoveProof -Care 'proven' -Computer 'OTHER-PC'
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $null = Invoke-HVP5 -Answers @('4')
        $copy = [regex]::Escape(($path -replace '\.json\z', '') + '.OTHER-PC.json')
        $warn = '^WARN ' + [regex]::Escape($path) + ' was written on OTHER-PC: it is not used\. Before the first move or change of a cluster role, ' +
            "phase 5 copies it to $copy and then writes this server's own record in its place; when that copy cannot be made, nothing is changed\.$"
        (Get-HVLineMatch $warn).Count | Should -Be 1
        (Get-HVLineMatch "^INFO The path is not proven yet for AZL-OLD: 'Prove the path' moves the test VM to a node and back\.$").Count | Should -Be 1
        [System.IO.File]::ReadAllBytes($path) | Should -Be $bytes
    }
}

Describe 'The state lines' {
    BeforeEach { Initialize-HVP5 }

    It 'the path is not proven: an INFO line says so and what "Prove the path" does' {
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 1
        (Get-HVLineMatch "^INFO The path is not proven yet for AZL-OLD: 'Prove the path' moves the test VM to a node and back\.$").Count | Should -Be 1
    }
    It 'the path is proven with <Care>: the node, the cluster, the time and what the cluster care came to' -ForEach @(
        @{ Care = 'proven'; Why = ''; Says = 'the cluster let the test VM go without stopping it, and this server gave it its role back' }
        @{ Care = 'skipped'; Why = ''; Says = "the cluster's care was not tried with the test VM" }
        @{ Care = 'failed'; Why = 'the removal of its role left it Off'; Says = "the cluster's care failed: the removal of its role left it Off" }
    ) {
        $null = Set-HVMoveProof -Care $Care -CareWhy $Why -Node 'AZL-N2' -At '2026-12-07 09:15:00'
        $null = Invoke-HVP5 -Answers @('4')
        $want = '^INFO The path is proven with AZL-N2 \(AZL-OLD\) on 2026-12-07 09:15:00; ' + [regex]::Escape($Says) + '\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVLineMatch '^INFO The path is not proven').Count | Should -Be 0
    }
    It 'a proof for another cluster does not count: the path is not proven for this one, and the other cluster is named' {
        $null = Set-HVMoveProof -Cluster 'AZL-OTHER'
        $null = Invoke-HVP5 -Answers @('4')
        $want = "^INFO The path is not proven yet for AZL-OLD \(the record proves it for AZL-OTHER, another cluster\): 'Prove the path' moves the test VM"
        (Get-HVLineMatch $want).Count | Should -Be 1
    }
    It 'the proof of a cluster is found whatever the case of its name' {
        $null = Set-HVMoveProof -Cluster 'azl-old'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO The path is proven with ').Count | Should -Be 1
    }
    It 'the test VM is on this server: an INFO line' {
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO The test VM VM01 is on this server\.$').Count | Should -Be 1
    }
    It 'the test VM is not on this server: an INFO line says it was not found' {
        $global:HVWorld.HostVMs = @()
        Set-HVMoveList -Where 'host' -List @()
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO The test VM VM01 was not found on this server\.$').Count | Should -Be 1
    }
    It 'the test VM is on a node since a proof that did not end: the INFO line names the node and the time, and no choice is locked' {
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01'
        $entry = New-HVMoveEntry -Vm $vm -Way 'test to the cluster' -Result 'moved' -From 'HV-NODE-01' -To 'AZL-N1' -At '2026-12-08 10:30'
        $null = Set-HVMoveProof -Care 'proven' -Moves @($entry)
        Move-HVP5Vm -Name 'VM01' -To 'azl-n1.corp.example'
        $null = Invoke-HVP5 -Answers @('4')
        $want = "^INFO The test VM is on AZL-N1 since 2026-12-08 10:30, a proof that did not end: 'Prove the path' brings it back\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-Choices).Count | Should -Be 4
    }
    It 'VMs on this server that the record says came from the cluster are named' {
        $web = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-WEB01'
        $came = 'C:\ClusterStorage\Volume1\APP-WEB01'
        $entry = New-HVMoveEntry -Vm $web -Way 'to this server' -Result 'moved' -From 'AZL-N1' -To 'HV-NODE-01' -FromFolder $came
        $null = Set-HVMoveProof -Care 'proven' -Moves @($entry)
        Move-HVP5Vm -Name 'APP-WEB01' -To 'host'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO On this server from the cluster \(the record says so\): APP-WEB01$').Count | Should -Be 1
    }
    It 'no VM came from the cluster: no such line' {
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO On this server from the cluster').Count | Should -Be 0
    }
    It 'the page reads and writes nothing that changes a VM or the cluster: no changing command, no record written' {
        $before = Get-HVP5Snapshot
        $null = Invoke-HVP5 -Answers @('4')
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $before
    }
}

Describe 'Select-MovePhaseFlow (its contract in the design)' {
    BeforeEach { Initialize-HVP5 -Proof 'proven'; $script:Run = New-MoveRun -Cfg (New-HVP5Cfg) }

    It 'answer <Pick> chooses flow "<Flow>" when nothing is left half done' -ForEach @(
        @{ Pick = '1'; Flow = 'T' }, @{ Pick = '2'; Flow = 'I' }, @{ Pick = '3'; Flow = 'O' }, @{ Pick = '4'; Flow = '' }
    ) {
        Set-HVAnswers @($Pick)
        $pick = Select-MovePhaseFlow -Run $script:Run
        $pick.Flow | Should -Be $Flow
        $pick.Entry | Should -BeNullOrEmpty
    }
    It 'with a VM left without the cluster care the first choice is flow F with its entry, the second is the way back' {
        $null = Open-HVP5Left
        $null = Test-MovePhaseGates -Run $script:Run
        $script:Run.Record = Read-MoveRecord
        $script:Run.Left = @(Get-MoveLeftRows -Run $script:Run)
        $script:Run.Left.Count | Should -Be 1
        $script:Run.Left[0].Offer | Should -BeTrue
        $script:Run.Left[0].Entry.vm | Should -Be 'APP-WEB01'
        Set-HVAnswers @('1')
        $pick = Select-MovePhaseFlow -Run $script:Run
        $pick.Flow | Should -Be 'F'
        $pick.Entry.vm | Should -Be 'APP-WEB01'
        Set-HVAnswers @('2')
        (Select-MovePhaseFlow -Run $script:Run).Flow | Should -Be ''
    }
    It 'no usable answer gives the way back' {
        Set-HVAnswers @('x', 'x', 'x')
        (Select-MovePhaseFlow -Run $script:Run).Flow | Should -Be ''
    }
}
