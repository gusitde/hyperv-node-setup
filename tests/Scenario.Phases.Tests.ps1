# The scenarios of the wizard, each run through Invoke-HyperVNode on the stand-in server: a blank host and its
# questions, the restart, a session that cannot ask, then a finished host with a three-node cluster.
# With the environment variable HV_SCENARIO_OUT set to a folder, the console text of each run is saved there
# as phases-run1.txt to phases-run6.txt. These are not the stored runs of source/dryrun/runs/.
# Fictional names only: corp.example, HV-NODE-01, AZL-OLD, AZL-N1 to AZL-N3.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Save = { param([string]$Name) if ($env:HV_SCENARIO_OUT) { Save-HVConsole (Join-Path $env:HV_SCENARIO_OUT $Name) } }
}
AfterAll { Restore-HVEnvironment }

Describe 'Scenario: a blank host, phase 1 in two runs' {
    BeforeAll {
        Reset-HV -Kind 'blank'
        $script:Iso = New-HVIso -Dir $global:HVTempFolder
    }
    BeforeEach { Install-HVMocks }

    It 'run 1: first page, phase 1, the questions, the steps 1.2 to 1.4, exit 10' {
        Clear-HVRun
        Enable-HVMarking
        Set-HVAnswers @('1', '', '', '10.10.50.0/24', '', 'ExtSwitch', '', '', '', '', '', '', '', $script:Iso, 'n', 'y', 'yes', 'y', 'y')
        $code = Get-HVExit (Invoke-HyperVNode -Bound @{})
        & $script:Save 'phases-run1.txt'
        $code | Should -Be 10
        @(Get-HVChangeCalls) -join ',' | Should -Be 'Initialize-Disk,New-Partition,Format-Volume,New-NetFirewallRule,New-NetFirewallRule,Install-WindowsFeature'
        $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken by the question it was meant for'
        (Get-HVLineMatch '^OK 1\.2 Storage done: V: is the place for the VMs').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the data volume is there: V: HyperV-Data, 7.00 TB, NTFS').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the Hyper-V role is installed; it runs after Windows has restarted').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Windows must restart for Hyper-V').Count | Should -Be 1
        (Get-HVConsoleMatch '1\.5 +Host settings +LEFT').Count | Should -Be 1
        (Get-HVConsoleMatch 'Type yes').Count | Should -Be 1 -Because 'only the erase of the disk is asked with the typed yes'
    }

    It 'run 1 left the world as a real server would, and the first page notes the result' {
        $W = $global:HVWorld
        $W.Disks[1].PartitionStyle | Should -Be 'GPT'
        $W.Volumes['V'].FileSystem | Should -Be 'NTFS'
        $W.Volumes['V'].FileSystemLabel | Should -Be 'HyperV-Data'
        $W.FeatureState | Should -Be 'InstallPending'
        (Read-PhaseState)['1'].code | Should -Be 10
    }

    It 'run 2: after the restart phase 1 goes on at 1.5 and completes; then Exit' {
        Clear-HVRun
        Complete-HVRestart
        Set-HVOneIp
        Set-HVAnswers @('1', 'y', 'y', 'y', 'y', 'y', '', '10')
        $code = Get-HVExit (Invoke-HyperVNode -Bound @{})
        & $script:Save 'phases-run2.txt'
        $code | Should -Be 0
        $chain = 'Set-VMHost,Enable-VMMigration,Set-VMHost,Add-VMMigrationNetwork,Set-VMHost,New-VMSwitch,Copy-IsoToDataVolume,New-VM,'
        @(Get-HVChangeCalls) -join ',' | Should -Be ($chain + 'Set-VM,Set-VMProcessor,Add-VMDvdDrive,Set-VMFirmware')
        (Test-HVCallOrder @('Set-VMHost', 'New-VMSwitch', 'Copy-IsoToDataVolume', 'New-VM', 'Set-VMProcessor', 'Set-VMFirmware')) | Should -BeTrue
        (Get-HVLineMatch '^OK Phase 1 is complete').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: VM01 is there: Generation 2, configuration version 10.0, state Off').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: 12 checks read: 11 PASS, 0 WARN, 1 FAIL').Count | Should -Be 1 -Because 'the ISO is still in the DVD drive'
        (Get-HVConsoleMatch '1\.[5-9] .* OK ').Count | Should -Be 5
        (Read-PhaseState)['1'].code | Should -Be 0
    }

    It 'run 3: everything is there; phase 1 only verifies; settings shown; check; prepare the VM for the move' {
        Clear-HVRun
        Set-HVAnswers @('1', '', '9', 'n', '', '7', '', '8', 'y', 'y', '', '10')
        $code = Get-HVExit (Invoke-HyperVNode -Bound @{})
        & $script:Save 'phases-run3.txt'
        $code | Should -Be 0
        @(Get-HVChangeCalls) -join ',' | Should -Be 'Set-VMDvdDrive,Set-VMFirmware'
        (Get-HVLineMatch '^OK 1\.7 and 1\.8 VM: VM01 exists and is kept as it is').Count | Should -Be 1
        (Get-HVLineMatch '^OK M\.1 done: the DVD drive is empty').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the first boot device is the disk V:\\Hyper-V').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: 12 checks read: 12 PASS, 0 WARN, 0 FAIL').Count | Should -Be 1
        $global:HVWorld.Dvds[0].Path | Should -BeNullOrEmpty
    }

    It 'run 4: a session that cannot ask shows the dry run of phase 1 only' {
        Clear-HVRun
        Set-HVCanAsk $false
        $code = Get-HVExit (Invoke-HyperVNode -Bound @{})
        & $script:Save 'phases-run4.txt'
        $code | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch '^INFO This session cannot ask: the first page is left out, and phase 1 shows its dry run').Count | Should -Be 1
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed, and phase 1 has nothing left to do').Count | Should -Be 1
    }

    It 'run 4 on a blank host: the dry run lists what is to do and what is missing, changes nothing, exit 1' {
        Reset-HV -Kind 'blank'
        Set-HVCanAsk $false
        $code = Get-HVExit (Invoke-HyperVNode -Bound @{})
        $code | Should -Be 1 -Because 'the switch, its ports and the ISO are not given'
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^TODO 1\.4 Hyper-V: install the role').Count | Should -Be 1
        (Get-HVLineMatch '^ASK 1\.6 Switch: its name').Count | Should -Be 1
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed. This session cannot ask').Count | Should -Be 1
    }

    It 'run 4 on a blank host with the settings given on the command line: the same dry run, exit 0' {
        Reset-HV -Kind 'blank'
        Set-HVCanAsk $false
        $bound = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = (New-HVIso -Dir $global:HVTempFolder) }
        Get-HVExit (Invoke-HyperVNode -Bound $bound) | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
}

