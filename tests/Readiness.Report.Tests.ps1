# Readiness report: the 12 checks of the test VM and of this host, with a ready VM and with a broken one.
# It prints the line "MEASURE readiness list" with the counts. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $global:HVMeasure = @{ S3rows = 0; S3pass = 0; S3bad = 0 }
}
AfterAll { Restore-HVEnvironment }

Describe 'Readiness: is the test VM ready to move?' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        $script:Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
    }
    AfterAll {
        $m = $global:HVMeasure
        $head = "MEASURE readiness list: rows = $($m['S3rows']); PASS on ready VM = $($m['S3pass']) of 12; "
        [Console]::WriteLine($head + "FAIL+WARN on broken VM = $($m['S3bad']) of 12")
    }

    It 'returns exactly 12 rows without DestinationHost, numbered 1..12' {
        $rows = @(Get-ReadinessReport $script:Cfg)
        $global:HVMeasure['S3rows'] = $rows.Count
        $rows.Count | Should -Be 12
        ($rows | ForEach-Object No) | Should -Be (1..12)
        foreach ($r in $rows) { $r.Result | Should -BeIn 'PASS', 'WARN', 'FAIL' }
    }
    It 'returns 13 rows with a DestinationHost that answers, and that row is PASS' {
        $cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; DestinationHost = 'node1' }
        $rows = @(Get-ReadinessReport $cfg)
        $rows.Count | Should -Be 13
        $rows[12].Result | Should -Be 'PASS'
        Should -Invoke Test-NetConnection -Times 2 -Exactly
    }
    It 'a DestinationHost that does not answer gives WARN on the 13th row' {
        $global:HVWorld.Reach = $false
        $cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; DestinationHost = 'node1' }
        $rows = @(Get-ReadinessReport $cfg)
        $rows[12].Result | Should -Be 'WARN'
    }
    It 'a fully ready VM: all 12 PASS' {
        $rows = @(Get-ReadinessReport $script:Cfg)
        $pass = @($rows | Where-Object Result -eq 'PASS').Count
        $global:HVMeasure['S3pass'] = $pass
        $others = @($rows | Where-Object Result -ne 'PASS' | ForEach-Object { "$($_.No) $($_.Check) $($_.Result) $($_.Detail)" })
        $pass | Should -Be 12 -Because ($others -join ' | ')
    }
    It 'Write-Readiness on a ready VM returns 0, on a broken one returns 1' {
        Write-Readiness (Get-ReadinessReport $script:Cfg) | Should -Be 0
        $global:HVWorld.VMHost.VirtualMachineMigrationEnabled = $false
        Write-Readiness (Get-ReadinessReport $script:Cfg) | Should -Be 1
    }
    It 'delegation with only cifs gives check 10 WARN (not FAIL)' {
        $global:HVWorld.Delegation = @{ Known = $true; Targets = @('cifs/node1.corp') }
        $r = @(Get-ReadinessReport $script:Cfg)[9]
        $r.Check | Should -Be 'Sign-in'
        $r.Result | Should -Be 'WARN'
    }
    It 'no delegation at all gives check 10 WARN, not FAIL' {
        $global:HVWorld.Delegation = @{ Known = $true; Targets = @() }
        @(Get-ReadinessReport $script:Cfg)[9].Result | Should -Be 'WARN'
    }
    It 'delegation that cannot be read gives check 10 WARN' {
        $global:HVWorld.Delegation = @{ Known = $false; Targets = @() }
        @(Get-ReadinessReport $script:Cfg)[9].Result | Should -Be 'WARN'
    }
    It 'Kerberos off gives check 10 WARN' {
        $global:HVWorld.VMHost.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        @(Get-ReadinessReport $script:Cfg)[9].Result | Should -Be 'WARN'
    }
    It 'no VM at all: the 7 VM checks FAIL' {
        $global:HVWorld.VM = $null
        $rows = @(Get-ReadinessReport $script:Cfg)
        foreach ($i in 0..6) { $rows[$i].Result | Should -Be 'FAIL' -Because $rows[$i].Check }
        $rows.Count | Should -Be 12
    }

    Context 'a broken VM' {
        BeforeEach {
            $W = $global:HVWorld
            $W.VM.Version = '12.0'
            $W.ProcCompat = $false
            $W.HardDisks = @([pscustomobject]@{ Path = 'C:\VMs\VM01.vhdx'; DiskNumber = $null }, [pscustomobject]@{ Path = ''; DiskNumber = 4 })
            $W.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\WS2022.iso'; ControllerNumber = 0; ControllerLocation = 1 })
            $W.Snaps = @([pscustomobject]@{ Name = 'cp1' })
            $W.VMNics = @([pscustomobject]@{ SwitchName = 'OtherSwitch' })
            $W.VMHost.VirtualMachineMigrationEnabled = $false
            $W.VMHost.VirtualMachineMigrationPerformanceOption = 'TCPIP'
            $W.PartOfDomain = $false
            $W.VMHost.UseAnyNetworkForMigration = $true
            $W.PortsClosed = @(6600)
            $script:Rows = @(Get-ReadinessReport $script:Cfg)
        }
        It 'has 12 rows and every one is FAIL or WARN' {
            $script:Rows.Count | Should -Be 12
            $bad = @($script:Rows | Where-Object { $_.Result -in 'FAIL', 'WARN' }).Count
            $global:HVMeasure['S3bad'] = $bad
            $bad | Should -Be 12
        }
        It 'check <No> <Name> is <Want>' -ForEach @(
            @{ No = 1; Name = 'Configuration version'; Want = 'FAIL' }
            @{ No = 2; Name = 'Processor compatibility'; Want = 'FAIL' }
            @{ No = 3; Name = 'files on V:\'; Want = 'FAIL' }
            @{ No = 4; Name = 'No ISO attached'; Want = 'FAIL' }
            @{ No = 5; Name = 'No checkpoints'; Want = 'WARN' }
            @{ No = 6; Name = 'No pass-through devices'; Want = 'FAIL' }
            @{ No = 7; Name = 'Switch name'; Want = 'FAIL' }
            @{ No = 8; Name = 'Live migration on'; Want = 'FAIL' }
            @{ No = 9; Name = 'Transport SMB'; Want = 'WARN' }
            @{ No = 10; Name = 'Sign-in'; Want = 'FAIL' }
            @{ No = 11; Name = 'Migration network'; Want = 'WARN' }
            @{ No = 12; Name = 'Firewall'; Want = 'FAIL' }
        ) {
            $r = $script:Rows[$No - 1]
            $r.No | Should -Be $No
            $r.Check | Should -BeLike "*$Name*"
            $r.Result | Should -Be $Want
        }
        It 'the detail lines name the cause' {
            $script:Rows[0].Detail | Should -Match '12.0 is newer than 10.0'
            $script:Rows[2].Detail | Should -Match 'C:\\VMs\\VM01.vhdx'
            $script:Rows[3].Detail | Should -Match 'WS2022.iso'
            $script:Rows[4].Detail | Should -Match '1 checkpoint'
            $script:Rows[5].Detail | Should -Match 'pass-through disk 4'
            $script:Rows[6].Detail | Should -Match "OtherSwitch.*ExtSwitch"
            $script:Rows[11].Detail | Should -Match 'TCP 6600'
        }
        It 'the report ends with exit 1' {
            Write-Readiness $script:Rows | Should -Be 1
        }
        It 'an assigned device or a GPU partition is a FAIL on check 6, too' {
            $global:HVWorld.HardDisks = @([pscustomobject]@{ Path = 'V:\x.vhdx'; DiskNumber = $null })
            $global:HVWorld.Assignable = @([pscustomobject]@{ InstanceID = 'PCI\VEN_1' })
            $global:HVWorld.Gpu = @([pscustomobject]@{ Id = 1 })
            $r = @(Get-ReadinessReport $script:Cfg)[5]
            $r.Result | Should -Be 'FAIL'
            $r.Detail | Should -Match 'assigned device'
            $r.Detail | Should -Match 'GPU partition'
        }
    }

    It 'a Public network profile turns the firewall check into WARN' {
        $global:HVWorld.Profiles = @([pscustomobject]@{ NetworkCategory = 'Public'; InterfaceAlias = 'Port1'; InterfaceIndex = 5 })
        @(Get-ReadinessReport $script:Cfg)[11].Result | Should -Be 'WARN'
    }
    It 'migration network with no address of this host in it is a FAIL' {
        $global:HVWorld.IPs = @([pscustomobject]@{ IPAddress = '192.168.1.10'; InterfaceIndex = 6 })
        @(Get-ReadinessReport $script:Cfg)[10].Result | Should -Be 'FAIL'
    }
    It 'migration network empty and any-network off is a FAIL' {
        $global:HVWorld.MigNets = @(); $global:HVWorld.VMHost.UseAnyNetworkForMigration = $false
        @(Get-ReadinessReport $script:Cfg)[10].Result | Should -Be 'FAIL'
    }
    It 'a VM with no network adapter gives WARN on check 7; an unconnected adapter FAIL' {
        $global:HVWorld.VMNics = @()
        @(Get-ReadinessReport $script:Cfg)[6].Result | Should -Be 'WARN'
        $global:HVWorld.VMNics = @([pscustomobject]@{ SwitchName = '' })
        @(Get-ReadinessReport $script:Cfg)[6].Result | Should -Be 'FAIL'
    }
    It 'a version older than the target passes check 1' {
        $global:HVWorld.VM.Version = '9.0'
        @(Get-ReadinessReport $script:Cfg)[0].Result | Should -Be 'PASS'
    }
}
