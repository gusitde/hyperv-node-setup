# The Hyper-V role (step 1.4): the state of the role, what the step says in each state (Get-SetupRoleText), and the install
# (Install-HyperVRole). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Role: Get-HyperVRoleState' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
    }

    It 'the role is installed and the hypervisor is there: Running' {
        Get-HyperVRoleState | Should -Be 'Running'
    }
    It 'the feature waits for a restart (InstallPending): RestartPending' {
        $global:HVWorld.FeatureState = 'InstallPending'
        Get-HyperVRoleState | Should -Be 'RestartPending'
    }
    It 'the feature is installed but the hypervisor does not run yet: RestartPending' {
        $global:HVWorld.Hypervisor = $false
        Get-HyperVRoleState | Should -Be 'RestartPending'
    }
    It 'the feature shows Installed and a hypervisor runs, but the service of the role is not there yet: RestartPending' {
        $global:HVWorld.RoleNotStarted = $true
        Get-HyperVRoleState | Should -Be 'RestartPending'
    }
    It 'the same when the PowerShell commands of Hyper-V are not there yet either: RestartPending, not NoModule' {
        $global:HVWorld.RoleNotStarted = $true
        Hide-HVCommand 'Get-VMHost'
        Get-HyperVRoleState | Should -Be 'RestartPending'
    }
    It 'the services of the server cannot be read: nothing is taken from them, the role counts as before (Running)' {
        $global:HVWorld.RoleNotStarted = $true
        $global:HVWorld.ServicesThrow = 'Access denied'
        Get-HyperVRoleState | Should -Be 'Running'
    }
    It 'the feature is not installed: Available' {
        $global:HVWorld.FeatureState = 'Available'
        Get-HyperVRoleState | Should -Be 'Available'
    }
    It 'the role runs but a PowerShell command of Hyper-V is missing: NoModule' {
        Set-HVNoModule
        Get-HyperVRoleState | Should -Be 'NoModule'
    }
    It 'a Windows without Server Manager: NoServerManager' {
        Hide-HVCommand 'Get-WindowsFeature'
        Get-HyperVRoleState | Should -Be 'NoServerManager'
    }
}

Describe 'Role: what step 1.4 says in each state' {
    It 'Get-SetupRoleText "<Role>": changes "<Changes>", command "<Command>", the sentence starts "<What>"' -ForEach @(
        @{ Role = 'Available'; Changes = 'server'; Command = 'Install-WindowsFeature Hyper-V -IncludeManagementTools'
            What = 'installs the Hyper-V role' }
        @{ Role = 'NoModule'; Changes = 'server'; Command = 'Install-WindowsFeature Hyper-V-PowerShell'
            What = 'adds the PowerShell commands of Hyper-V' }
        @{ Role = 'RestartPending'; Changes = ''; Command = ''; What = 'the Hyper-V role is installed, but Windows has not restarted' }
    ) {
        $t = Get-SetupRoleText -Role $Role
        $t.Changes | Should -BeExactly $Changes
        $t.Command | Should -BeExactly $Command
        $t.What | Should -BeLike "$What*"
        $t.Why | Should -Not -BeNullOrEmpty
    }
    It 'only a role to install carries the mark WINDOWS MUST RESTART, and says that the phase ends after the step' {
        (Get-SetupRoleText -Role 'Available').Marks | Should -Be @('WINDOWS MUST RESTART')
        (Get-SetupRoleText -Role 'Available').What | Should -Match 'The phase ends after this step: Windows must restart\.$'
        (Get-SetupRoleText -Role 'NoModule').Marks | Should -BeNullOrEmpty
        (Get-SetupRoleText -Role 'NoModule').Why | Should -Match 'No restart is needed for them\.$'
        (Get-SetupRoleText -Role 'RestartPending').Marks | Should -BeNullOrEmpty
    }
    It 'the step for a role that waits for the restart changes nothing and is not asked: the phase ends there with exit 10' {
        Reset-HV -Kind 'ended'
        $global:HVWorld.Hypervisor = $false
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $state = New-SetupState
        $state.Role = 'RestartPending'
        $step = New-SetupStepRole -Cfg (New-HVCfg) -State $state
        $step.Needed | Should -BeTrue
        $step.Changes | Should -BeExactly ''
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' })) | Should -Be 10
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'a role that runs is not needed; the head adds the restart line for a role to install and not for the commands' {
        $state = New-SetupState
        $cfg = New-HVCfg -Extra @{ RestartIfNeeded = $true }
        $state.Role = 'Running'
        (New-SetupStepRole -Cfg $cfg -State $state).Needed | Should -BeFalse
        $state.Role = 'Available'
        $line = 'Windows then RESTARTS by itself 15 seconds after the results table, as the setting RestartIfNeeded says.'
        @((New-SetupStepRole -Cfg $cfg -State $state).What) | Should -Contain $line
        $state.Role = 'NoModule'
        @((New-SetupStepRole -Cfg $cfg -State $state).What).Count | Should -Be 1
    }
}

Describe 'Role: Install-HyperVRole' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraDisks
    }

    It 'a role to install is installed with its management tools, and a restart is needed' {
        Install-HyperVRole -State 'Available' | Should -BeTrue
        Should -Invoke Install-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -contains 'Hyper-V' -and $IncludeManagementTools }
    }
    It 'when Windows says that no restart is needed the answer is no restart' {
        $global:HVWorld.RestartNeeded = 'No'
        Install-HyperVRole -State 'Available' | Should -BeFalse
    }
    It 'only the commands are installed in the state NoModule, by their own feature, and never a restart' {
        Install-HyperVRole -State 'NoModule' | Should -BeFalse
        Should -Invoke Install-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -eq 'Hyper-V-PowerShell' }
    }
    It 'an install that does not succeed throws' {
        Mock Install-WindowsFeature { [pscustomobject]@{ Success = $false; RestartNeeded = 'No' } }
        { Install-HyperVRole -State 'Available' } | Should -Throw '*did not succeed*'
    }
}
