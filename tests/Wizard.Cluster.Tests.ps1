# Way 1, the cluster: phase 1 does not ask it any more (it was question 17 of the setup). Request-WizardCluster is the
# question of phase 2: an empty answer means no link, a name must answer and name its nodes, a name that fails is asked
# again (three tries) unless a file or the command line fixed it. The saved name and the steps of phase 2 are tested in
# Phase2.Cluster.Tests.ps1. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: the cluster question (Request-WizardCluster)' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfgAsked
        $script:Saved = Join-Path (Get-HVFolder) 'HyperV-Node.answers.json'
    }

    It 'an empty answer means no link: no Find-Cluster call, ClusterName empty, the question and its why are shown' {
        Set-HVAnswers @('')
        Request-WizardCluster -Cfg $script:Cfg | Should -Be 0
        $script:Cfg.ClusterName | Should -BeExactly ''
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
        (Get-HVConsoleMatch '^  Azure Local cluster to link this host with').Count | Should -Be 1
        (Get-HVConsoleMatch '^  The name as Failover Cluster Manager shows it\.').Count | Should -Be 1
        Test-Path -LiteralPath $script:Saved | Should -BeFalse -Because 'the question alone saves nothing; phase 2 saves a name that worked'
    }
    It 'a name that Find-Cluster finds: the OK line names the cluster and its nodes' {
        Set-HVAnswers @('AZL-OLD')
        Request-WizardCluster -Cfg $script:Cfg | Should -Be 0
        $script:Cfg.ClusterName | Should -Be 'AZL-OLD'
        $ok = '^OK Cluster AZL-OLD \(azl-old\.corp\.example\): 3 node\(s\): AZL-N1 \(Up\), AZL-N2 \(Up\), AZL-N3 \(Up\)$'
        (Get-HVLineMatch $ok).Count | Should -Be 1
    }
    It 'a name that fails: WARN and asked again, the second name is accepted' {
        Set-HVAnswers @('NOPE', 'AZL-OLD')
        Request-WizardCluster -Cfg $script:Cfg | Should -Be 0
        $script:Cfg.ClusterName | Should -Be 'AZL-OLD'
        (Get-HVLineMatch "^WARN 'NOPE' was not found in DNS or Active Directory\.").Count | Should -Be 1
        Get-HVCallCount 'Find-Cluster' | Should -Be 2
    }
    It 'three names that fail in a row: exit code 1' {
        Set-HVAnswers @('N1', 'N2', 'N3')
        Request-WizardCluster -Cfg $script:Cfg | Should -Be 1
        Get-HVCallCount 'Find-Cluster' | Should -Be 3
    }
    It 'a name from the saved answers that fails is asked again (it was not typed now)' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'OLDNAME' } -Source 'saved answers x' -FromSaved @('ClusterName')
        Set-HVAnswers @('AZL-OLD')
        Request-WizardCluster -Cfg $cfg | Should -Be 0
        $cfg.ClusterName | Should -Be 'AZL-OLD'
    }
    It 'a name from the command line that fails gives exit code 1 at once, nothing asked' {
        $cfg = New-HVCfg -Extra @{ ClusterName = 'OLDNAME' }
        Request-WizardCluster -Cfg $cfg | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVCallCount 'Find-Cluster' | Should -Be 1
    }
    It 'a name given and found: no question about it' {
        $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        Request-WizardCluster -Cfg $cfg | Should -Be 0
        (Get-HVConsoleMatch 'Azure Local cluster').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'an address typed as the name is refused with the reason and asked again' {
        Set-HVAnswers @('10.10.50.5', 'AZL-OLD')
        Request-WizardCluster -Cfg $script:Cfg | Should -Be 0
        $script:Cfg.ClusterName | Should -Be 'AZL-OLD'
        (Get-HVConsoleMatch 'not an address: Windows signs in to the cluster by name only').Count | Should -BeGreaterThan 0
        Get-HVCallCount 'Find-Cluster' | Should -Be 1 -Because 'the address never reaches the cluster read'
    }
}

Describe 'Wizard: phase 1 on a blank host ends its questions with the restart question, never the cluster' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
    }

    It 'the last question is RestartIfNeeded; the cluster is not asked and no Find-Cluster call is made' {
        $iso = New-HVIso -Dir $TestDrive
        $cfg = New-HVCfgAsked -Extra @{ IsoPath = $iso; SwitchName = 'ExtSwitch' } -Source 'questions'
        $cfg.Given = @($cfg.Given | Where-Object { $_ -ne 'RestartIfNeeded' -and $_ -ne 'ClusterName' })
        Enable-HVMarking @('1', 'Enter') -NoStorage
        Set-HVAnswers @('n', '')
        $ports = @(Get-PortPlan)
        $null = Invoke-Wizard -Cfg $cfg -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -Running $false -Ports $ports
        $restart = @(Get-HVConsoleMatch '^  Restart Windows by itself')
        $restart.Count | Should -Be 1
        (Get-HVConsoleMatch 'Azure Local cluster to link').Count | Should -Be 0
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
        $cfg.RestartIfNeeded | Should -BeFalse
    }
}
