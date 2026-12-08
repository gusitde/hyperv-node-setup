# Windows restarts only after a yes for the restart. A role that waits for its restart (InstallPending, installed earlier) and another
# step still to do: the typed yes is asked after the steps; y, Enter or no never restart. A pass that installed the role itself
# restarts without a further question (the yes to step 1.4 covered it). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Phase 1: the restart for a role that was installed earlier needs the typed yes' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraReview
        Set-HVStorage -Kind 'volume'
        $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'Fixed'; Size = 7TB; SizeRemaining = 7TB; FileSystem = 'NTFS'
            FileSystemLabel = 'HyperV-Data' }
        $global:HVWorld.LetterDisk['V'] = 1
        $global:HVWorld.FeatureState = 'InstallPending'
        $global:HVWorld.Hypervisor = $false
        Set-HVDefaultAnswer 'y'
        $script:Iso = New-HVIso -Dir (Get-HVFolder)
        $script:Run = { Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; RestartIfNeeded = $true })) }
    }

    It 'the role is pending and the firewall is still to do: the answer "<Answer>" to the restart question does not restart Windows' -ForEach @(
        @{ Answer = 'y' }, @{ Answer = '' }, @{ Answer = 'no' }, @{ Answer = 'ja' }
    ) {
        $global:HVTypedYesAnswer = $Answer
        & $script:Run | Should -Be 10
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVLineMatch 'Windows restarts in 15 seconds').Count | Should -Be 0
    }
    It 'the question for the restart is asked after the steps, once, and the steps themselves were made' {
        $global:HVTypedYesAnswer = 'y'
        & $script:Run | Should -Be 10
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
        (Get-HVConsoleMatch '^  Restart Windows now\?').Count | Should -Be 1
        Get-HVCallCount 'New-NetFirewallRule' | Should -BeGreaterThan 0
        $totals = @(0..($global:HVConsole.Count - 1) | Where-Object { $global:HVConsole[$_] -match 'totals: ' })[0]
        $ask = @(0..($global:HVConsole.Count - 1) | Where-Object { $global:HVConsole[$_] -match '^  Restart Windows now\?' })[0]
        $ask | Should -BeGreaterThan $totals
    }
    It 'the typed yes restarts Windows once, and the exit code is 10' {
        $global:HVTypedYesAnswer = 'yes'
        & $script:Run | Should -Be 10
        Get-HVCallCount 'Restart-Computer' | Should -Be 1
        (Get-HVLineMatch '^WARN Windows restarts in 15 seconds for Hyper-V').Count | Should -Be 1
    }
    It 'without RestartIfNeeded no question is asked and nothing restarts, whatever is answered' {
        $global:HVTypedYesAnswer = 'yes'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; RestartIfNeeded = $false }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 10
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVConsoleMatch '^  Restart Windows now\?').Count | Should -Be 0
    }
    It 'nothing else to do: the restart is asked for with the typed yes, and "n" does not restart' {
        $global:HVWorld.FwRules = @{}
        foreach ($r in $script:FirewallRules) { $global:HVWorld.FwRules[$r.Name] = [pscustomobject]@{ Name = $r.Name; Enabled = 'True' } }
        $global:HVTypedYesAnswer = 'n'
        & $script:Run | Should -Be 10
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
    }
}

Describe 'Phase 1: a pass that installed the role itself restarts without a further question' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraReview
        Set-HVStorage -Kind 'volume'
        $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'Fixed'; Size = 7TB; SizeRemaining = 7TB; FileSystem = 'NTFS'
            FileSystemLabel = 'HyperV-Data' }
        $global:HVWorld.LetterDisk['V'] = 1
        Set-HVDefaultAnswer 'y'
        $script:Iso = New-HVIso -Dir (Get-HVFolder)
    }

    It 'the yes to step 1.4 covers the restart: one Restart-Computer, exit 10, no typed question' {
        $global:HVTypedYesAnswer = 'no'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; RestartIfNeeded = $true }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 10
        Get-HVCallCount 'Install-WindowsFeature' | Should -BeGreaterThan 0
        Get-HVCallCount 'Restart-Computer' | Should -Be 1
        (Get-HVConsoleMatch '^  Restart Windows now\?').Count | Should -Be 0
        (Get-HVLineMatch '^WARN Windows restarts in 15 seconds for Hyper-V').Count | Should -Be 1
    }
}
