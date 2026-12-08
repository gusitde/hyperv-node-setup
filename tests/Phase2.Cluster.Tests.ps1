# Phase 2 asks for the cluster (Read-PhaseLink, Request-WizardCluster, Close-LinkWithoutCluster): the question left empty,
# a settings file without a cluster, a name that does not answer (asked again, three tries, unless a file or the command
# line fixed it), and the name that worked, saved once with Save-Answer.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2 asks for the cluster' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Saved = Join-Path (Get-HVFolder) 'HyperV-Node.answers.json'
        $script:Cfg = New-HVCfgAsked
    }

    It 'the question and its why are printed, then the prompt takes the name' {
        Set-HVAnswers @('AZL-OLD')
        $read = Read-PhaseLink -Cfg $script:Cfg
        $read.Code | Should -Be 0
        $read.Link.Cluster.Name | Should -Be 'AZL-OLD'
        (Get-HVConsoleMatch '^  Azure Local cluster to link this host with').Count | Should -Be 1
        (Get-HVLineMatch '^OK Cluster AZL-OLD \(azl-old\.corp\.example\): 3 node\(s\): AZL-N1 \(Up\), AZL-N2 \(Up\), AZL-N3 \(Up\)$').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 1
    }
    It 'the question left empty: nothing to link, exit 2, no cluster is read' {
        Set-HVAnswers @('')
        $read = Read-PhaseLink -Cfg $script:Cfg
        $read.Code | Should -Be 2
        $read.Link | Should -BeNullOrEmpty
        (Get-HVLineMatch '^INFO No cluster is named: there is nothing to link\. Phase 2 is not done\.$').Count | Should -Be 1
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
    }
    It 'Invoke-PhaseLink with the question left empty ends with exit 2 and changes nothing' {
        Set-HVAnswers @('')
        Get-HVExit (Invoke-PhaseLink -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
    }
    It 'a settings file without a cluster (the name is given empty): exit 1, nothing is asked' {
        $cfg = New-HVCfg -Extra @{ ClusterName = '' }
        $read = Read-PhaseLink -Cfg $cfg
        $read.Code | Should -Be 1
        $read.Link | Should -BeNullOrEmpty
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch '^FAIL No cluster is named: there is nothing to link\. Give ClusterName in the settings file').Count | Should -Be 1
    }
    It 'a name that does not answer is asked again; the name that worked is used' {
        Set-HVAnswers @('TYPO', 'AZL-OLD')
        $read = Read-PhaseLink -Cfg $script:Cfg
        $read.Code | Should -Be 0
        $global:HVPrompts.Count | Should -Be 2
        (Get-HVLineMatch "^WARN 'TYPO' was not found in DNS or Active Directory\.").Count | Should -Be 1
        $script:Cfg.ClusterName | Should -Be 'AZL-OLD'
    }
    It 'three names that do not answer end the phase with exit 1' {
        Set-HVAnswers @('TYPO1', 'TYPO2', 'TYPO3', 'AZL-OLD')
        $read = Read-PhaseLink -Cfg $script:Cfg
        $read.Code | Should -Be 1
        $read.Link | Should -BeNullOrEmpty
        $global:HVPrompts.Count | Should -Be 3
        $global:HVAnswers.Count | Should -Be 1 -Because 'the fourth answer is never asked for'
        Test-Path -LiteralPath $script:Saved | Should -BeFalse
    }
    It 'a name fixed by a file is not asked again: one WARN, exit 1, no question' {
        $cfg = New-HVCfg -Extra @{ ClusterName = 'TYPO' }
        $read = Read-PhaseLink -Cfg $cfg
        $read.Code | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch "^WARN 'TYPO' was not found").Count | Should -Be 1
    }
}

Describe 'The name that worked is saved once' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Saved = Join-Path (Get-HVFolder) 'HyperV-Node.answers.json'
        $script:Cfg = New-HVCfgAsked
    }

    It 'after the question the name is in the saved answers, and the run counts it as given' {
        Set-HVAnswers @('AZL-OLD')
        (Read-PhaseLink -Cfg $script:Cfg).Code | Should -Be 0
        (Get-Content -LiteralPath $script:Saved -Raw | ConvertFrom-Json).ClusterName | Should -Be 'AZL-OLD'
        $script:Cfg.Given | Should -Contain 'ClusterName'
        $script:Cfg.FromSaved | Should -Contain 'ClusterName'
    }
    It 'the next run does not ask and does not save it again' {
        Set-HVAnswers @('AZL-OLD')
        $null = Read-PhaseLink -Cfg $script:Cfg
        [System.IO.File]::Delete($script:Saved)
        Clear-HVRun
        $again = Read-PhaseLink -Cfg $script:Cfg
        $again.Code | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Test-Path -LiteralPath $script:Saved | Should -BeFalse -Because 'a name that is already saved is not written again'
    }
    It 'a name from a settings file is not written to the saved answers' {
        $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        (Read-PhaseLink -Cfg $cfg).Code | Should -Be 0
        Test-Path -LiteralPath $script:Saved | Should -BeFalse
    }
    It 'a saved name that does not answer any more is asked again' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'AZL-GONE' } -Source 'saved answers x' -FromSaved @('ClusterName')
        Set-HVAnswers @('AZL-OLD')
        $read = Read-PhaseLink -Cfg $cfg
        $read.Code | Should -Be 0
        $global:HVPrompts.Count | Should -Be 1
        (Get-HVLineMatch "^WARN 'AZL-GONE' was not found").Count | Should -Be 1
    }
    It 'a cluster that answers but cannot be linked is asked for again (three tries) and is not saved' {
        $global:HVWorld.PartOfDomain = $false
        Set-HVAnswers @('AZL-OLD', 'AZL-OLD', 'AZL-OLD', 'AZL-OLD')
        $read = Read-PhaseLink -Cfg $script:Cfg
        $read.Code | Should -Be 1
        $global:HVPrompts.Count | Should -Be 3
        (Get-HVLineMatch '^FAIL The link with AZL-OLD: this host is not in a domain').Count | Should -Be 3
        Test-Path -LiteralPath $script:Saved | Should -BeFalse
    }
    It 'in a session that cannot ask a link error ends the phase at once' {
        $global:HVWorld.PartOfDomain = $false
        Set-HVCanAsk $false
        $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        (Read-PhaseLink -Cfg $cfg).Code | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD').Count | Should -Be 1
    }
}
