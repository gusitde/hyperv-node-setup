# Step 1.5: before it changes the host settings it writes the values that stand there now, in one INFO line
# (Get-HostSettingsLine), so that the log holds what was replaced.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-HostSettingsLine: the settings as they stand, in one line' {
    BeforeAll {
        $script:Base = [pscustomobject]@{ VirtualMachinePath = 'D:\VMs'; VirtualHardDiskPath = 'D:\VMs\Disks'; VirtualMachineMigrationEnabled = $true
            VirtualMachineMigrationAuthenticationType = 'Kerberos'; VirtualMachineMigrationPerformanceOption = 'SMB'
            MaximumVirtualMachineMigrations = 4; UseAnyNetworkForMigration = $false }
    }

    It 'every value is named: folders, live migration, sign-in, transport, how many, where, which networks' {
        $nets = @([pscustomobject]@{ Subnet = '10.10.50.0/24' }, [pscustomobject]@{ Subnet = '10.10.60.0/24' })
        Get-HostSettingsLine -VMHost $script:Base -Networks $nets | Should -Be ('default VM folder D:\VMs; default disk folder D:\VMs\Disks; ' +
            'live migration on; sign-in Kerberos; transport SMB; at most 4 at the same time; only on the migration network(s); ' +
            'migration networks: 10.10.50.0/24, 10.10.60.0/24')
    }
    It 'live migration off, any network, no network: "off", "on any network", "none"' {
        $host2 = $script:Base.PSObject.Copy()
        $host2.VirtualMachineMigrationEnabled = $false
        $host2.UseAnyNetworkForMigration = $true
        $line = Get-HostSettingsLine -VMHost $host2 -Networks @()
        $line | Should -Match '; live migration off; '
        $line | Should -Match '; on any network; migration networks: none$'
    }
    It 'networks that are null, empty or without a subnet count as none' -ForEach @(
        @{ Nets = $null }, @{ Nets = @() }, @{ Nets = @([pscustomobject]@{ Subnet = '' }) }
    ) {
        Get-HostSettingsLine -VMHost $script:Base -Networks $Nets | Should -Match 'migration networks: none$'
    }
}

Describe 'Set-HostMigration: the line comes before the change' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        $h = $global:HVWorld.VMHost
        $h.VirtualMachinePath = 'C:\ProgramData\Microsoft\Windows\Hyper-V'
        $h.VirtualHardDiskPath = 'C:\Users\Public\Documents\Hyper-V\Virtual Hard Disks'
        $h.VirtualMachineMigrationEnabled = $false
        $h.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        $h.VirtualMachineMigrationPerformanceOption = 'TCPIP'
        $h.MaximumVirtualMachineMigrations = 2
        $h.UseAnyNetworkForMigration = $true
        $global:HVWorld.MigNets = @()
        $script:Cfg = New-HVCfg -Extra @{ Root = 'V:\Hyper-V'; MaxMigrations = 6 }
        Clear-HVRun
    }

    It 'the INFO line holds the old values, once, and the host then holds the new ones' {
        Set-HostMigration -Cfg $script:Cfg
        $says = '^INFO Before this step: default VM folder C:\\ProgramData\\Microsoft\\Windows\\Hyper-V; default disk folder ' +
            'C:\\Users\\Public\\Documents\\Hyper-V\\Virtual Hard Disks; live migration off; sign-in CredSSP; transport TCPIP; ' +
            'at most 2 at the same time; on any network; migration networks: none$'
        (Get-HVLineMatch $says).Count | Should -Be 1
        (Get-HVLineMatch 'Before this step').Count | Should -Be 1
        $now = $global:HVWorld.VMHost
        $now.VirtualMachinePath | Should -Be 'V:\Hyper-V'
        $now.VirtualMachineMigrationAuthenticationType | Should -Be 'Kerberos'
        $now.MaximumVirtualMachineMigrations | Should -Be 6
    }
    It 'the line is written before the first changing call, and only reads (Get-VMHost, Get-VMMigrationNetwork) come before it' {
        $script:Before = -1
        Mock Set-VMHost {
            Add-HVCall 'Set-VMHost'
            if ($script:Before -lt 0) { $script:Before = @($global:HVLines | Where-Object { $_ -match 'Before this step' }).Count }
        }
        Set-HostMigration -Cfg $script:Cfg
        $script:Before | Should -Be 1 -Because 'the line was there when the first Set-VMHost came'
        Test-HVCallOrder @('Get-VMHost', 'Get-VMMigrationNetwork', 'Set-VMHost') | Should -BeTrue
    }
    It 'a migration network that is there is named in the line, and a second run writes the new values as the old ones' {
        $global:HVWorld.MigNets = @([pscustomobject]@{ Subnet = '10.10.50.0/24' })
        Set-HostMigration -Cfg $script:Cfg
        (Get-HVLineMatch 'Before this step: .*migration networks: 10\.10\.50\.0/24$').Count | Should -Be 1
        Clear-HVRun
        Set-HostMigration -Cfg $script:Cfg
        $again = 'Before this step: default VM folder V:\\Hyper-V; default disk folder V:\\Hyper-V\\Virtual Hard Disks; ' +
            'live migration on; sign-in Kerberos; transport SMB; at most 6 '
        (Get-HVLineMatch $again).Count | Should -Be 1
    }
}
