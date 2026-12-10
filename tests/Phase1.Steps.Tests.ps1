# Phase 1: on a host where Hyper-V runs and nothing else is set, the steps are asked and done in order, each with
# the command and the settings it should have, and the world shows the result. It prints the two lines "MEASURE phase 1 steps".
# A session that can ask says yes to every question; the typed yes is only for the step that erases a disk.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $global:HVMeasure = @{ S2steps = 0; S2steps9 = 0 }
}
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: the steps on a host where Hyper-V runs' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Setup = {
            param([hashtable]$Extra = @{})
            Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra)))
        }
    }
    AfterAll {
        $m = $global:HVMeasure
        [Console]::WriteLine("MEASURE phase 1 steps: steps invoked in order = $($m['S2steps']) / 8")
        [Console]::WriteLine("MEASURE phase 1 steps with a cluster: steps 0 to 8 in order = $($m['S2steps9']) / 9")
    }

    Context 'with a cluster name the steps of the phases 1 and 2 run in order' {
        It 'ports renamed, storage, firewall, host, switch, ISO, VM, then the Active Directory change and the ticket refresh (9 of 9)' {
            $W = $global:HVWorld
            $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'),
                (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            Add-HVCluster -W $W
            $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; ClusterName = 'AZL-OLD' }
            Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
            Get-HVExit (Invoke-PhaseLink -Cfg $cfg) | Should -Be 0
            $calls = @($global:HVCalls)
            $chain = 'Rename-NetAdapter', 'Initialize-Disk', 'New-NetFirewallRule', 'Set-VMHost', 'New-VMSwitch', 'Copy-IsoToDataVolume', 'New-VM',
            'Add-DirectoryDelegation', 'Invoke-TicketPurge'
            $ok = 0; $prev = -1
            foreach ($n in $chain) {
                $i = [array]::IndexOf($calls, $n)
                if ($i -gt $prev) { $ok++; $prev = $i }
            }
            $global:HVMeasure['S2steps9'] = $ok
            $ok | Should -Be 9
        }
        It 'phase 3 then measures the path by itself: the latency is read, the transfer test only on a yes' {
            Add-HVCluster -W $global:HVWorld
            Set-HVAnswers @('n')
            $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
            Get-HVExit (Invoke-PhaseScan -Cfg $cfg) | Should -Be 0
            Get-HVCallCount 'Get-PathLatency' | Should -BeGreaterThan 0
            Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
        }
    }

    Context 'Hyper-V already runs, nothing else is set' {
        It 'asks and does the steps in order and ends by the readiness report' {
            $code = & $script:Setup
            $calls = @($global:HVCalls)
            $chain = 'Initialize-Disk', 'New-Partition', 'Format-Volume', 'New-NetFirewallRule', 'Set-VMHost', 'Enable-VMMigration',
            'New-VMSwitch', 'Copy-IsoToDataVolume', 'New-VM', 'Set-VMProcessor', 'Add-VMDvdDrive', 'Set-VMFirmware'
            Test-HVCallOrder $chain | Should -BeTrue -Because 'each command comes after the one before it'
            # the groups of the phase: storage, firewall, host, switch, ISO, VM, VM settings, readiness report
            $groups = @(@('Initialize-Disk', 'New-Partition', 'Format-Volume'), @('New-NetFirewallRule'), @('Set-VMHost', 'Enable-VMMigration'),
                @('New-VMSwitch'), @('Copy-IsoToDataVolume'), @('New-VM'), @('Set-VMProcessor', 'Add-VMDvdDrive', 'Set-VMFirmware'))
            $steps = 0; $end = -1
            foreach ($g in $groups) {
                if ((Test-HVCallOrder $g) -and [array]::IndexOf($calls, $g[0]) -gt $end) { $steps++ }
                $end = [array]::IndexOf($calls, $g[-1])
            }
            if ([array]::LastIndexOf($calls, 'Get-VMProcessor') -gt $end) { $steps++ }
            $global:HVMeasure['S2steps'] = $steps
            $steps | Should -Be 8
            Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
            Get-HVCallCount 'Set-Disk' | Should -Be 0
            $code | Should -Be 0
        }
        It 'asks the go question and one question for each of the six steps that change something; only the erase is typed' {
            $null = & $script:Setup
            Get-HVCallCount 'Read-Answer' | Should -Be 7 -Because 'the go question, then 1.2, 1.3, 1.5, 1.6, 1.7 and 1.8 (1.10 only reads)'
            @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
            (Get-HVConsoleMatch 'STEP \d/7 +1\.10 +Verify').Count | Should -Be 1
        }
        It 'every step is checked by reading the server again, and the world shows the result' {
            $null = & $script:Setup
            (Get-HVLineMatch '^OK checked: the data volume is there: V: HyperV-Data, 7.00 TB, NTFS').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: both inbound rules are there and on').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: .ExtSwitch. is an External switch on Port1').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: VM01 is there: Generation 2, configuration version 10.0, state Off').Count | Should -Be 1
            $global:HVWorld.Volumes['V'].FileSystemLabel | Should -Be 'HyperV-Data'
            $global:HVWorld.Disks[1].PartitionStyle | Should -Be 'GPT'
        }
        It 'New-VM gets version 10.0, generation 2, the right sizes and the switch' {
            $null = & $script:Setup
            Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter {
                $Version -eq '10.0' -and $Generation -eq 2 -and $Name -eq 'VM01' -and $SwitchName -eq 'ExtSwitch' -and
                $MemoryStartupBytes -eq 8GB -and $NewVHDSizeBytes -eq 127GB -and $Path -eq 'V:\Hyper-V'
            }
        }
        It 'processor compatibility is switched on (CompatibilityForMigrationEnabled true, minimum feature set)' {
            $null = & $script:Setup
            Should -Invoke Set-VMProcessor -Times 1 -Exactly -ParameterFilter {
                $CompatibilityForMigrationEnabled -eq $true -and $VMName -eq 'VM01' -and $Count -eq 4 -and
                $CompatibilityForMigrationMode -eq 'MinimumFeatureSet'
            }
        }
        It 'the ISO goes in the DVD drive, Secure Boot is on with the Windows template, DVD first (and the world remembers the boot device)' {
            $null = & $script:Setup
            Should -Invoke Add-VMDvdDrive -Times 1 -Exactly -ParameterFilter { $Path -eq ('V:\ISO\' + (Split-Path $script:Iso -Leaf)) }
            Should -Invoke Set-VMFirmware -Times 1 -Exactly -ParameterFilter {
                $EnableSecureBoot -eq 'On' -and $SecureBootTemplate -eq 'MicrosoftWindows' -and $null -ne $FirstBootDevice
            }
            $global:HVWorld.BootFirst.Path | Should -Be ('V:\ISO\' + (Split-Path $script:Iso -Leaf))
        }
        It 'GuestOS Linux picks the UEFI certificate authority template' {
            $null = & $script:Setup @{ GuestOS = 'Linux' }
            Should -Invoke Set-VMFirmware -Times 1 -Exactly -ParameterFilter { $SecureBootTemplate -eq 'MicrosoftUEFICertificateAuthority' }
        }
        It 'the data disk is initialised GPT, partitioned with the drive letter and formatted NTFS 64 KB' {
            $null = & $script:Setup
            Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 1 -and $PartitionStyle -eq 'GPT' }
            Should -Invoke New-Partition -Times 1 -Exactly -ParameterFilter { $DiskNumber -eq 1 -and $DriveLetter -eq 'V' }
            Should -Invoke Format-Volume -Times 1 -Exactly -ParameterFilter {
                $Partition.DriveLetter -eq 'V' -and $FileSystem -eq 'NTFS' -and $AllocationUnitSize -eq 65536 -and $NewFileSystemLabel -eq 'HyperV-Data'
            }
        }
        It 'two firewall rules (6600 and 445) are created, Inbound TCP Allow, Domain and Private' {
            $null = & $script:Setup
            Should -Invoke New-NetFirewallRule -Times 1 -Exactly -ParameterFilter {
                $Name -eq 'HVNode-LiveMigration-TCP-6600' -and $LocalPort -eq 6600 -and $Direction -eq 'Inbound' -and $Action -eq 'Allow' -and
                ($Profile -join ',') -eq 'Domain,Private'
            }
            Should -Invoke New-NetFirewallRule -Times 1 -Exactly -ParameterFilter { $Name -eq 'HVNode-SMB-TCP-445' -and $LocalPort -eq 445 }
        }
        It 'the host is set to V:\Hyper-V, Kerberos, SMB, max 2 and the switch is created on Port1' {
            $null = & $script:Setup
            $h = $global:HVWorld.VMHost
            $h.VirtualMachinePath | Should -Be 'V:\Hyper-V'
            $h.VirtualHardDiskPath | Should -Be 'V:\Hyper-V\Virtual Hard Disks'
            $h.VirtualMachineMigrationEnabled | Should -BeTrue
            $h.VirtualMachineMigrationAuthenticationType | Should -Be 'Kerberos'
            $h.VirtualMachineMigrationPerformanceOption | Should -Be 'SMB'
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter {
                $Name -eq 'ExtSwitch' -and $NetAdapterName -contains 'Port1' -and $AllowManagementOS -eq $true
            }
            $global:HVWorld.Switches[0].NetAdapterInterfaceDescriptions | Should -Be @('Intel X710 #1')
        }
        It 'two network cards make a teamed switch and each port of the team is tested' {
            Set-HVOneIp
            $null = & $script:Setup @{ NetAdapterName = @('Port1', 'Port2') }
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $EnableEmbeddedTeaming -eq $true -and $NetAdapterName.Count -eq 2 }
            Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 2
            Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 1
        }
        It 'a migration network is added and any-network is switched off' {
            $null = & $script:Setup @{ MigrationNetwork = '10.10.50.0/24' }
            Should -Invoke Add-VMMigrationNetwork -Times 1 -Exactly -ParameterFilter { $Subnet -eq '10.10.50.0/24' }
            $global:HVWorld.VMHost.UseAnyNetworkForMigration | Should -BeFalse
        }
        It 'realistic end: a fresh VM still has the ISO in its DVD drive: the report says FAIL on that check only, the phase exit is 0' {
            $code = & $script:Setup
            $rows = @(Get-ReadinessReport (New-HVCfg -Extra @{ IsoPath = $script:Iso }))
            $failed = @($rows | Where-Object Result -eq 'FAIL' | ForEach-Object Check)
            $failed | Should -Be @('No ISO attached')
            $code | Should -Be 0
        }
        It 'exit 0 when the readiness mocks are all good (no ISO left in the DVD drive)' {
            $global:HVWorld.ReadyMode = $true
            (& $script:Setup) | Should -Be 0
            @($global:HVLines | Where-Object { $_ -match '^FAIL ' }).Count | Should -Be 0
        }
    }
}
