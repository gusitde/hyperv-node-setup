# A session that cannot ask (PowerShell started with -NonInteractive, no console): the questions of phase 1 that run out of answers
# end the phase with exit 1, no answers are saved and the first page gets no note. The real Read-Answer never reaches Read-Host in
# such a session; -Phase 3 leaves out the transfer test, -Phase 2 without a cluster name ends with 1, a settings file without
# ClusterName is not asked. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Taken before any mock, as Console.Asking.Tests.ps1 does it.
    $script:RealReadAnswer = (Get-Command -Name Read-Answer -CommandType Function).ScriptBlock
}
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'A session that stops being able to ask during the questions of phase 1' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVStorage -Kind 'volume'
        $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'Fixed'; Size = 7TB; SizeRemaining = 7TB; FileSystem = 'NTFS'
            FileSystemLabel = 'HyperV-Data' }
        $global:HVWorld.LetterDisk['V'] = 1
        $script:Bound = @{ Phase = 1; SwitchName = 'ExtSwitch'; NetAdapterName = @('1'); IsoPath = (New-HVIso -Dir (Get-HVFolder)) }
    }

    It 'the first question cannot be shown: exit 1, no answers file, no note for the first page, no change' {
        # What the catch branch of the real Read-Answer does: the counter goes to 40, the answer is empty.
        Mock Read-Answer { Add-HVCall 'Read-Answer'; [void]$global:HVPrompts.Add($Prompt); Set-HVEmptyAnswers 40; '' }
        Get-HVExit (Invoke-HyperVNode -Bound $script:Bound) | Should -Be 1
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
        (Read-PhaseState)['1'] | Should -BeNullOrEmpty
        Get-PhaseStateText -State (Read-PhaseState) -Phase 1 | Should -Be 'not run yet'
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^OK Phase 1 is complete').Count | Should -Be 0
    }
    It 'the phase says that the questions were not answered to the end and what to do, and the dry run is not shown as a result' {
        Mock Read-Answer { Add-HVCall 'Read-Answer'; Set-HVEmptyAnswers 40; '' }
        $null = Invoke-HyperVNode -Bound $script:Bound
        $line = '^FAIL The questions were not answered to the end: this session cannot ask\. Nothing was changed\. ' +
            'Start the wizard at the console of the server, or give the settings in a file \(-ConfigFile\)\.$'
        (Get-HVLineMatch $line).Count | Should -Be 1
        (Get-HVLineMatch '^INFO Cancelled').Count | Should -Be 0
        (Get-HVLineMatch '^INFO DRY RUN').Count | Should -Be 0
    }
    It 'the 40th empty answer falls inside the questions: the same, nothing is saved' {
        Set-HVEmptyAnswers 38
        Get-HVExit (Invoke-HyperVNode -Bound $script:Bound) | Should -Be 1
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
        (Read-PhaseState)['1'] | Should -BeNullOrEmpty
    }
    It 'a session that can ask to the end saves its answers, and the phase is noted' {
        Get-HVExit (Invoke-HyperVNode -Bound $script:Bound) | Should -Be 2
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeTrue
        (Read-PhaseState)['1'].code | Should -Be 2
    }
}

Describe 'Invoke-Phase notes a phase only when it could ask to the end' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Invoke-PhaseSetup { Set-HVCanAsk $false; 0 }
        Mock Invoke-PhaseLink { Set-HVCanAsk $false; 0 }
        Mock Invoke-PhaseScan { Set-HVCanAsk $false; 0 }
        Mock Invoke-PhaseReport { 0 }
        $script:Cfg = @{ Source = 'a test' }
    }

    It 'phase <Number> stops being able to ask on the way: no note' -ForEach @(@{ Number = 1 }, @{ Number = 2 }) {
        Invoke-Phase -Number $Number -Cfg $script:Cfg | Should -Be 0
        (Read-PhaseState).Count | Should -Be 0
    }
    It 'phase 3 reads and does its work whatever the session: it is noted' {
        Invoke-Phase -Number 3 -Cfg $script:Cfg | Should -Be 0
        (Read-PhaseState)['3'].code | Should -Be 0
    }
    It 'phase 1 that could ask from the start to the end is noted' {
        Mock Invoke-PhaseSetup { 0 }
        Invoke-Phase -Number 1 -Cfg $script:Cfg | Should -Be 0
        (Read-PhaseState)['1'].code | Should -Be 0
    }
}

Describe 'The real Read-Answer in a session that cannot ask' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Read-Host { Add-HVCall 'Read-Host'; 'typed' }
    }

    It 'gives an empty answer and does not call Read-Host' {
        Set-HVCanAsk $false
        (& $script:RealReadAnswer '  > [y/N]') | Should -BeExactly ''
        Get-HVCallCount 'Read-Host' | Should -Be 0
    }
    It 'after the fortieth empty answer it does not call Read-Host either' {
        Set-HVEmptyAnswers 40
        (& $script:RealReadAnswer '  >') | Should -BeExactly ''
        Get-HVCallCount 'Read-Host' | Should -Be 0
    }
    It 'in a session that can ask it does call Read-Host and gives its answer' {
        (& $script:RealReadAnswer '  >') | Should -Be 'typed'
        Get-HVCallCount 'Read-Host' | Should -Be 1
    }
}

Describe '-Phase 3 and -Phase 2 in a session that cannot ask' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVScanFacts -W $global:HVWorld
        Set-HVCanAsk $false
    }

    It '-Phase 3: no question, the transfer test is left out with its reason, the scan is saved, exit 0' {
        $bound = @{ Phase = 3; ClusterName = 'AZL-OLD'; SwitchName = 'ExtSwitch' }
        Get-HVExit (Invoke-HyperVNode -Bound $bound) | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @($global:HVPrompts).Count | Should -Be 0
        $line = '^INFO 3\.4 Transfer test: not done, this session cannot ask, and the test writes files only after a yes\. ' +
            'Nothing was changed by this step\.$'
        (Get-HVLineMatch $line).Count | Should -Be 1
        Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') | Should -BeTrue
    }
    It '-Phase 2 without a cluster name: FAIL "No cluster is named", exit 1, no question' {
        Get-HVExit (Invoke-HyperVNode -Bound @{ Phase = 2; SwitchName = 'ExtSwitch' }) | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch '^FAIL No cluster is named: there is nothing to link\.').Count | Should -Be 1
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'phase 2 with a saved cluster name: the dry run, exit 0, no question, no change' {
        $cfg = New-HVCfgAsked -Extra @{ ClusterName = 'AZL-OLD' } -FromSaved @('ClusterName')
        $cfg.Given = @('ClusterName')
        Get-HVExit (Invoke-PhaseLink -Cfg $cfg) | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch '^TODO 2\.3 Account HV-NODE-01').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Phase 2 from a settings file that names no cluster is not asked' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
    }

    It 'a session that can ask, the settings come from a file: no question, FAIL, exit 1' {
        $cfg = New-HVCfg
        $cfg.Source = 'file settings.json'
        Get-HVExit (Invoke-PhaseLink -Cfg $cfg) | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch '^FAIL No cluster is named: there is nothing to link\.').Count | Should -Be 1
    }
    It 'at the console (questions) an empty answer is "no cluster": the question is asked, exit 2' {
        Set-HVAnswers @('')
        Get-HVExit (Invoke-PhaseLink -Cfg (New-HVCfgAsked)) | Should -Be 2
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        (Get-HVLineMatch '^INFO No cluster is named: there is nothing to link\. Phase 2 is not done\.$').Count | Should -Be 1
    }
}
