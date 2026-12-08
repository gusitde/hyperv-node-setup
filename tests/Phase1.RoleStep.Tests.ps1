# Step 1.4 (the Hyper-V role): what its head says about the restart, by the state of the role and the setting RestartIfNeeded. A role that
# is still to install: with RestartIfNeeded the text promises the restart by itself after the results table; without it, no such promise.
# A role installed earlier that waits for its restart: the text says that the restart is asked after the table and only the typed yes
# restarts, and it never promises a restart by itself.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Step 1.4: the words about the restart' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Own = 'Windows then RESTARTS by itself 15 seconds after the results table, as the setting RestartIfNeeded says\.$'
        $script:Asked = 'After the results table you are asked whether Windows restarts now: only the typed word yes restarts it\.$'
        $script:Head = {
            param([string]$Role, [bool]$Restart)
            Clear-HVRun
            $step = New-SetupStepRole -Cfg (New-HVCfg -Extra @{ RestartIfNeeded = $Restart }) -State @{ Role = $Role }
            Write-StepHead -Step $step -Number 1 -Total 1
        }
    }

    It 'a role to install, RestartIfNeeded on: the text ends with the restart by itself 15 seconds after the table' {
        & $script:Head 'Available' $true
        (Get-HVConsoleMatch '^  STEP 1/1  1\.4  Hyper-V role  \[CHANGES THIS SERVER\]  \[WINDOWS MUST RESTART\]$').Count | Should -Be 1
        (Get-HVConsoleMatch $script:Own).Count | Should -Be 1
        (Get-HVConsoleMatch 'typed word yes').Count | Should -Be 0
    }
    It 'a role to install, RestartIfNeeded off: no promise of a restart by itself and no question about it' {
        & $script:Head 'Available' $false
        (Get-HVConsoleMatch 'installs the Hyper-V role with its management tools\. The phase ends after this step: Windows must restart\.$').Count |
            Should -Be 1
        (Get-HVConsoleMatch 'RESTARTS by itself').Count | Should -Be 0
        (Get-HVConsoleMatch 'typed word yes').Count | Should -Be 0
    }
    It 'a role waiting for its restart, RestartIfNeeded on: the text says it is asked and only the typed yes restarts' {
        & $script:Head 'RestartPending' $true
        (Get-HVConsoleMatch 'the Hyper-V role is installed, but Windows has not restarted since: the phase ends here until it has\.$').Count |
            Should -Be 1
        (Get-HVConsoleMatch $script:Asked).Count | Should -Be 1
        (Get-HVConsoleMatch 'RESTARTS by itself').Count | Should -Be 0
    }
    It 'a role waiting for its restart, RestartIfNeeded off: the head says nothing about a restart question' {
        & $script:Head 'RestartPending' $false
        (Get-HVConsoleMatch 'typed word yes').Count | Should -Be 0
        (Get-HVConsoleMatch 'RESTARTS by itself').Count | Should -Be 0
    }
    It 'a role that runs needs no step 1.4' {
        (New-SetupStepRole -Cfg (New-HVCfg -Extra @{ RestartIfNeeded = $true }) -State @{ Role = 'Running' }).Needed | Should -BeFalse
    }
}

Describe 'Step 1.4 in a whole phase 1 run' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Set-HVStorage -Kind 'volume'
        $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'Fixed'; Size = 7TB; SizeRemaining = 7TB; FileSystem = 'NTFS'
            FileSystemLabel = 'HyperV-Data' }
        $global:HVWorld.LetterDisk['V'] = 1
        Set-HVDefaultAnswer 'y'
        $script:Iso = New-HVIso -Dir (Get-HVFolder)
    }

    It 'on a blank host with RestartIfNeeded the console shows the promise of the restart by itself, once' {
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; RestartIfNeeded = $true })
        (Get-HVConsoleMatch 'Windows then RESTARTS by itself 15 seconds after the results table').Count | Should -Be 1
    }
    It 'with the role waiting for its restart the console shows the question text, not the promise' {
        $global:HVWorld.FeatureState = 'InstallPending'
        $global:HVWorld.Hypervisor = $false
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; RestartIfNeeded = $true })
        (Get-HVConsoleMatch 'only the typed word yes restarts it\.$').Count | Should -Be 1
        (Get-HVConsoleMatch 'RESTARTS by itself').Count | Should -Be 0
    }
}