Describe 'Scenario: a finished host and a three-node cluster, phases 2 to 4 from the first page' {
    BeforeAll {
        Reset-HV -Kind 'ended'
        Set-HVScanFacts $global:HVWorld
    }
    BeforeEach { Install-HVMocks }

    It 'run 5: phase 2 (the cluster is asked, four accounts), phase 3 (no transfer test), phase 4, Exit' {
        Clear-HVRun
        $W = $global:HVWorld
        Add-HVCluster -W $W
        $W.Nodes['azl-n1.corp.example'].VMs = @((New-HVClusterVm -Name 'APP-SQL01' -Cpu 16 -MemGB 128 -DiskGB 1200 -UsedGB 820 -Vlan 210),
            (New-HVClusterVm -Name 'DC01' -Cpu 2 -MemGB 8 -DiskGB 127 -UsedGB 38))
        $W.Nodes['azl-n2.corp.example'].VMs = @((New-HVClusterVm -Name 'BI-RPT01' -Cpu 8 -MemGB 32 -DiskGB 400 -UsedGB 205 `
            -Dynamic $true -MaxGB 64 -AssignedGB 38))
        $W.Nodes['azl-n3.corp.example'].VMs = @((New-HVClusterVm -Name 'FS01' -Cpu 4 -MemGB 16 -DiskGB 2400 -UsedGB 1730 -Snaps 2))
        Set-HVAnswers @('2', 'AZL-OLD', 'y', 'y', 'y', 'y', 'y', 'y', '', '3', 'n', '', '4', '', '10')
        $code = Get-HVExit (Invoke-HyperVNode -Bound @{ SwitchName = 'ExtSwitch' })
        & $script:Save 'phases-run5.txt'
        $code | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1
        Get-HVCallCount 'Measure-TransferPath' | Should -Be 0 -Because 'the operator said no to the transfer test'
    }

    It 'run 5 said so on the console, wrote its files and noted the phases' {
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: constrained delegation is set both ways for all 3 node').Count | Should -Be 1
        (Get-HVLineMatch '^INFO 3\.4 Transfer test: not done, by your answer\. Nothing was changed by this step\.$').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: AZL-OLD: 3 of 3 node\(s\) scanned, 4 VM\(s\)').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 4 is complete. Nothing was moved').Count | Should -Be 1
        foreach ($f in 'HyperV-Node.scan.json', 'HyperV-Node.vms.csv', 'HyperV-Node.report.html', 'HyperV-Node.delegation-record.json') {
            Test-Path -LiteralPath (Join-Path (Get-HVFolder) $f) | Should -BeTrue -Because $f
        }
        $state = Read-PhaseState
        foreach ($n in '2', '3', '4') { $state[$n].code | Should -Be 0 }
        $state.ContainsKey('1') | Should -BeFalse
    }

    It 'run 6: the wizard is started again: the cluster is remembered, phase 2 finds nothing to change' {
        Clear-HVRun
        Set-HVAnswers @('2', '', '10')
        $code = Get-HVExit (Invoke-HyperVNode -Bound @{ SwitchName = 'ExtSwitch' })
        & $script:Save 'phases-run6.txt'
        $code | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        $global:HVPrompts.Count | Should -Be 3 -Because 'the first page, "back to the first page", the first page: the cluster is not asked again'
        (Get-HVLineMatch '^OK 2\.3 and 2\.4 Accounts: constrained delegation is set both ways').Count | Should -Be 1
        (Get-HVLineMatch '^TODO ').Count | Should -Be 0
    }
}
