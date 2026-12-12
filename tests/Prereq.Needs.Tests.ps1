# What the wizard needs on this server (HyperVNode/Prereq): one row per thing in the day-0 validation, a feature that is
# installed while its commands do not load, the stop at the start of a phase, the OK line of a phase that nothing stops, and the
# proof after steps 1.4 and C.1 that the commands load. The reads of the machine are stand-ins (Helpers/Extra.Prereq.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Hides some commands from Get-Command: the others are found as the test world has them.
    function global:Hide-HVCommands {
        param([string[]]$Names)
        $global:HVHiddenMany = @($Names)
        Mock Get-Command { & $global:RealGetCommand -Name $Name -ErrorAction SilentlyContinue }
        Mock Get-Command { $null } -ParameterFilter { $global:HVHiddenMany -contains "$Name" }
    }
    $script:Names = @('Windows PowerShell 5.1', 'Storage', 'NetAdapter', 'NetTCPIP', 'DnsClient', 'NetSecurity', 'NetConnection', 'CimCmdlets',
        'ServerManager', 'Dism', 'Hyper-V', 'FailoverClusters', 'Hyper-V', 'Hyper-V-PowerShell', 'RSAT-Clustering-PowerShell', 'bcdboot.exe', 'klist.exe',
        'explorer.exe')
}
AfterAll {
    Remove-Item -Path function:global:Hide-HVCommands -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'What the wizard needs on this server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
    }

    # S-PREREQ-1 The day-0 validation shows one row per thing the wizard needs: what needs it, its state and its version.
    #   Given   a server where the module Dism is missing (the settings install no system: no phase needs it), the cluster commands
    #           wait for a restart, the commands of Hyper-V do not load while Windows shows them installed, klist.exe is missing,
    #           and everything else is there,
    #   When    the day-0 validation (entry R) reads what the wizard needs,
    #   Then    the table WHAT THE WIZARD NEEDS ON THIS SERVER has one row for PowerShell, for each module, for each of the three
    #           features and for each program, in that order, each with what needs it, its state and its version; under it a FAIL
    #           line for what stops a phase (klist.exe), an INFO line for what a step of the wizard installs (the cluster
    #           commands), and a WARN line for the rest (Dism, the commands of Hyper-V); the exit code is 1,
    #   So that the operator knows before any change what is missing, and what the wizard installs itself,
    #   As measured by the rows of the table, their states and versions, the lines under it, and the exit code.
    It 'S-PREREQ-1: the day-0 validation shows one row per thing the wizard needs, with what needs it, its state and its version' {
        # Given: one module is missing, one waits for a restart, one does not load, one program is missing, the rest is there
        Hide-HVCommands @('Get-WindowsImage', 'Get-ClusterGroup', 'Get-VMHost')
        $global:HVPrereqFeatures = @{ 'Hyper-V' = 'Installed'; 'Hyper-V-PowerShell' = 'Installed'; 'RSAT-Clustering-PowerShell' = 'InstallPending' }
        $global:HVPrereqMissing = @('klist.exe')
        Mock Get-RightsRows { @() }
        Mock Write-RightsRows { 0 }
        Mock Write-Table { $global:HVPrereqTable = @($Rows) }
        # When: the day-0 validation reads them
        $code = Invoke-CheckRights -Cfg (New-HVCfg)
        # Then: one row per thing, in order, each with what needs it, its state and its version
        @($global:HVPrereqTable | ForEach-Object { $_.Needed }) | Should -Be $script:Names
        $state = @{}
        foreach ($row in $global:HVPrereqTable) { $state["$($row.Kind) $($row.Needed)"] = $row.State }
        $state['module Dism'] | Should -Be 'missing'
        $state['module FailoverClusters'] | Should -Be 'installed but a restart is pending'
        $state['module Hyper-V'] | Should -Be 'installed but its commands do not load'
        $state['program klist.exe'] | Should -Be 'missing'
        $state['program bcdboot.exe'] | Should -Be 'present'
        $state['module Storage'] | Should -Be 'present'
        @($global:HVPrereqTable | Where-Object { -not $_.By }).Count | Should -Be 0
        @($global:HVPrereqTable | Where-Object { $_.Needed -eq 'bcdboot.exe' })[0].Version | Should -Be '10.0.20348.1'
        # Then, as measured by the lines under the table: a FAIL for what stops a phase, and the exit code 1
        (Get-HVLineMatch '^FAIL klist\.exe: missing\. It comes with Windows Server').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Dism: missing\. ').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Hyper-V: installed but its commands do not load\. ').Count | Should -Be 1
        (Get-HVLineMatch '^WARN 13 of 18 are present\. Not usable now, and not installed by the wizard: 2\.$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO FailoverClusters: installed but a restart is pending\. Restart Windows').Count | Should -Be 1
        $code | Should -Be 1
    }

    # S-PREREQ-2 A feature that Windows shows installed while its commands do not load is never "present".
    #   Given   Windows shows Hyper-V-PowerShell installed, Get-VMHost is not found, and the import of the module Hyper-V fails;
    #           then the import works and the command is still not found,
    #   When    the row of the module is read,
    #   Then    its state is "installed but its commands do not load", and what to do names the error (Import-Module Hyper-V:
    #           FileLoadException; then Get-Command Get-VMHost: nothing found) and says: restart Windows, or start PowerShell again,
    #   So that a half-installed package is never taken for a good one,
    #   As measured by the state and the text of what to do, for both errors.
    It 'S-PREREQ-2: a feature is installed but its commands are not found: "installed but its commands do not load", with the error and what to do' {
        # Given: Windows says Hyper-V-PowerShell is installed, and Get-VMHost is not found; the import of the module fails
        Hide-HVCommands @('Get-VMHost')
        $global:HVPrereqFeatures = @{ 'Hyper-V' = 'Installed'; 'Hyper-V-PowerShell' = 'Installed'; 'RSAT-Clustering-PowerShell' = 'Installed' }
        $global:HVPrereqImportFail = New-Object System.IO.FileLoadException 'the module could not be loaded'
        # When: it is validated
        $row = @(Get-PrereqRows | Where-Object { $_.Kind -eq 'module' -and $_.Name -eq 'Hyper-V' })[0]
        # Then: never present; the state, the type of the error and what to do
        $row.State | Should -Be 'installed but its commands do not load'
        $row.Do | Should -BeExactly ('Import-Module Hyper-V: FileLoadException. Restart Windows, or start PowerShell again (a new window as administrator), ' +
            'then choose it again.')
        # Then: with an import that works and a command that is still not found, the error is that of Get-Command
        $global:HVPrereqImportFail = $null
        $row = @(Get-PrereqRows | Where-Object { $_.Kind -eq 'module' -and $_.Name -eq 'Hyper-V' })[0]
        $row.State | Should -Be 'installed but its commands do not load'
        $row.Do | Should -Match '^Get-Command Get-VMHost: nothing found\. Restart Windows, or start PowerShell again'
    }

    # S-PREREQ-3 A phase that needs what is not usable here, and that no step of the wizard installs, stops before its first change.
    #   Given   klist.exe is missing (phase 2 needs it), and the cluster commands are missing (step C.1 of phase 5 installs them),
    #   When    phase 2 is chosen, and then phase 5,
    #   Then    phase 2 does not start: one FAIL that names klist.exe, what needs it, its state and what to do, one INFO that
    #           nothing was changed, exit code 1, and no step ran; phase 5 starts, since the row of the cluster commands says
    #           that step C.1 installs them,
    #   So that no phase fails halfway on a missing command, and what the wizard installs itself never stops a phase,
    #   As measured by the FAIL and INFO lines, the exit codes, and whether each phase ran.
    It 'S-PREREQ-3: a phase needs a program that is missing and that no step installs: it stops before its first change with one FAIL' {
        # Given: klist.exe is missing (phase 2 needs it), and the cluster commands are missing too (step C.1 installs them)
        $global:HVPrereqMissing = @('klist.exe')
        Hide-HVCommands @('Get-ClusterGroup')
        $global:HVPrereqFeatures = @{ 'Hyper-V' = 'Installed'; 'Hyper-V-PowerShell' = 'Installed'; 'RSAT-Clustering-PowerShell' = 'Available' }
        Mock Invoke-PhaseLink { Add-HVCall 'Invoke-PhaseLink'; 0 }
        Mock Invoke-PhaseMove { Add-HVCall 'Invoke-PhaseMove'; 0 }
        # When: phase 2 is chosen, and then phase 5
        $two = Invoke-Phase -Number 2 -Cfg (New-HVCfg)
        $five = Invoke-Phase -Number 5 -Cfg (New-HVCfg)
        # Then: phase 2 did not start (exit code 1, one FAIL that names the program, its state and what to do); phase 5 started
        $two | Should -Be 1
        @(Get-HVLineMatch '^FAIL Phase 2 needs ') | Should -Be @(('FAIL Phase 2 needs klist.exe (phase 2 (the tickets, 2.5)): missing. It comes with Windows ' +
            'Server: this Windows lacks it (a client Windows, or a part removed). Use Windows Server 2022 or 2025.'))
        (Get-HVLineMatch '^INFO Phase 2 did not start: nothing was changed\.$').Count | Should -Be 1
        $five | Should -Be 0
        Get-HVCallCount 'Invoke-PhaseLink' | Should -Be 0
        Get-HVCallCount 'Invoke-PhaseMove' | Should -Be 1
        @(Get-PrereqRows | Where-Object { $_.Kind -eq 'module' -and $_.Name -eq 'FailoverClusters' })[0].Do |
            Should -Be 'It is installed by step C.1 of phase 5 of the wizard, which asks first.'
    }

    # S-PREREQ-5 A phase that nothing stops says in one OK line what was read, counted from the rows, and names what is not present.
    #   Given   every row present; then the module FailoverClusters and the features RSAT-Clustering-PowerShell and Hyper-V
    #           missing (steps C.1 and 1.4 install them) and explorer.exe missing (no step installs it, no phase stops for it);
    #           then klist.exe missing as well, which stops phase 2,
    #   When    phase 5 starts and reads what it needs, each time, and then phase 2,
    #   Then    one OK line names this server and counts what is present by kind: 11 modules, 3 features, 3 programs; then 10
    #           modules, 1 feature, 2 programs, and what is not present: the rows of one step in one group, in the order of the
    #           catalog, with "it" for one row and "them" for more, and any other row with its state; each row is a FACT line of
    #           the detail log; phase 2 gets its FAIL and no OK line,
    #   So that the operator sees that the phase checked what it needs, and what a step will install, without a silent start,
    #   As measured by the OK line, the FACT lines and the FAIL line.
    It 'S-PREREQ-5: a phase that nothing stops says in one OK line what was read, counted from the rows, and what is not present' {
        # Given: every row present
        $global:HVPrereqFeatures = @{ 'Hyper-V' = 'Installed'; 'Hyper-V-PowerShell' = 'Installed'; 'RSAT-Clustering-PowerShell' = 'Installed' }
        Mock Write-DetailLog { }
        $server = "$env:COMPUTERNAME".ToUpperInvariant()
        # When: phase 5 reads what it needs
        Test-PhaseNeedsMissing -Number 5 -Cfg (New-HVCfg) | Should -BeFalse
        # Then: one OK line with the counts by kind; every row is a FACT line of the detail log
        @($global:HVLines) | Should -Be @("OK checked for phase 5: present on ${server}: 11 modules, 3 features, 3 programs (each is named in the detail log)")
        Should -Invoke Write-DetailLog -Times 18 -Exactly -ParameterFilter { $Kind -eq 'FACT' -and $Text -like 'needed: *' }
        # Given: rows that steps C.1 and 1.4 install are missing, and a program that no phase stops for
        Hide-HVCommands @('Get-ClusterGroup')
        $global:HVPrereqFeatures = @{ 'Hyper-V' = 'Available'; 'Hyper-V-PowerShell' = 'Installed'; 'RSAT-Clustering-PowerShell' = 'Available' }
        $global:HVPrereqMissing = @('explorer.exe')
        Clear-HVRun
        Test-PhaseNeedsMissing -Number 5 -Cfg (New-HVCfg) | Should -BeFalse
        # Then: the groups by step in the order of the catalog, "them" and "it", and the other row with its state
        @($global:HVLines) | Should -Be @(("OK checked for phase 5: present on ${server}: 10 modules, 1 feature, 2 programs; not present: module " +
                'FailoverClusters, feature RSAT-Clustering-PowerShell (step C.1 of phase 5 installs them, after asking); feature Hyper-V (step 1.4 ' +
                'installs it, after asking); program explorer.exe (missing) - each is named in the detail log'))
        # Given klist.exe missing too: phase 2 stops with its FAIL, and no OK line
        $global:HVPrereqMissing = @('explorer.exe', 'klist.exe')
        Clear-HVRun
        Test-PhaseNeedsMissing -Number 2 -Cfg (New-HVCfg) | Should -BeTrue
        @(Get-HVLineMatch '^FAIL Phase 2 needs klist\.exe ').Count | Should -Be 1
        @(Get-HVLineMatch '^OK ').Count | Should -Be 0
    }

    # S-PREREQ-4 After step 1.4 or step C.1 installed its package, the step proves in this window that the commands load.
    #   Given   step C.1 installed the cluster commands and step 1.4 the commands of Hyper-V; then the import of each module fails,
    #   When    the steps check themselves,
    #   Then    with commands that load, each check is good and says that the commands load in this PowerShell window; with an
    #           import that fails, each check is bad and says which commands do not load, the error, and what is needed (start
    #           PowerShell again, then choose the phase again),
    #   So that "installed" means usable,
    #   As measured by the Ok and the text of each check, in both cases.
    It 'S-PREREQ-4: after steps 1.4 and C.1 the check proves that the commands load, or says what is needed' {
        # Given: step C.1 installed the cluster commands, and step 1.4 the commands of Hyper-V
        $ctx = @{ Restart = $false }
        # When: the steps check themselves, once with commands that load and once with an import that fails
        $c1Good = Test-ClusterToolsStep -Ctx $ctx
        $roleGood = Test-SetupRole
        $global:HVPrereqImportFail = New-Object System.IO.FileLoadException 'the module could not be loaded'
        $c1Bad = Test-ClusterToolsStep -Ctx $ctx
        Mock Get-HyperVRoleState { 'NoModule' }
        $roleBad = Test-SetupRole
        # Then: the Good texts and the Bad texts
        $c1Good.Ok | Should -BeTrue
        $c1Good.Text | Should -Be 'the cluster commands are on this server, and they load in this PowerShell window'
        $roleGood.Ok | Should -BeTrue
        $roleGood.Text | Should -Be 'the Hyper-V role is installed and running, and its commands load in this PowerShell window'
        $c1Bad.Ok | Should -BeFalse
        $c1Bad.Text | Should -Be ('the commands of FailoverClusters do not load in this PowerShell window (Import-Module FailoverClusters: ' +
            'FileLoadException): start PowerShell again (a new window as administrator), then choose phase 5 again')
        $roleBad.Ok | Should -BeFalse
        $roleBad.Text | Should -Be ('the commands of Hyper-V do not load in this PowerShell window (Import-Module Hyper-V: FileLoadException): ' +
            'start PowerShell again (a new window as administrator), then choose phase 1 again')
    }
}
