# After "Have the questions asked again" (Settings entry, Reset-AnswersGiven) the cluster question of
# phase 2 shows the saved name in [brackets], and Enter KEEPS it: the link is read for that cluster, and phase 3 scans it afterwards.
# A name that does not answer is asked again, without brackets. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Request-WizardCluster after the questions are asked again' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Saved = @('ClusterName', 'SwitchName')
    }

    It 'the saved name is shown in [brackets], and Enter keeps it: the cluster is read, no "no cluster"' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'AZL-OLD' } -FromSaved $script:Saved
        $cfg.Given = $script:Saved
        Reset-AnswersGiven -Cfg $cfg
        Set-HVAnswers @('')
        Request-WizardCluster -Cfg $cfg | Should -Be 0
        $global:HVPrompts[0].Trim() | Should -Be '> [AZL-OLD]'
        $cfg.ClusterName | Should -Be 'AZL-OLD'
        Should -Invoke Find-Cluster -Times 1 -Exactly -ParameterFilter { $Name -eq 'AZL-OLD' }
        (Get-HVLineMatch '^OK Cluster AZL-OLD \(azl-old\.corp\.example\): 3 node\(s\)').Count | Should -Be 1
    }
    It 'a typed name replaces the saved one' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'OLDNAME' } -FromSaved $script:Saved
        Reset-AnswersGiven -Cfg $cfg
        Set-HVAnswers @('AZL-N1')
        Request-WizardCluster -Cfg $cfg | Should -Be 0
        $global:HVPrompts[0].Trim() | Should -Be '> [OLDNAME]'
        $cfg.ClusterName | Should -Be 'AZL-N1'
    }
    It 'a saved name that does not answer: Enter keeps it for the first try, then it is asked again WITHOUT brackets' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'OLDNAME' } -FromSaved $script:Saved
        Reset-AnswersGiven -Cfg $cfg
        Set-HVAnswers @('', 'AZL-OLD')
        Request-WizardCluster -Cfg $cfg | Should -Be 0
        $global:HVPrompts[0].Trim() | Should -Be '> [OLDNAME]'
        $global:HVPrompts[1] | Should -Not -Match '\['
        (Get-HVLineMatch "^WARN 'OLDNAME' was not found in DNS or Active Directory\.").Count | Should -Be 1
        $cfg.ClusterName | Should -Be 'AZL-OLD'
    }
    It 'nothing saved: the question has no brackets, and Enter means no cluster' {
        $cfg = New-HVCfgAsked
        Set-HVAnswers @('')
        Request-WizardCluster -Cfg $cfg | Should -Be 0
        $global:HVPrompts[0] | Should -Not -Match '\['
        $cfg.ClusterName | Should -BeExactly ''
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
    }
}

Describe 'Phase 2 and phase 3 after "Have the questions asked again"' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVLinkDone -W $global:HVWorld
        Set-HVScanFacts -W $global:HVWorld
        $script:Keys = @('ClusterName', 'SwitchName', 'NetAdapterName', 'VMName')
    }

    It 'Enter at the cluster question: phase 2 goes on to its go question (n), the cluster name stays in the settings' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'AZL-OLD' } -FromSaved $script:Keys
        Reset-AnswersGiven -Cfg $cfg
        Set-HVAnswers @('', 'n')
        Get-HVExit (Invoke-PhaseLink -Cfg $cfg) | Should -Be 2
        (Get-HVLineMatch '^INFO No cluster is named').Count | Should -Be 0
        $cfg.ClusterName | Should -Be 'AZL-OLD'
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'the first page: Settings, y, then phase 2 with Enter, then phase 3: the scan reads the cluster' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'AZL-OLD' } -FromSaved $script:Keys
        $cfg.Given = $script:Keys
        Set-HVAnswers @('9', 'y', '', '2', '', 'n', '', '3', 'n', '', '10')
        Get-HVExit (Invoke-FirstPage -Cfg $cfg) | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
        $global:HVPrompts -contains '  > [AZL-OLD]' | Should -BeTrue
        (Get-HVLineMatch '^INFO No cluster is named').Count | Should -Be 0
        (Get-HVLineMatch 'Reads this host only').Count | Should -Be 0
        (Get-HVLineMatch '^OK checked: AZL-OLD: 3 of 3 node\(s\) scanned').Count | Should -Be 1
        $cfg.ClusterName | Should -Be 'AZL-OLD'
    }
}
