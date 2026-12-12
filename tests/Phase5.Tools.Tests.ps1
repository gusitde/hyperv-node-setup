# Phase 5 (Move VMs), step C.1: the cluster commands (the Windows feature RSAT-Clustering-PowerShell) on a server that lacks them.
# Yes installs the feature and the phase goes on to its page; no ends the phase with 2; a restart that Windows wants, a feature that
# fails, a command that is still not found afterwards, or a result that says "not done" end it with 3; a session that cannot ask changes
# nothing and ends with 0. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Missing = '^INFO The cluster commands \(the Windows feature RSAT-Clustering-PowerShell\) are not on this server\.$'
    $script:Said = '^INFO This session cannot ask: nothing is moved\. Start Setup-HyperVNode\.ps1 at the console of the server and choose phase 5\.$'
    $script:Ask = 'Install the cluster commands on this server?'
    function script:Get-ConsoleIndex {
        param([string]$Pattern)
        for ($i = 0; $i -lt $global:HVConsole.Count; $i++) { if ("$($global:HVConsole[$i])" -match $Pattern) { return $i } }
        return -1
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step C.1: the cluster commands on this server' {
    BeforeEach {
        Initialize-HVP5 -Proof 'proven'
        $global:HVWorld.ClusterTools = $false
        $script:Before = Get-HVP5Snapshot
    }

    It 'the page says the commands are missing and shows the step: what, why, the command, the question' {
        $null = Invoke-HVP5 -Answers @('n')
        (Get-HVLineMatch $script:Missing).Count | Should -Be 1
        (Get-HVConsoleMatch '^\s+STEP 1/1\s+C\.1\s+Cluster commands\s+\[CHANGES THIS SERVER\]$').Count | Should -Be 1
        (Get-HVConsoleMatch ('What: installs the Windows feature RSAT-Clustering-PowerShell on this server: the PowerShell commands for a failover ' +
            'cluster\. Nothing else comes with it: no cluster service, no restart, and this server does not become a node\.$')).Count | Should -Be 1
        (Get-HVConsoleMatch 'Why:\s+phase 5 reads the cluster role of a VM with these commands and, after your yes, takes a VM out of').Count |
            Should -Be 1
        (Get-HVConsoleMatch 'inside a remote session on a node they are refused\.$').Count | Should -Be 1
        (Get-HVConsoleMatch '^\s+Command: Install-WindowsFeature -Name RSAT-Clustering-PowerShell$').Count | Should -Be 1
        Get-HVP5Questions | Should -Be @($script:Ask)
    }
    It 'yes: the feature is installed once, by name, nothing else changes, and the phase goes on to its page' {
        Invoke-HVP5 -Answers @('y', '4') | Should -Be 2
        Get-HVP5Changes | Should -Be 'Install-WindowsFeature=1'
        (Get-HVMoveCalls -Name 'Install-WindowsFeature')[0].Args.Name | Should -Be 'RSAT-Clustering-PowerShell'
        $global:HVWorld.ClusterTools | Should -BeTrue
        (Get-HVConsoleMatch '^\s+OK\s+checked: the cluster commands are on this server, and they load in this PowerShell window$').Count |
            Should -Be 1
        (Get-HVConsoleMatch '^  C\.1 +Cluster commands +OK +\d\d:\d\d').Count | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Ask, 'What would you like to do?')
        Get-HVP5Snapshot | Should -Be $script:Before
    }
    It 'yes: C.1 comes before the warnings and the state of the page, and after the record line' {
        $global:HVWorld.HostBuild = '20348'
        $null = Invoke-HVP5 -Answers @('y', '4')
        $at = @{ record = (Get-ConsoleIndex -Pattern '^\s+INFO\s+The record of the moves'); c1 = (Get-ConsoleIndex -Pattern 'STEP 1/1\s+C\.1')
            older = (Get-ConsoleIndex -Pattern '^\s+WARN\s+This server runs Windows build'); state = (Get-ConsoleIndex -Pattern '^==== STATE') }
        $at.record | Should -BeGreaterThan -1
        $at.c1 | Should -BeGreaterThan $at.record
        $at.older | Should -BeGreaterThan $at.c1
        $at.state | Should -BeGreaterThan $at.older
    }
    It 'a word that is no yes or no is refused and asked again, the feature is installed once' {
        Invoke-HVP5 -Answers @('maybe', 'y', '4') | Should -Be 2
        (Get-HVLineMatch '^WARN Answer y or n\.$').Count | Should -Be 1
        Get-HVP5Changes | Should -Be 'Install-WindowsFeature=1'
    }
    It 'no: exit 2, nothing is installed, the page is not shown, nothing is written' {
        Invoke-HVP5 -Answers @('n') | Should -Be 2
        Get-HVP5Changes | Should -Be ''
        $global:HVWorld.ClusterTools | Should -BeFalse
        (Get-HVLineMatch '^INFO C\.1 Cluster commands: not done, by your answer\. Nothing was changed by this step\.$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  C\.1 +Cluster commands +STOP').Count | Should -Be 1
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Ask)
        Get-HVP5Snapshot | Should -Be $script:Before
    }
    It 'three answers that are no yes: the same as a no' {
        Invoke-HVP5 -Answers @('x', 'x', 'x') | Should -Be 2
        Get-HVP5Changes | Should -Be ''
        $global:HVWorld.ClusterTools | Should -BeFalse
    }
    It 'Windows asks for a restart: the step fails with the words of the restart, exit 3, no page, no restart is done' {
        $global:HVWorld.ClusterToolsRestart = 'Yes'
        Invoke-HVP5 -Answers @('y') | Should -Be 3
        $fail = '^FAIL Step C\.1 Cluster commands failed: the step ran, but its result is not there: Windows asks for a restart after the ' +
            'feature: restart this server, then choose phase 5 again$'
        (Get-HVLineMatch $fail).Count | Should -Be 1
        Get-HVP5Changes | Should -Be 'Install-WindowsFeature=1'
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Ask)
    }
    It 'the feature fails: the FAIL line holds the error, exit 3, no page' {
        $global:HVWorld.ClusterToolsFail = 'The feature could not be installed (0x800f0954)'
        Invoke-HVP5 -Answers @('y') | Should -Be 3
        (Get-HVLineMatch '^FAIL Step C\.1 Cluster commands failed: The feature could not be installed \(0x800f0954\)$').Count | Should -Be 1
        $global:HVWorld.ClusterTools | Should -BeFalse
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 0
    }
    It 'Windows says the feature was not installed: exit 3' {
        Mock Set-HVMoveClusterTools { [pscustomobject]@{ Success = $false; RestartNeeded = 'No' } }
        Invoke-HVP5 -Answers @('y') | Should -Be 3
        (Get-HVLineMatch '^FAIL Step C\.1 Cluster commands failed: Install-WindowsFeature RSAT-Clustering-PowerShell did not succeed\.$').Count |
            Should -Be 1
    }
    It 'the result is read back: when the command is still not found the step fails, exit 3' {
        Mock Set-HVMoveClusterTools { [pscustomobject]@{ Success = $true; RestartNeeded = 'No' } }
        Invoke-HVP5 -Answers @('y') | Should -Be 3
        $fail = '^FAIL Step C\.1 Cluster commands failed: the step ran, but its result is not there: Get-ClusterGroup is still not found on this server$'
        (Get-HVLineMatch $fail).Count | Should -Be 1
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 0
    }
    It 'a session that cannot ask: the INFO line, exit 0, no question, no step, nothing installed or written' {
        Set-HVCanAsk $false
        Invoke-HVP5 | Should -Be 0
        (Get-HVLineMatch $script:Missing).Count | Should -Be 1
        (Get-HVLineMatch $script:Said).Count | Should -Be 1
        (Get-HVConsoleMatch 'C\.1').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVP5Changes | Should -Be ''
        $global:HVWorld.ClusterTools | Should -BeFalse
        Get-HVP5Snapshot | Should -Be $script:Before
    }
}

Describe 'A server that has the cluster commands' {
    BeforeEach { Initialize-HVP5 -Proof 'proven' }

    It 'no step C.1, no INFO line about the commands, nothing is installed' {
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        (Get-HVLineMatch $script:Missing).Count | Should -Be 0
        (Get-HVConsoleMatch 'C\.1').Count | Should -Be 0
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
        Get-HVP5Questions | Should -Be @('What would you like to do?')
    }
}
