# Phase 3, the scan reads a node only when WinRM (TCP 5985) answers: Get-NodeFacts, the FAIL line and the exit code of Add-ReportNode, and the
# line every 25 VMs of Get-VMRows. A closed port is said once; none of the reads of that node is tried.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-NodeFacts: the port of Windows Remote Management first' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Clear-HVRun
    }

    It 'a node whose port 5985 is closed: not reachable, not known, the error says why, no read is made' {
        $global:HVWorld.Ports['azl-n1.corp.example:5985'] = $false
        $f = Get-NodeFacts -Fqdn 'azl-n1.corp.example'
        $f.Reachable | Should -BeFalse
        $f.Known | Should -BeFalse
        $f.Error | Should -Be 'it does not answer on Windows Remote Management (TCP 5985)'
        Should -Invoke Test-TcpPort -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' -and $Port -eq 5985 }
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0
        Get-HVCallCount 'Get-VMHost' | Should -Be 0
        Get-HVCallCount 'Get-VMMigrationNetwork' | Should -Be 0
    }
    It 'a node that answers: reachable and known, and the port was asked before the first read' {
        $f = Get-NodeFacts -Fqdn 'azl-n1.corp.example'
        $f.Reachable | Should -BeTrue
        $f.Known | Should -BeTrue
        $f.Error | Should -Be ''
        $f.Os | Should -Not -BeNullOrEmpty
        Test-HVCallOrder @('Test-TcpPort', 'Get-CimInstance', 'Get-VMHost') | Should -BeTrue
    }
    It 'a node whose port answers and whose read fails: reachable, not known, the error is the first line of the failure' {
        Mock Get-VMHost { throw "access is denied`nsecond line" }
        $f = Get-NodeFacts -Fqdn 'azl-n1.corp.example'
        $f.Reachable | Should -BeTrue
        $f.Known | Should -BeFalse
        $f.Error | Should -Be 'access is denied'
    }
    It 'a port 5985 that is closed on another node does not touch this one' {
        $global:HVWorld.Ports['azl-n2.corp.example:5985'] = $false
        (Get-NodeFacts -Fqdn 'azl-n1.corp.example').Known | Should -BeTrue
    }
    It 'the port was tried before and did not answer (-Open $false): not reachable, the same reason, and the port is not tried again' {
        $f = Get-NodeFacts -Fqdn 'azl-n1.corp.example' -Open $false
        $f.Reachable | Should -BeFalse
        $f.Known | Should -BeFalse
        $f.Error | Should -Be 'it does not answer on Windows Remote Management (TCP 5985)'
        Get-HVCallCount 'Test-TcpPort' | Should -Be 0
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0
    }
    It 'the port was tried before and answered (-Open $true): the node is read, and the port is not tried again' {
        $global:HVWorld.Ports['azl-n1.corp.example:5985'] = $false
        $f = Get-NodeFacts -Fqdn 'azl-n1.corp.example' -Open $true
        $f.Reachable | Should -BeTrue
        $f.Known | Should -BeTrue
        Get-HVCallCount 'Test-TcpPort' | Should -Be 0
    }
}

Describe 'Phase 3: a node that is up for the cluster and closed for this host' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $global:HVWorld.Ports['azl-n2.corp.example:5985'] = $false
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        Clear-HVRun
        $script:Exit = Get-HVExit (Invoke-PhaseScan -Cfg $script:Cfg)
    }

    It 'a FAIL line names the node and the reason, the others are scanned, the exit code is 1' {
        $script:Exit | Should -Be 1
        $fail = '^FAIL AZL-N2 could not be scanned \(it does not answer on Windows Remote Management \(TCP 5985\)\): ' +
            'its VMs are missing from the scan\.$'
        (Get-HVLineMatch $fail).Count | Should -Be 1
        (Get-HVLineMatch '^INFO AZL-N1: 3 VM\(s\)$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO AZL-N3: 2 VM\(s\)$').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 3 is complete').Count | Should -Be 0
    }
    It 'nothing of that node is read: no CIM, no Hyper-V host, no VM, no migration network, no VM list' {
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' }
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { "$ComputerName" -eq 'azl-n2.corp.example' }
        Should -Invoke Get-VMHost -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' }
        Should -Invoke Get-VM -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' }
        Should -Invoke Get-VMMigrationNetwork -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' }
        Should -Invoke Get-VM -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' }
    }
    It 'the scan is saved with the node marked not scanned, and the error kept in it' {
        $saved = Read-HVScanJson
        $n2 = @($saved.nodes | Where-Object { $_.name -eq 'AZL-N2' })[0]
        $n2.scanned | Should -BeFalse
        $n2.error | Should -Be 'it does not answer on Windows Remote Management (TCP 5985)'
        @($saved.nodes | Where-Object { $_.scanned }).Count | Should -Be 2
    }
    It 'nothing is changed on either side' {
        @(Get-HVChangeCalls).Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
    }
}

Describe 'Get-VMRows: a line every 25 VMs while more are to come' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Many = { param($Count) $global:HVWorld.HostVMs = @(1..$Count | ForEach-Object { New-HVClusterVm -Name ('VM{0:D3}' -f $_) -Dir 'V:\Hyper-V' }) }
    }

    It '<Count> VMs: <Says>' -ForEach @(
        @{ Count = 24; Says = 'no line'; Lines = @() }
        @{ Count = 25; Says = 'no line: the last VM is the 25th, nothing is to come'; Lines = @() }
        @{ Count = 26; Says = 'one line at 25'; Lines = @('25 of 26') }
        @{ Count = 50; Says = 'one line at 25 and none at 50'; Lines = @('25 of 50') }
        @{ Count = 51; Says = 'a line at 25 and at 50'; Lines = @('25 of 51', '50 of 51') }
        @{ Count = 60; Says = 'a line at 25 and at 50'; Lines = @('25 of 60', '50 of 60') }
    ) {
        & $script:Many $Count
        Clear-HVRun
        $rows = @(Get-VMRows -Side 'host' -Label 'HV-NODE-01')
        $rows.Count | Should -Be $Count
        $said = @($global:HVLines | Where-Object { $_ -match ' VMs read \.\.\.$' })
        $said.Count | Should -Be $Lines.Count
        for ($i = 0; $i -lt $Lines.Count; $i++) { $said[$i] | Should -Be "INFO HV-NODE-01: $($Lines[$i]) VMs read ..." }
    }
}
