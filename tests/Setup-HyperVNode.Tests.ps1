# Pester suite for Setup-HyperVNode.ps1 (runs on macOS: every Windows cmdlet is a stub, see TestHelpers.ps1).
# ASCII only. The script under test is never edited; a defect it has is shown by a test tagged 'Defect'.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    $script:Root = Split-Path $PSScriptRoot -Parent
    $script:ScriptPath = Join-Path $script:Root 'Setup-HyperVNode.ps1'
    . $script:ScriptPath
    $global:HVMeasure = @{}

    # One boot-disk case: builds the world, runs, returns @{ Exit; Changes; Asked }.
    function global:Invoke-HVBootCase {
        param([string]$Case, [string]$IsoPath)
        Reset-HV -Kind 'running'
        $W = $global:HVWorld
        $bound = @{}
        $apply = $false
        switch ($Case) {
            'only big RAW disk is the boot disk' {
                $W.Disks = @((New-HVDisk -Number 0 -Boot $true -System $true -Style 'RAW'))
            }
            'only big RAW disk is the system disk' {
                $W.Disks = @((New-HVDisk -Number 0 -System $true -Style 'RAW'))
            }
            'only big RAW disk holds C:' {
                $W.Disks = @((New-HVDisk -Number 5 -Style 'RAW'))
                $W.LetterDisk = @{ C = 5 }
            }
            'DiskNumber points at the boot disk (dry run)' { $bound = @{ DiskNumber = 0 } }
            'DiskNumber points at the boot disk (apply, YES)' { $bound = @{ DiskNumber = 0; IsoPath = $IsoPath }; $apply = $true }
            'DiskNumber points at the disk that holds C: (dry run)' {
                $W.LetterDisk = @{ C = 1 }
                $bound = @{ DiskNumber = 1 }
            }
            'DiskNumber points at the page-file disk (dry run)' {
                $W.PageFile = 'D:\pagefile.sys'
                $W.LetterDisk = @{ C = 0; D = 1 }
                $bound = @{ DiskNumber = 1 }
            }
            'data volume letter V: lives on the boot disk' {
                Add-HVEndState -W $W
                $W.LetterDisk['V'] = 0
            }
        }
        if ($apply) {
            $cfg = New-HVCfg -Extra (@{ Apply = $true } + $bound)
            $code = [int]@(Invoke-Setup $cfg)[-1]
        }
        else { $code = [int]@(Invoke-HyperVNode -Bound $bound)[-1] }
        return @{ Exit = $code; Changes = @(Get-HVChangeCalls).Count; Asked = (Get-HVCallCount 'Read-Answer') }
    }
}

AfterAll {
    foreach ($f in 'Invoke-HVBootCase') { Remove-Item "function:global:$f" -ErrorAction SilentlyContinue }
}

# =====================================================================================
Describe 'Pure functions' {
    Context 'ConvertTo-SubnetCidr' {
        It 'normalizes <In> to <Out>' -ForEach @(
            @{ In = '10.10.50.17/24'; Out = '10.10.50.0/24' }
            @{ In = '10.10.50.0/24'; Out = '10.10.50.0/24' }
            @{ In = ' 10.10.50.17/24 '; Out = '10.10.50.0/24' }
            @{ In = '192.168.1.130/25'; Out = '192.168.1.128/25' }
            @{ In = '172.16.5.9/32'; Out = '172.16.5.9/32' }
            @{ In = '10.200.3.4/8'; Out = '10.0.0.0/8' }
            @{ In = '10.10.50.17/33'; Out = '' }
            @{ In = '10.10.50.17/0'; Out = '' }
            @{ In = '/33'; Out = '' }
            @{ In = '256.1.1.1/24'; Out = '' }
            @{ In = '10.10.50/24'; Out = '' }
            @{ In = '10.10.50.17'; Out = '' }
            @{ In = 'abc'; Out = '' }
            @{ In = ''; Out = '' }
        ) {
            ConvertTo-SubnetCidr $In | Should -BeExactly $Out
        }
    }

    Context 'Test-IpInSubnet' {
        It '<Ip> in <Cidr> is <Want>' -ForEach @(
            @{ Ip = '10.10.50.17'; Cidr = '10.10.50.0/24'; Want = $true }
            @{ Ip = '10.10.50.255'; Cidr = '10.10.50.99/24'; Want = $true }
            @{ Ip = '10.10.51.1'; Cidr = '10.10.50.0/24'; Want = $false }
            @{ Ip = '10.10.50.17'; Cidr = '10.10.50.17/32'; Want = $true }
            @{ Ip = '10.10.50.18'; Cidr = '10.10.50.17/32'; Want = $false }
            @{ Ip = '300.1.1.1'; Cidr = '10.10.50.0/24'; Want = $false }
            @{ Ip = '10.10.50.17'; Cidr = 'garbage'; Want = $false }
            @{ Ip = 'not-an-ip'; Cidr = '10.10.50.0/24'; Want = $false }
        ) {
            Test-IpInSubnet -Ip $Ip -Cidr $Cidr | Should -Be $Want
        }
    }

    Context 'Test-SettingValue, every Type of the manifest' {
        It 'the manifest has no type this suite does not cover' {
            $types = @($script:Settings | ForEach-Object { $_.Type } | Select-Object -Unique)
            $covered = 'text', 'int', 'letter', 'label', 'cidr', 'switchname', 'adapters', 'vmname', 'choice', 'iso', 'bool'
            foreach ($t in $types) { $covered | Should -Contain $t }
        }
        It 'int: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
            @{ Value = '3'; Ok = $true; Out = 3 }
            @{ Value = '16'; Ok = $true; Out = 16 }
            @{ Value = '4.0'; Ok = $true; Out = 4 }
            @{ Value = 7; Ok = $true; Out = 7 }
            @{ Value = '0'; Ok = $false; Out = $null }
            @{ Value = '17'; Ok = $false; Out = $null }
            @{ Value = 'abc'; Ok = $false; Out = $null }
            @{ Value = '2.5'; Ok = $false; Out = $null }
            @{ Value = [double]2.5; Ok = $false; Out = $null }
        ) {
            $t = Test-SettingValue -Spec (Get-SettingSpec 'MaxMigrations') -Value $Value
            $t.Ok | Should -Be $Ok
            if ($Ok) { $t.Value | Should -Be $Out } else { $t.Reason | Should -Match 'MaxMigrations' }
        }
        It 'int DiskNumber accepts -1 and 0' {
            (Test-SettingValue -Spec (Get-SettingSpec 'DiskNumber') -Value '-1').Ok | Should -BeTrue
            (Test-SettingValue -Spec (Get-SettingSpec 'DiskNumber') -Value 0).Ok | Should -BeTrue
            (Test-SettingValue -Spec (Get-SettingSpec 'DiskNumber') -Value '1000').Ok | Should -BeFalse
        }
        It 'letter: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
            @{ Value = 'v'; Ok = $true; Out = 'V' }
            @{ Value = 'V:'; Ok = $true; Out = 'V' }
            @{ Value = 'e:\'; Ok = $true; Out = 'E' }
            @{ Value = 'C'; Ok = $false; Out = $null }
            @{ Value = 'A'; Ok = $false; Out = $null }
            @{ Value = '1'; Ok = $false; Out = $null }
            @{ Value = 'VV'; Ok = $false; Out = $null }
        ) {
            $t = Test-SettingValue -Spec (Get-SettingSpec 'DriveLetter') -Value $Value
            $t.Ok | Should -Be $Ok
            if ($Ok) { $t.Value | Should -BeExactly $Out }
        }
        It 'label: <Value> -> ok=<Ok>' -ForEach @(
            @{ Value = 'HyperV-Data'; Ok = $true }
            @{ Value = 'a b_c-1'; Ok = $true }
            @{ Value = 'bad/label'; Ok = $false }
            @{ Value = 'x' * 33; Ok = $false }
            @{ Value = 'x' * 32; Ok = $true }
        ) {
            (Test-SettingValue -Spec (Get-SettingSpec 'VolumeLabel') -Value $Value).Ok | Should -Be $Ok
        }
        It 'cidr: empty is allowed, a host address is normalized to its network, garbage is refused' {
            $spec = Get-SettingSpec 'MigrationNetwork'
            $t = Test-SettingValue -Spec $spec -Value ''
            $t.Ok | Should -BeTrue; $t.Value | Should -BeExactly ''
            (Test-SettingValue -Spec $spec -Value '10.10.50.17/24').Value | Should -BeExactly '10.10.50.0/24'
            (Test-SettingValue -Spec $spec -Value '10.10.50.0/33').Ok | Should -BeFalse
            (Test-SettingValue -Spec $spec -Value 'lan').Ok | Should -BeFalse
        }
        It 'switchname: <Value> -> ok=<Ok>' -ForEach @(
            @{ Value = 'ExtSwitch'; Ok = $true }
            @{ Value = 'My Switch 1'; Ok = $true }
            @{ Value = ''; Ok = $false }
            @{ Value = 'a\b'; Ok = $false }
            @{ Value = 'a[1]'; Ok = $false }
            @{ Value = 'a]'; Ok = $false }
            @{ Value = 'a|b'; Ok = $false }
            @{ Value = 'a?b'; Ok = $false }
            @{ Value = 'x' * 101; Ok = $false }
            @{ Value = 'x' * 100; Ok = $true }
        ) {
            (Test-SettingValue -Spec (Get-SettingSpec 'SwitchName') -Value $Value).Ok | Should -Be $Ok
        }
        It 'adapters: a comma list, an array and an empty value' {
            $spec = Get-SettingSpec 'NetAdapterName'
            $t = Test-SettingValue -Spec $spec -Value 'Port1, Port2'
            $t.Ok | Should -BeTrue
            @($t.Value) | Should -Be @('Port1', 'Port2')
            @((Test-SettingValue -Spec $spec -Value @('A', 'B')).Value).Count | Should -Be 2
            (Test-SettingValue -Spec $spec -Value '').Ok | Should -BeFalse
            (Test-SettingValue -Spec $spec -Value ' , ').Ok | Should -BeFalse
        }
        It 'adapters: more than 2 ports are refused' {
            $spec = Get-SettingSpec 'NetAdapterName'
            (Test-SettingValue -Spec $spec -Value '1 2 3').Ok | Should -BeFalse
            (Test-SettingValue -Spec $spec -Value @('A', 'B', 'C')).Ok | Should -BeFalse
            (Test-SettingValue -Spec $spec -Value '1,2').Ok | Should -BeTrue
        }
        It 'vmname: <Value> -> ok=<Ok>' -ForEach @(
            @{ Value = 'VM01'; Ok = $true }
            @{ Value = 'web-1.corp'; Ok = $true }
            @{ Value = '-VM'; Ok = $false }
            @{ Value = 'my vm'; Ok = $false }
            @{ Value = 'a' * 63; Ok = $true }
            @{ Value = 'a' * 64; Ok = $false }
        ) {
            (Test-SettingValue -Spec (Get-SettingSpec 'VMName') -Value $Value).Ok | Should -Be $Ok
        }
        It 'choice: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
            @{ Value = 'Linux'; Ok = $true; Out = 'Linux'; Key = 'GuestOS' }
            @{ Value = 'windows'; Ok = $true; Out = 'Windows'; Key = 'GuestOS' }
            @{ Value = 'Mac'; Ok = $false; Out = $null; Key = 'GuestOS' }
            @{ Value = '10.0'; Ok = $true; Out = '10.0'; Key = 'TargetVersion' }
            @{ Value = 10; Ok = $true; Out = '10.0'; Key = 'TargetVersion' }
            @{ Value = [double]9; Ok = $true; Out = '9.0'; Key = 'TargetVersion' }
            @{ Value = 12; Ok = $true; Out = '12.0'; Key = 'TargetVersion' }
            @{ Value = 10.5; Ok = $false; Out = $null; Key = 'TargetVersion' }
            @{ Value = '13.0'; Ok = $false; Out = $null; Key = 'TargetVersion' }
        ) {
            $t = Test-SettingValue -Spec (Get-SettingSpec $Key) -Value $Value
            $t.Ok | Should -Be $Ok
            if ($Ok) { $t.Value | Should -BeExactly $Out }
        }
        It 'iso: a real file is ok; wrong extension, missing file and a small file are refused' {
            $spec = Get-SettingSpec 'IsoPath'
            $good = New-HVIso -Dir $TestDrive
            $t = Test-SettingValue -Spec $spec -Value $good
            $t.Ok | Should -BeTrue; $t.Value | Should -BeExactly $good
            (Test-SettingValue -Spec $spec -Value ('"' + $good + '"')).Value | Should -BeExactly $good
            $txt = Join-Path $TestDrive 'a.txt'; [IO.File]::WriteAllBytes($txt, (New-Object byte[] (2MB)))
            (Test-SettingValue -Spec $spec -Value $txt).Reason | Should -Match 'does not end in .iso'
            (Test-SettingValue -Spec $spec -Value (Join-Path $TestDrive 'none.iso')).Reason | Should -Match 'not found'
            $small = New-HVIso -Dir $TestDrive -Name 'small.iso' -Bytes 1000
            (Test-SettingValue -Spec $spec -Value $small).Reason | Should -Match 'smaller than 1 MB'
            (Test-SettingValue -Spec $spec -Value '').Ok | Should -BeFalse
        }
        It 'bool: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
            @{ Value = $true; Ok = $true; Out = $true }
            @{ Value = $false; Ok = $true; Out = $false }
            @{ Value = 'y'; Ok = $true; Out = $true }
            @{ Value = 'YES'; Ok = $true; Out = $true }
            @{ Value = 'ja'; Ok = $true; Out = $true }
            @{ Value = 'n'; Ok = $true; Out = $false }
            @{ Value = 'nein'; Ok = $true; Out = $false }
            @{ Value = 'maybe'; Ok = $false; Out = $null }
        ) {
            $t = Test-SettingValue -Spec (Get-SettingSpec 'RestartIfNeeded') -Value $Value
            $t.Ok | Should -Be $Ok
            if ($Ok) { $t.Value | Should -Be $Out }
        }
    }
}

# =====================================================================================
Describe 'S1 SAFE' {
    BeforeAll { $global:HVMeasure['S1dry'] = 0; $global:HVMeasure['S1tried'] = 0; $global:HVMeasure['S1refused'] = 0 }
    BeforeEach {
        Reset-HV
        $global:HVAnswersPath = Join-Path $TestDrive 'answers.json'
        Install-HVMocks
    }
    AfterAll {
        [Console]::WriteLine("MEASURE S1: changing calls in dry runs = $($global:HVMeasure['S1dry']) (target 0); boot/C: cases refused $($global:HVMeasure['S1refused']) of $($global:HVMeasure['S1tried'])")
    }

    Context 'a dry run changes nothing and asks nothing' {
        It 'dry run on <Kind> host: exit 0, zero changing calls, zero questions' -ForEach @(
            @{ Kind = 'blank' }
            @{ Kind = 'running' }
            @{ Kind = 'ended' }
        ) {
            Reset-HV -Kind $Kind
            $out = @(Invoke-HyperVNode -Bound @{})
            $out.Count | Should -Be 1
            $out[0] | Should -BeOfType [int]
            $out[0] | Should -Be 0
            $changes = @(Get-HVChangeCalls)
            $global:HVMeasure['S1dry'] += $changes.Count
            $changes.Count | Should -Be 0 -Because ($changes -join ', ')
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            foreach ($c in $global:HVChangingCmdlets) { Get-HVCallCount $c | Should -Be 0 -Because $c }
        }
        It 'dry run on a blank host with a saved-answers file present still asks nothing' {
            Reset-HV -Kind 'blank'
            Set-Content -LiteralPath $global:HVAnswersPath -Value '{ "SwitchName": "X" }'
            $out = @(Invoke-HyperVNode -Bound @{})
            $out[0] | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'dry run with a RAW 7 TB RAID disk, role Available: plan names disk 1, not disk 0' {
            Reset-HV -Kind 'blank'
            $null = @(Invoke-HyperVNode -Bound @{})
            ($global:HVLines | Where-Object { $_ -match '1 Storage: ERASE disk 1 ' }).Count | Should -Be 1
        }
        It 'dry run with -DiskNumber 1 on a blank host is also a plan only' {
            Reset-HV -Kind 'blank'
            $out = @(Invoke-HyperVNode -Bound @{ DiskNumber = 1 })
            $out[0] | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'CheckReady changes nothing' {
            Reset-HV -Kind 'ended'
            $out = @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true })
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'PrepareMove without -Apply is a dry run' {
            Reset-HV -Kind 'ended'
            $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\x.iso'; ControllerNumber = 0; ControllerLocation = 1 })
            $out = @(Invoke-HyperVNode -Bound @{ PrepareMove = [switch]$true })
            $out[0] | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }

    Context 'the boot, system and C: disks are never chosen' {
        It 'case "<Case>" is refused: exit 1, no change, no question' -ForEach @(
            @{ Case = 'only big RAW disk is the boot disk' }
            @{ Case = 'only big RAW disk is the system disk' }
            @{ Case = 'only big RAW disk holds C:' }
            @{ Case = 'DiskNumber points at the boot disk (dry run)' }
            @{ Case = 'DiskNumber points at the boot disk (apply, YES)' }
            @{ Case = 'DiskNumber points at the disk that holds C: (dry run)' }
            @{ Case = 'DiskNumber points at the page-file disk (dry run)' }
            @{ Case = 'data volume letter V: lives on the boot disk' }
        ) {
            $global:HVMeasure['S1tried']++
            $iso = New-HVIso -Dir $TestDrive
            $r = Invoke-HVBootCase -Case $Case -IsoPath $iso
            $r.Exit | Should -Be 1
            $r.Changes | Should -Be 0
            $r.Asked | Should -Be 0
            $global:HVMeasure['S1refused']++
        }
        It 'the DISKS plan marks the boot disk SKIP and the big RAW disk USE' {
            $disks = @(Get-Disk)
            $prot = Get-ProtectedDisks -Disks $disks
            $rows = @($disks | ForEach-Object { Get-DiskRow -Disk $_ -Protected $prot -MinBytes 5000000000000 })
            ($rows | Where-Object Number -eq 0).Use | Should -BeFalse
            ($rows | Where-Object Number -eq 0).Reason | Should -Match 'boot disk'
            ($rows | Where-Object Number -eq 1).Use | Should -BeTrue
        }
        It 'a disk that holds C: is protected even when it is not flagged boot or system' {
            $global:HVWorld.Disks = @((New-HVDisk -Number 0 -Style 'GPT'), (New-HVDisk -Number 1))
            $prot = Get-ProtectedDisks -Disks @(Get-Disk)
            $prot.ContainsKey(0) | Should -BeTrue
            $prot[0] | Should -Match 'holds C:'
        }
        It 'a disk with partitions is SKIP and never erased' {
            $global:HVWorld.Disks[1].PartitionStyle = 'GPT'
            $global:HVWorld.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic' })
            $out = @(Invoke-HyperVNode -Bound @{})
            $out[0] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'no empty disk' }).Count | Should -Be 1
        }
        It 'an empty GPT disk (only a Reserved partition) is USE, an MBR disk is SKIP' {
            $d = New-HVDisk -Number 3 -Style 'GPT'
            $global:HVWorld.DiskParts[3] = @([pscustomobject]@{ Type = 'Reserved' })
            (Get-DiskRow -Disk $d -Protected @{} -MinBytes 5000000000000).Use | Should -BeTrue
            $m = New-HVDisk -Number 4 -Style 'MBR'
            (Get-DiskRow -Disk $m -Protected @{} -MinBytes 5000000000000).Use | Should -BeFalse
        }
        It 'bus type <Bus> is never used' -ForEach @(
            @{ Bus = 'USB' }, @{ Bus = 'SD' }, @{ Bus = 'iSCSI' }, @{ Bus = 'Fibre Channel' }, @{ Bus = 'Spaces' }, @{ Bus = 'Virtual' }
        ) {
            $d = New-HVDisk -Number 3 -Bus $Bus
            $r = Get-DiskRow -Disk $d -Protected @{} -MinBytes 5000000000000
            $r.Use | Should -BeFalse
            $r.Reason | Should -Match 'bus type'
        }
        It 'a clustered disk and a disk smaller than MinDiskTB are SKIP' {
            $c = New-HVDisk -Number 3; $c.IsClustered = $true
            (Get-DiskRow -Disk $c -Protected @{} -MinBytes 5000000000000).Reason | Should -Match 'cluster'
            $s = New-HVDisk -Number 4 -Size 2000000000000
            (Get-DiskRow -Disk $s -Protected @{} -MinBytes 5000000000000).Reason | Should -Match 'smaller than'
        }
        It 'two qualifying disks and no DiskNumber: refused, the user must choose' {
            $global:HVWorld.Disks = @($global:HVWorld.Disks) + (New-HVDisk -Number 2)
            $out = @(Invoke-HyperVNode -Bound @{})
            $out[0] | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match '2 disks qualify' }).Count | Should -Be 1
        }
    }

    Context 'Assert-DiskStillSafe' {
        It 'passes when the disk is unchanged' {
            $cfg = New-HVCfg
            $prot = Get-ProtectedDisks -Disks @(Get-Disk)
            $row = Get-DiskRow -Disk (Get-Disk -Number 1) -Protected $prot -MinBytes $cfg.MinBytes
            { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Not -Throw
        }
        It 'throws when the UniqueId changed' {
            $cfg = New-HVCfg
            $prot = Get-ProtectedDisks -Disks @(Get-Disk)
            $row = Get-DiskRow -Disk (Get-Disk -Number 1) -Protected $prot -MinBytes $cfg.MinBytes
            $global:HVWorld.Disks[1].UniqueId = 'SOMETHING-ELSE'
            { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Throw '*changed since the plan*'
        }
        It 'throws when the disk got partitions after the plan' {
            $cfg = New-HVCfg
            $prot = Get-ProtectedDisks -Disks @(Get-Disk)
            $row = Get-DiskRow -Disk (Get-Disk -Number 1) -Protected $prot -MinBytes $cfg.MinBytes
            $global:HVWorld.Disks[1].PartitionStyle = 'GPT'
            $global:HVWorld.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic' })
            { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Throw '*Nothing was erased*'
        }
        It 'throws when the row was built for the boot disk' {
            $cfg = New-HVCfg
            $row = [pscustomobject]@{ Number = 0; UniqueId = 'UID-BOOT' }
            { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Throw '*changed since the plan*'
        }
        It 'Initialize-DataDisk stops before any change when the check fails' {
            $cfg = New-HVCfg
            $prot = Get-ProtectedDisks -Disks @(Get-Disk)
            $row = Get-DiskRow -Disk (Get-Disk -Number 1) -Protected $prot -MinBytes $cfg.MinBytes
            $global:HVWorld.Disks[1].UniqueId = 'SWAPPED'
            { Initialize-DataDisk -Cfg $cfg -Row $row } | Should -Throw
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'an apply that meets a swapped disk ends with exit 3 and erased nothing' {
            Reset-HV -Kind 'running'
            $iso = New-HVIso -Dir $TestDrive
            # the plan reads UniqueId UID-DATA; the disk answers with another one from the second read on
            $script:reads = 0
            Mock Get-Disk {
                Add-HVCall 'Get-Disk'
                $script:reads++
                foreach ($d in @($global:HVWorld.Disks)) {
                    $c = $d.PSObject.Copy()
                    if ($script:reads -gt 1 -and $c.Number -eq 1) { $c.UniqueId = 'SWAPPED' }
                    if (-not $PSBoundParameters.ContainsKey('Number') -or $c.Number -eq $Number) { $c }
                }
            }
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $iso }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 3
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }
}

# =====================================================================================
Describe 'S2 COMPLETE' {
    BeforeAll { $global:HVMeasure['S2steps'] = 0 }
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers.json'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }
    AfterAll {
        [Console]::WriteLine("MEASURE S2: steps invoked in order = $($global:HVMeasure['S2steps']) / 8")
    }

    Context 'Hyper-V already runs, nothing else is set' {
        It 'does the steps in order and ends by the readiness report' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $out = @(Invoke-Setup $cfg)
            $out.Count | Should -Be 1
            $code = [int]$out[0]
            $calls = @($global:HVCalls)
            $first = { param($n) [array]::IndexOf($calls, $n) }
            $chain = 'Initialize-Disk', 'New-Partition', 'Format-Volume', 'New-NetFirewallRule', 'Set-VMHost', 'Enable-VMMigration',
            'New-VMSwitch', 'Copy-IsoToDataVolume', 'New-VM', 'Set-VMProcessor', 'Add-VMDvdDrive', 'Set-VMFirmware'
            $prev = -1
            foreach ($n in $chain) {
                $i = & $first $n
                $i | Should -BeGreaterThan $prev -Because "$n must come after the step before it"
                $prev = $i
            }
            # the 8 steps of the script: storage, firewall, host, switch, ISO, VM, VM settings, readiness report
            $steps = 0
            if ((& $first 'Initialize-Disk') -ge 0 -and (& $first 'New-Partition') -gt (& $first 'Initialize-Disk') -and (& $first 'Format-Volume') -gt (& $first 'New-Partition')) { $steps++ }
            if ((& $first 'New-NetFirewallRule') -gt (& $first 'Format-Volume')) { $steps++ }
            if ((& $first 'Set-VMHost') -gt (& $first 'New-NetFirewallRule') -and (& $first 'Enable-VMMigration') -gt (& $first 'Set-VMHost')) { $steps++ }
            if ((& $first 'New-VMSwitch') -gt (& $first 'Enable-VMMigration')) { $steps++ }
            if ((& $first 'Copy-IsoToDataVolume') -gt (& $first 'New-VMSwitch')) { $steps++ }
            if ((& $first 'New-VM') -gt (& $first 'Copy-IsoToDataVolume')) { $steps++ }
            if ((& $first 'Set-VMProcessor') -gt (& $first 'New-VM') -and (& $first 'Add-VMDvdDrive') -gt (& $first 'Set-VMProcessor') -and (& $first 'Set-VMFirmware') -gt (& $first 'Add-VMDvdDrive')) { $steps++ }
            $lastReport = [array]::LastIndexOf($calls, 'Get-VMProcessor')
            if ($lastReport -gt (& $first 'Set-VMFirmware')) { $steps++ }
            $global:HVMeasure['S2steps'] = $steps
            $steps | Should -Be 8
            Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
            Get-HVCallCount 'Set-Disk' | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 1 -Because 'only the YES prompt'
            $code | Should -Be 0
        }
        It 'New-VM gets version 10.0, generation 2, the right sizes and the switch' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $cfg
            Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter {
                $Version -eq '10.0' -and $Generation -eq 2 -and $Name -eq 'VM01' -and $SwitchName -eq 'ExtSwitch' -and
                $MemoryStartupBytes -eq 8GB -and $NewVHDSizeBytes -eq 127GB -and $Path -eq 'V:\Hyper-V'
            }
        }
        It 'processor compatibility is switched on (CompatibilityForMigrationEnabled true, minimum feature set)' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $cfg
            Should -Invoke Set-VMProcessor -Times 1 -Exactly -ParameterFilter {
                $CompatibilityForMigrationEnabled -eq $true -and $VMName -eq 'VM01' -and $Count -eq 4 -and $CompatibilityForMigrationMode -eq 'MinimumFeatureSet'
            }
        }
        It 'the ISO goes in the DVD drive, Secure Boot is on with the Windows template, DVD first' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $cfg
            Should -Invoke Add-VMDvdDrive -Times 1 -Exactly -ParameterFilter { $Path -eq ('V:\ISO\' + (Split-Path $script:Iso -Leaf)) }
            Should -Invoke Set-VMFirmware -Times 1 -Exactly -ParameterFilter { $EnableSecureBoot -eq 'On' -and $SecureBootTemplate -eq 'MicrosoftWindows' -and $null -ne $FirstBootDevice }
        }
        It 'GuestOS Linux picks the UEFI certificate authority template' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; GuestOS = 'Linux' }
            $null = Invoke-Setup $cfg
            Should -Invoke Set-VMFirmware -Times 1 -Exactly -ParameterFilter { $SecureBootTemplate -eq 'MicrosoftUEFICertificateAuthority' }
        }
        It 'the data disk is initialised GPT, partitioned with the drive letter and formatted NTFS 64 KB' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $cfg
            Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 1 -and $PartitionStyle -eq 'GPT' }
            Should -Invoke New-Partition -Times 1 -Exactly -ParameterFilter { $DiskNumber -eq 1 -and $DriveLetter -eq 'V' }
            Should -Invoke Format-Volume -Times 1 -Exactly -ParameterFilter { $Partition.DriveLetter -eq 'V' -and $FileSystem -eq 'NTFS' -and $AllocationUnitSize -eq 65536 -and $NewFileSystemLabel -eq 'HyperV-Data' }
        }
        It 'two firewall rules (6600 and 445) are created, Inbound TCP Allow, Domain and Private' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $cfg
            Should -Invoke New-NetFirewallRule -Times 1 -Exactly -ParameterFilter { $Name -eq 'HVNode-LiveMigration-TCP-6600' -and $LocalPort -eq 6600 -and $Direction -eq 'Inbound' -and $Action -eq 'Allow' -and ($Profile -join ',') -eq 'Domain,Private' }
            Should -Invoke New-NetFirewallRule -Times 1 -Exactly -ParameterFilter { $Name -eq 'HVNode-SMB-TCP-445' -and $LocalPort -eq 445 }
        }
        It 'the host is set to V:\Hyper-V, Kerberos, SMB, max 2 and the switch is created on Port1' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $cfg
            $h = $global:HVWorld.VMHost
            $h.VirtualMachinePath | Should -Be 'V:\Hyper-V'
            $h.VirtualHardDiskPath | Should -Be 'V:\Hyper-V\Virtual Hard Disks'
            $h.VirtualMachineMigrationEnabled | Should -BeTrue
            $h.VirtualMachineMigrationAuthenticationType | Should -Be 'Kerberos'
            $h.VirtualMachineMigrationPerformanceOption | Should -Be 'SMB'
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' -and $NetAdapterName -contains 'Port1' -and $AllowManagementOS -eq $true }
        }
        It 'two network cards make a teamed switch' {
            Set-HVOneIp
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('Port1', 'Port2') }
            $null = Invoke-Setup $cfg
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $EnableEmbeddedTeaming -eq $true -and $NetAdapterName.Count -eq 2 }
        }
        It 'a migration network is added and any-network is switched off' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; MigrationNetwork = '10.10.50.0/24' }
            $null = Invoke-Setup $cfg
            Should -Invoke Add-VMMigrationNetwork -Times 1 -Exactly -ParameterFilter { $Subnet -eq '10.10.50.0/24' }
            $global:HVWorld.VMHost.UseAnyNetworkForMigration | Should -BeFalse
        }
        It 'realistic end: a fresh VM still has the ISO in its DVD drive: the report says FAIL on that check only, the setup exit is 0' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $rows = @(Get-ReadinessReport $cfg)
            $failed = @($rows | Where-Object Result -eq 'FAIL' | ForEach-Object Check)
            $failed | Should -Be @('No ISO attached')
            $code | Should -Be 0
        }
        It 'exit 0 when the readiness mocks are all good (no ISO left in the DVD drive)' {
            $global:HVWorld.ReadyMode = $true
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 0
            @($global:HVLines | Where-Object { $_ -match '^FAIL ' }).Count | Should -Be 0
        }
        It 'Hyper-V role Available: Install-WindowsFeature, exit 10, no VM cmdlet at all' {
            Reset-HV -Kind 'blank'
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 10
            Should -Invoke Install-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -contains 'Hyper-V' -and $IncludeManagementTools }
            foreach ($n in 'New-VM', 'Set-VM', 'Set-VMProcessor', 'Add-VMDvdDrive', 'Set-VMDvdDrive', 'Set-VMFirmware', 'New-VMSwitch', 'Set-VMHost', 'Enable-VMMigration', 'Copy-IsoToDataVolume', 'Restart-Computer') {
                Get-HVCallCount $n | Should -Be 0 -Because $n
            }
        }
        It 'role Available with RestartIfNeeded restarts the computer once' {
            Reset-HV -Kind 'blank'
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; RestartIfNeeded = $true }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 10
            Get-HVCallCount 'Restart-Computer' | Should -Be 1
        }
        It 'role RestartPending with nothing else to do: exit 10, nothing changed' {
            Reset-HV -Kind 'ended'
            $global:HVWorld.Hypervisor = $false
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 10
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'a failing step ends with exit 3 and names the step' {
            Mock New-VMSwitch { Add-HVCall 'New-VMSwitch'; throw 'switch refused' }
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 3
            ($global:HVLines | Where-Object { $_ -match 'Step 5 Switch failed: switch refused' }).Count | Should -Be 1
            Get-HVCallCount 'New-VM' | Should -Be 0
        }
        It 'a network card that does not exist stops the run before the YES prompt' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('NoSuchNic') }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 1
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'a network card already used by another switch is refused' {
            $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'Other'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Intel X710 #1') })
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $code = [int]@(Invoke-Setup $cfg)[-1]
            $code | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'a switch of this name that is not External stops the run' {
            $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'ExtSwitch'; SwitchType = 'Internal'; NetAdapterInterfaceDescriptions = @() })
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            [int]@(Invoke-Setup $cfg)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'a TargetVersion the host cannot make stops the run before any change' {
            $global:HVWorld.Versions = @('8.0', '9.0')
            $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            [int]@(Invoke-Setup $cfg)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }

    Context 'Copy-IsoToDataVolume (the real function, real files)' {
        BeforeEach {
            # the script's own copy function, not the mock: reload it from the script text
            $text = Get-Content -LiteralPath $script:ScriptPath -Raw
            $m = [regex]::Match($text, '(?s)function Copy-IsoToDataVolume \{.*?\r?\n\}\r?\n')
            $m.Success | Should -BeTrue
            $script:RealCopy = [scriptblock]::Create($m.Value.Replace('function Copy-IsoToDataVolume', 'function Copy-IsoReal'))
            . $script:RealCopy
            $script:IsoDir = Join-Path $TestDrive 'iso-target'
            if (Test-Path -LiteralPath $script:IsoDir) { [System.IO.Directory]::Delete($script:IsoDir, $true) }
            $script:Cfg2 = [pscustomobject]@{ IsoDir = $script:IsoDir }
        }
        It 'copies the ISO into IsoDir, leaves no .partial file and returns the target' {
            $t = Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso
            $t | Should -Be (Join-Path $script:IsoDir 'WS2022.iso')
            Test-Path $t | Should -BeTrue
            (Get-Item $t).Length | Should -Be (Get-Item $script:Iso).Length
            @(Get-ChildItem $script:IsoDir -Filter '*.partial').Count | Should -Be 0
        }
        It 'a second call with the same file copies nothing again' {
            $null = Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso
            $stamp = (Get-Item (Join-Path $script:IsoDir 'WS2022.iso')).LastWriteTimeUtc
            Start-Sleep -Milliseconds 50
            $null = Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso
            (Get-Item (Join-Path $script:IsoDir 'WS2022.iso')).LastWriteTimeUtc | Should -Be $stamp
        }
        It 'a different file of the same name in IsoDir throws' {
            $null = [System.IO.Directory]::CreateDirectory($script:IsoDir)
            [IO.File]::WriteAllBytes((Join-Path $script:IsoDir 'WS2022.iso'), (New-Object byte[] (3MB)))
            { Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso } | Should -Throw '*already exists*'
        }
        It 'a source that is already in IsoDir is returned as it is' {
            $null = [System.IO.Directory]::CreateDirectory($script:IsoDir)
            $p = New-HVIso -Dir $script:IsoDir -Name 'in.iso'
            Copy-IsoReal -Cfg $script:Cfg2 -Source $p | Should -Be $p
        }
    }
}

# =====================================================================================
Describe 'S3 READY TO MOVE' {
    BeforeAll { $global:HVMeasure['S3rows'] = 0; $global:HVMeasure['S3pass'] = 0; $global:HVMeasure['S3bad'] = 0 }
    BeforeEach {
        Reset-HV -Kind 'ended'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers.json'
        Install-HVMocks
        $script:Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
    }
    AfterAll {
        [Console]::WriteLine("MEASURE S3: rows = $($global:HVMeasure['S3rows']); PASS on ready VM = $($global:HVMeasure['S3pass']) of 12; FAIL+WARN on broken VM = $($global:HVMeasure['S3bad']) of 12")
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
        $pass | Should -Be 12 -Because (($rows | Where-Object Result -ne 'PASS' | ForEach-Object { "$($_.No) $($_.Check) $($_.Result) $($_.Detail)" }) -join ' | ')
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
    It 'CheckReady through Invoke-HyperVNode returns 0 on a ready host and changes nothing' {
        $out = @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true; SwitchName = 'ExtSwitch'; MigrationNetwork = '10.10.50.0/24' })
        $out[0] | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'CheckReady when Hyper-V is not running is exit 1' {
        Reset-HV -Kind 'blank'
        @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true })[0] | Should -Be 1
    }
    It 'CheckReady together with PrepareMove is refused' {
        @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true; PrepareMove = [switch]$true })[0] | Should -Be 1
    }

    Context 'PrepareMove' {
        BeforeEach {
            $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\WS2022.iso'; ControllerNumber = 0; ControllerLocation = 1 })
        }
        It 'with -Apply removes the ISO and puts the disk first when the VM is off' {
            $cfg = New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }
            $code = [int]@(Invoke-PrepareMove $cfg)[-1]
            Should -Invoke Set-VMDvdDrive -Times 1 -Exactly -ParameterFilter { $ControllerNumber -eq 0 -and $ControllerLocation -eq 1 -and -not $Path }
            Should -Invoke Set-VMFirmware -Times 1 -Exactly -ParameterFilter { $null -ne $FirstBootDevice }
            $code | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 1
        }
        It 'without YES -PrepareMove -Apply changes nothing and returns 2' {
            $global:HVDefaultAnswer = 'no'
            $cfg = New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }
            [int]@(Invoke-PrepareMove $cfg)[-1] | Should -Be 2
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'a running VM keeps its boot order' {
            $global:HVWorld.VM.State = 'Running'
            $cfg = New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }
            $null = Invoke-PrepareMove $cfg
            Get-HVCallCount 'Set-VMDvdDrive' | Should -Be 1
            Get-HVCallCount 'Set-VMFirmware' | Should -Be 0
        }
        It 'without -Apply it changes nothing and returns 0' {
            $cfg = New-HVCfg
            [int]@(Invoke-PrepareMove $cfg)[-1] | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'no VM of that name: exit 1' {
            $global:HVWorld.VM = $null
            [int]@(Invoke-PrepareMove (New-HVCfg -Extra @{ Apply = $true }))[-1] | Should -Be 1
        }
    }
}

# =====================================================================================
Describe 'S4 SAFE TO RUN AGAIN' {
    BeforeAll { $global:HVMeasure['S4changes'] = 0 }
    BeforeEach {
        Reset-HV -Kind 'ended'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers.json'
        Install-HVMocks
    }
    AfterAll {
        [Console]::WriteLine("MEASURE S4: changing calls on rerun = $($global:HVMeasure['S4changes']) (target 0)")
    }

    It 'Apply on a host in the end state: zero changing calls, no question, exit from the readiness report' {
        $cfg = New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }
        $out = @(Invoke-Setup $cfg)
        $out.Count | Should -Be 1
        $changes = @(Get-HVChangeCalls)
        $global:HVMeasure['S4changes'] += $changes.Count
        $changes.Count | Should -Be 0 -Because ($changes -join ', ')
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        $out[0] | Should -Be 0
    }
    It 'a broken VM still ends the setup with exit 0 (report informational), no change' {
        $global:HVWorld.VM.Version = '12.0'
        $cfg = New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }
        $out = @(Invoke-Setup $cfg)
        $global:HVMeasure['S4changes'] += @(Get-HVChangeCalls).Count
        $out[0] | Should -Be 0 -Because 'the readiness report is informational in setup mode'
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'through Invoke-HyperVNode -Apply with a settings file: zero changing calls, exit 0' {
        $json = Join-Path $TestDrive 'cfg.json'
        '{ "SwitchName": "ExtSwitch", "NetAdapterName": ["Port1"], "MigrationNetwork": "10.10.50.0/24" }' | Set-Content -LiteralPath $json
        $out = @(Invoke-HyperVNode -Bound @{ Apply = [switch]$true; ConfigFile = $json })
        $global:HVMeasure['S4changes'] += @(Get-HVChangeCalls).Count
        $out[0] | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'running twice in a row is the same: both runs change nothing' {
        $cfg = New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }
        $a = [int]@(Invoke-Setup $cfg)[-1]
        $b = [int]@(Invoke-Setup $cfg)[-1]
        $a | Should -Be $b
        $global:HVMeasure['S4changes'] += @(Get-HVChangeCalls).Count
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a complete first run followed by a second run: the second run changes nothing' {
        Reset-HV -Kind 'running'
        $global:HVWorld.ReadyMode = $true
        $iso = New-HVIso -Dir $TestDrive
        # the data volume appears once the first run has formatted it
        Mock Format-Volume {
            Add-HVCall 'Format-Volume'
            $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'Fixed'; Size = 7000000000000; FileSystem = 'NTFS'; FileSystemLabel = 'HyperV-Data' }
            $global:HVWorld.LetterDisk['V'] = 1
            $global:HVWorld.Disks[1].PartitionStyle = 'GPT'
            $global:HVWorld.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic' })
        }
        $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $iso; MigrationNetwork = '10.10.50.0/24' }
        [int]@(Invoke-Setup $cfg)[-1] | Should -Be 0
        $before = @(Get-HVChangeCalls).Count
        $before | Should -BeGreaterThan 0
        $null = Invoke-Setup $cfg
        @(Get-HVChangeCalls).Count | Should -Be $before
        $global:HVMeasure['S4changes'] += (@(Get-HVChangeCalls).Count - $before)
    }
    It 'an existing VM is kept as it is even when the ISO file is gone' {
        # was a defect (the ISO was checked although the VM exists); the script now checks it only when the VM is built
        $json = Join-Path $TestDrive 'cfg2.json'
        '{ "SwitchName": "ExtSwitch", "NetAdapterName": ["Port1"], "MigrationNetwork": "10.10.50.0/24", "IsoPath": "D:\\gone\\WS2022.iso" }' | Set-Content -LiteralPath $json
        $out = @(Invoke-HyperVNode -Bound @{ Apply = [switch]$true; ConfigFile = $json })
        $out[0] | Should -Be 0
    }
}

# =====================================================================================
Describe 'Way 1: the questions (wizard)' {
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers.json'
        if (Test-Path $global:HVAnswersPath) { [System.IO.File]::Delete($global:HVAnswersPath) }
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = New-HVCfg -Extra @{ Apply = $true }
        # the wizard asks everything the command line did not give
        $script:Cfg = New-NodeConfig -Values ([ordered]@{ Apply = $true })
        $script:Cfg.Source = 'questions'
    }

    It 'fills the settings from the answers, saves them and makes the changes' {
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
        $code = [int]@(Invoke-Setup $script:Cfg)[-1]
        $global:HVAnswers.Count | Should -Be 0 -Because 'every queued answer was used'
        $global:HVPrompts.Count | Should -Be 14
        $script:Cfg.DriveLetter | Should -Be 'V'
        $script:Cfg.VolumeLabel | Should -Be 'HyperV-Data'
        $script:Cfg.MaxMigrations | Should -Be 2
        $script:Cfg.SwitchName | Should -Be 'ExtSw'
        @($script:Cfg.NetAdapterName) | Should -Be @('Port1')
        $script:Cfg.VMName | Should -Be 'VM01'
        $script:Cfg.CpuCount | Should -Be 4
        $script:Cfg.MemoryGB | Should -Be 8
        $script:Cfg.DiskGB | Should -Be 127
        $script:Cfg.GuestOS | Should -Be 'Windows'
        $script:Cfg.TargetVersion | Should -Be '10.0'
        $script:Cfg.IsoPath | Should -Be $script:Iso
        Test-Path $global:HVAnswersPath | Should -BeTrue
        $saved = Get-Content -LiteralPath $global:HVAnswersPath -Raw | ConvertFrom-Json
        $saved.SwitchName | Should -Be 'ExtSw'
        @($saved.NetAdapterName) | Should -Be @('Port1')
        $saved.IsoPath | Should -Be $script:Iso
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
        Get-HVCallCount 'New-VMSwitch' | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSw' }
        $code | Should -Be 0
    }
    It 'a prompt shows the default in brackets' {
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
        $null = Invoke-Setup $script:Cfg
        ($global:HVPrompts | Where-Object { $_ -match 'Drive letter.*\[V\]' }).Count | Should -Be 1
        ($global:HVPrompts | Where-Object { $_ -match 'Live migrations at the same time \[2\]' }).Count | Should -Be 1
        ($global:HVPrompts | Where-Object { $_ -match 'virtual switch.*\(Enter cancels\)' }).Count | Should -Be 1
    }
    It 'typed answers replace the defaults (letter, label, memory, Linux, version 9.0)' {
        Enable-HVMarking
        Set-HVAnswers @('w', 'Data 2', '', '3', 'ExtSw', 'Web1', '8', '16', '200', 'Linux', '', '9.0', $script:Iso, 'YES')
        $null = Invoke-Setup $script:Cfg
        $script:Cfg.DriveLetter | Should -Be 'W'
        $script:Cfg.VolumeLabel | Should -Be 'Data 2'
        $script:Cfg.MaxMigrations | Should -Be 3
        $script:Cfg.VMName | Should -Be 'Web1'
        $script:Cfg.CpuCount | Should -Be 8
        $script:Cfg.MemoryGB | Should -Be 16
        $script:Cfg.DiskGB | Should -Be 200
        $script:Cfg.GuestOS | Should -Be 'Linux'
        $script:Cfg.TargetVersion | Should -Be '9.0'
        Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'Web1' -and $Version -eq '9.0' }
        Should -Invoke Format-Volume -Times 1 -Exactly -ParameterFilter { $Partition.DriveLetter -eq 'W' -and $NewFileSystemLabel -eq 'Data 2' }
    }
    It 'a required question answered with Enter: exit 2, zero changes, no YES prompt' {
        Set-HVAnswers @('', '', '', '', '')   # the 5th question is the switch name: required, no default
        $code = [int]@(Invoke-Setup $script:Cfg)[-1]
        $code | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 5
        Test-Path $global:HVAnswersPath | Should -BeFalse
    }
    It 'an invalid answer, then a valid one, is accepted' {
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'bad|name', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
        $null = Invoke-Setup $script:Cfg
        $script:Cfg.SwitchName | Should -Be 'ExtSw'
        $global:HVPrompts.Count | Should -Be 15
        ($global:HVLines | Where-Object { $_ -match '^WARN SwitchName' }).Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'three invalid answers in a row: exit 1, nothing changed' {
        Set-HVAnswers @('', '', '', '', 'a|b', 'c?d', 'e*f')
        $code = [int]@(Invoke-Setup $script:Cfg)[-1]
        $code | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the marked port is the one used (mark 2: Port2)' {
        Enable-HVMarking @('2', 'Enter')
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
        $null = Invoke-Setup $script:Cfg
        @($script:Cfg.NetAdapterName) | Should -Be @('Port2')
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Port2' }
    }
    It 'an ISO answer that is not a real file is asked again' {
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', (Join-Path $TestDrive 'missing.iso'), $script:Iso, 'YES')
        $null = Invoke-Setup $script:Cfg
        $script:Cfg.IsoPath | Should -Be $script:Iso
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'a TargetVersion above what the host makes is asked again' {
        $global:HVWorld.Versions = @('8.0', '9.0', '10.0')
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '12.0', '10.0', $script:Iso, 'YES')
        $null = Invoke-Setup $script:Cfg
        $script:Cfg.TargetVersion | Should -Be '10.0'
    }
    It 'a value given on the command line is not asked' {
        $c = New-NodeConfig -Values ([ordered]@{ Apply = $true; SwitchName = 'Given'; VMName = 'GivenVM'; IsoPath = $script:Iso })
        $c.Source = 'questions'
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', '', '', '', '', '', '', 'YES')
        $null = Invoke-Setup $c
        ($global:HVPrompts | Where-Object { $_ -match 'virtual switch' }).Count | Should -Be 0
        ($global:HVPrompts | Where-Object { $_ -match 'Name of the VM' }).Count | Should -Be 0
        ($global:HVPrompts | Where-Object { $_ -match 'installation ISO' }).Count | Should -Be 0
        Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'GivenVM' -and $SwitchName -eq 'Given' }
    }
    It 'the answers saved by the wizard are read back by Read-ConfigFile with the same values' {
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
        $null = Invoke-Setup $script:Cfg
        $r = Read-ConfigFile -Path $global:HVAnswersPath
        $r.Error | Should -BeExactly ''
        $r.Values.SwitchName | Should -Be 'ExtSw'
        @($r.Values.NetAdapterName) | Should -Be @('Port1')
        $r.Values.TargetVersion | Should -Be '10.0'
        $r.Values.IsoPath | Should -Be $script:Iso
        $r.Values.MaxMigrations | Should -Be 2
        $r.Values.RestartIfNeeded | Should -BeFalse
    }
    It 'a blank host (Hyper-V not installed) asks RestartIfNeeded, installs the role and exits 10' {
        Reset-HV -Kind 'blank'
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'n', 'YES')
        $code = [int]@(Invoke-Setup $script:Cfg)[-1]
        $code | Should -Be 10
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 0
        Test-Path $global:HVAnswersPath | Should -BeTrue
    }
    It 'Cancel at the YES prompt: exit 2, zero changes (<Answer>)' -ForEach @(
        @{ Answer = 'no' }, @{ Answer = '' }, @{ Answer = 'yes' }, @{ Answer = 'Y' }
    ) {
        Enable-HVMarking
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, $Answer)
        $code = [int]@(Invoke-Setup $script:Cfg)[-1]
        $code | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Cancel at the YES prompt' {
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers.json'
        Install-HVMocks
    }
    It 'file-mode settings and the answer <Answer>: exit 2, zero changing calls' -ForEach @(
        @{ Answer = 'NO' }, @{ Answer = '' }, @{ Answer = 'yes' }, @{ Answer = ' ' }
    ) {
        $iso = New-HVIso -Dir $TestDrive
        $global:HVDefaultAnswer = $Answer
        $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $iso }
        $out = @(Invoke-Setup $cfg)
        $out[0] | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 1
    }
    It 'YES with spaces around it is accepted' {
        $iso = New-HVIso -Dir $TestDrive
        $global:HVDefaultAnswer = '  YES  '
        $cfg = New-HVCfg -Extra @{ Apply = $true; IsoPath = $iso }
        $null = Invoke-Setup $cfg
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
}

# =====================================================================================
Describe 'Way 2: the JSON settings file' {
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers-none.json'
        Install-HVMocks
    }

    Context 'Read-ConfigFile' {
        It 'loads the shipped HyperV-Node.example.json without error' {
            $r = Read-ConfigFile -Path (Join-Path $script:Root 'HyperV-Node.example.json')
            $r.Error | Should -BeExactly ''
            $r.Values.DriveLetter | Should -Be 'V'
            $r.Values.MaxMigrations | Should -Be 2
            $r.Values.TargetVersion | Should -Be '10.0'
            $r.Values.DiskNumber | Should -Be -1
            $r.Values.Keys | Should -Not -Contain 'SwitchName' -Because 'an empty value takes the default'
            $r.Values.Keys | Should -Not -Contain '_note'
        }
        It 'an unknown key is an error naming the key' {
            $p = Join-Path $TestDrive 'u.json'; '{ "Foo": 1 }' | Set-Content $p
            $r = Read-ConfigFile -Path $p
            $r.Error | Should -Match "unknown setting 'Foo'"
            $r.Values | Should -BeNullOrEmpty
        }
        It 'broken JSON is an error that mentions \\' {
            $p = Join-Path $TestDrive 'b.json'; '{ "SwitchName": "x", ' | Set-Content $p
            $r = Read-ConfigFile -Path $p
            $r.Error | Should -Match 'not valid JSON'
            $r.Error | Should -Match ([regex]::Escape('\\'))
        }
        It 'an invalid path escape (a single backslash) is broken JSON too' {
            $p = Join-Path $TestDrive 'b2.json'; '{ "IsoPath": "D:\ISO\x.iso" }' | Set-Content $p
            (Read-ConfigFile -Path $p).Error | Should -Match 'not valid JSON'
        }
        It 'a missing file is an error' {
            (Read-ConfigFile -Path (Join-Path $TestDrive 'nope.json')).Error | Should -Match 'was not found'
        }
        It 'numeric TargetVersion <Raw> becomes <Out>' -ForEach @(
            @{ Raw = '10'; Out = '10.0' }, @{ Raw = '10.0'; Out = '10.0' }, @{ Raw = '9'; Out = '9.0' }, @{ Raw = '12'; Out = '12.0' }, @{ Raw = '"11.0"'; Out = '11.0' }
        ) {
            $p = Join-Path $TestDrive 't.json'; "{ `"TargetVersion`": $Raw }" | Set-Content $p
            $r = Read-ConfigFile -Path $p
            $r.Error | Should -BeExactly ''
            $r.Values.TargetVersion | Should -BeExactly $Out
        }
        It 'a bad value is an error naming the setting' {
            $p = Join-Path $TestDrive 'v.json'; '{ "MaxMigrations": 99, "TargetVersion": 13 }' | Set-Content $p
            $r = Read-ConfigFile -Path $p
            $r.Error | Should -Match 'MaxMigrations'
            $r.Error | Should -Match 'TargetVersion'
        }
        It 'keys that start with _ are notes, empty values are skipped, NetAdapterName may be a list' {
            $p = Join-Path $TestDrive 'n.json'
            '{ "_x": "note", "SwitchName": "", "NetAdapterName": ["Port1","Port2"], "RestartIfNeeded": true, "MigrationNetwork": "10.10.50.9/24" }' | Set-Content $p
            $r = Read-ConfigFile -Path $p
            $r.Error | Should -BeExactly ''
            @($r.Values.NetAdapterName) | Should -Be @('Port1', 'Port2')
            $r.Values.RestartIfNeeded | Should -BeTrue
            $r.Values.MigrationNetwork | Should -Be '10.10.50.0/24'
            $r.Values.Keys | Should -Not -Contain 'SwitchName'
        }
        It 'Read-ConfigFile no longer checks the ISO file, only cleans the path, and has no -SkipIso' {
            $p = Join-Path $TestDrive 'i.json'; '{ "IsoPath": "  \"D:\\gone.iso\" ", "SwitchName": "S", "DiskUniqueId": "UID-X" }' | Set-Content $p
            $r = Read-ConfigFile -Path $p
            $r.Error | Should -BeExactly ''
            $r.Values.IsoPath | Should -Be 'D:\gone.iso'
            $r.Values.SwitchName | Should -Be 'S'
            $r.Values.DiskUniqueId | Should -Be 'UID-X'
            (Get-Command Read-ConfigFile).Parameters.ContainsKey('SkipIso') | Should -BeFalse
        }
    }

    Context 'Resolve-Config' {
        It 'the command line value wins over the file value, the rest comes from the file' {
            $p = Join-Path $TestDrive 'r.json'
            '{ "SwitchName": "FromFile", "VMName": "FileVM", "CpuCount": 6 }' | Set-Content $p
            $r = Resolve-Config -Bound @{ ConfigFile = $p; SwitchName = 'FromCmd'; CpuCount = 2 }
            $r.Code | Should -Be 0
            $r.Cfg.SwitchName | Should -Be 'FromCmd'
            $r.Cfg.CpuCount | Should -Be 2
            $r.Cfg.VMName | Should -Be 'FileVM'
            $r.Cfg.Source | Should -Be "file $p"
        }
        It 'without a file the defaults apply and, with -Apply and no saved answers, the source is the questions' {
            $r = Resolve-Config -Bound @{ Apply = [switch]$true }
            $r.Code | Should -Be 0
            $r.Cfg.Source | Should -Be 'questions'
            $r.Cfg.VMName | Should -Be 'VM01'
        }
        It 'without -Apply the questions are not offered' {
            $r = Resolve-Config -Bound @{}
            $r.Cfg.Source | Should -Match 'questions come with -Apply'
        }
        It 'a bad file stops with code 1' {
            $p = Join-Path $TestDrive 'bad.json'; '{ "Zed": 1 }' | Set-Content $p
            (Resolve-Config -Bound @{ ConfigFile = $p }).Code | Should -Be 1
        }
        It 'a MigrationNetwork on the command line is normalized, a bad one stops with code 1' {
            (Resolve-Config -Bound @{ MigrationNetwork = '10.10.50.17/24' }).Cfg.MigrationNetwork | Should -Be '10.10.50.0/24'
            (Resolve-Config -Bound @{ MigrationNetwork = 'lan' }).Code | Should -Be 1
        }
        It 'an IsoPath on the command line that is not a file is not checked here (code 0)' {
            (Resolve-Config -Bound @{ IsoPath = (Join-Path $TestDrive 'none.iso') }).Code | Should -Be 0
        }
        It 'saved answers: used for -CheckReady without asking' {
            $p = Join-Path $TestDrive 'saved.json'; '{ "SwitchName": "Saved" }' | Set-Content $p
            $global:HVAnswersPath = $p
            $r = Resolve-Config -Bound @{ CheckReady = [switch]$true }
            $r.Cfg.SwitchName | Should -Be 'Saved'
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'saved answers with -Apply: asked once, Enter uses them, n does not' {
            $p = Join-Path $TestDrive 'saved2.json'; '{ "SwitchName": "Saved" }' | Set-Content $p
            $global:HVAnswersPath = $p
            Set-HVAnswers @('')
            $r = Resolve-Config -Bound @{ Apply = [switch]$true }
            $r.Cfg.SwitchName | Should -Be 'Saved'
            $r.Cfg.Source | Should -Match 'saved answers'
            Set-HVAnswers @('n')
            $r = Resolve-Config -Bound @{ Apply = [switch]$true }
            $r.Cfg.SwitchName | Should -Be ''
            $r.Cfg.Source | Should -Be 'questions'
        }
    }

    Context 'Invoke-HyperVNode with -ConfigFile' {
        It 'SwitchName missing on a running host where the switch is absent: exit 1, Missing setting' {
            $iso = New-HVIso -Dir $TestDrive
            $p = Join-Path $TestDrive 'ms.json'
            (@{ NetAdapterName = @('Port1'); IsoPath = $iso } | ConvertTo-Json) | Set-Content $p
            $out = @(Invoke-HyperVNode -Bound @{ Apply = [switch]$true; ConfigFile = $p })
            $out[0] | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match 'Missing setting' -and $_ -match 'SwitchName' }).Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'IsoPath and NetAdapterName missing: both are named' {
            $p = Join-Path $TestDrive 'ms2.json'; '{ "SwitchName": "ExtSwitch" }' | Set-Content $p
            $out = @(Invoke-HyperVNode -Bound @{ Apply = [switch]$true; ConfigFile = $p })
            $out[0] | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match 'Missing setting.*NetAdapterName.*IsoPath' }).Count | Should -Be 1
        }
        It 'a complete file: only the YES is asked, and the VM is built' {
            $iso = New-HVIso -Dir $TestDrive
            $p = Join-Path $TestDrive 'full.json'
            (@{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $iso; VMName = 'FileVM' } | ConvertTo-Json) | Set-Content $p
            $out = @(Invoke-HyperVNode -Bound @{ Apply = [switch]$true; ConfigFile = $p })
            $out.Count | Should -Be 1
            $out[0] | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 1
            Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'FileVM' }
        }
        It 'Apply on a blank host with a complete file: installs the role and exits 10' {
            Reset-HV -Kind 'blank'
            $iso = New-HVIso -Dir $TestDrive
            $p = Join-Path $TestDrive 'blank.json'
            (@{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $iso } | ConvertTo-Json) | Set-Content $p
            $out = @(Invoke-HyperVNode -Bound @{ Apply = [switch]$true; ConfigFile = $p })
            $out[0] | Should -Be 10
            Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
        }
        It 'Apply on a blank host with a file that lacks SwitchName, NetAdapterName and IsoPath: exit 1 before Hyper-V is installed' {
            Reset-HV -Kind 'blank'
            $p = Join-Path $TestDrive 'empty.json'; '{ }' | Set-Content $p
            $out = @(Invoke-HyperVNode -Bound @{ Apply = [switch]$true; ConfigFile = $p })
            $out[0] | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match 'Missing setting.*SwitchName.*NetAdapterName.*IsoPath' }).Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'not an administrator: exit 1 before anything' {
            Mock Test-IsAdmin { $false }
            @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'a client Windows (ProductType 1) is refused' {
            $global:HVWorld.ProductType = 1
            @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
        }
        It 'virtualization off in the BIOS is refused while Hyper-V is not yet running' {
            Reset-HV -Kind 'blank'
            Mock Get-CimInstance {
                switch ($ClassName) {
                    'Win32_OperatingSystem' { [pscustomobject]@{ Caption = 'WS'; BuildNumber = '20348'; ProductType = 3 } }
                    'Win32_ComputerSystem' { [pscustomobject]@{ Manufacturer = 'Dell Inc.'; Model = 'R'; PartOfDomain = $true; Domain = 'd'; HypervisorPresent = $false } }
                    'Win32_Processor' { [pscustomobject]@{ VirtualizationFirmwareEnabled = $false; SecondLevelAddressTranslationExtensions = $true } }
                }
            }
            @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
        }
    }
}

# =====================================================================================
Describe 'Review round: disk classes, volume states, firewall, VM rollback, restarts' {
    BeforeAll { $script:SavedComputer = $env:COMPUTERNAME; $env:COMPUTERNAME = 'HV-TEST' }
    AfterAll { $env:COMPUTERNAME = $script:SavedComputer }
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers-r.json'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    Context 'disk classes USE / CHOOSE / SKIP' {
        It 'an offline RAW 7 TB SAS disk is never picked: exit 1, zero changes' {
            $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
            $global:HVWorld.Disks[1].IsOffline = $true
            $out = @(Invoke-HyperVNode -Bound @{})
            $out[0] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'an offline RAW RAID disk is SKIP too, also with DiskNumber' {
            $global:HVWorld.Disks[1].IsOffline = $true
            $r = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected @{} -MinBytes 5000000000000
            $r.Do | Should -Be 'SKIP'; $r.Choosable | Should -BeFalse; $r.Reason | Should -Match 'offline'
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; DiskNumber = 1 }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'a RAW SAS disk is CHOOSE: not picked by itself (exit 1), used when DiskNumber points at it' {
            $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
            $r = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected @{} -MinBytes 5000000000000
            $r.Do | Should -Be 'CHOOSE'; $r.Use | Should -BeFalse; $r.Choosable | Should -BeTrue
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'choose one with DiskNumber' }).Count | Should -Be 1
            Reset-HV -Kind 'running'
            $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; DiskNumber = 1 }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 1 }
        }
        It 'a RAID RAW disk is USE and a second USE disk needs DiskNumber' {
            (Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected @{} -MinBytes 5000000000000).Do | Should -Be 'USE'
        }
        It 'Assert-DiskStillSafe accepts a CHOOSE row' {
            $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
            $cfg = New-HVCfg
            $row = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -MinBytes $cfg.MinBytes
            { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Not -Throw
        }
        It 'Assert-DiskStillSafe throws when the disk went offline after the plan' {
            $cfg = New-HVCfg
            $row = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -MinBytes $cfg.MinBytes
            $global:HVWorld.Disks[1].IsOffline = $true
            { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Throw '*changed since the plan*'
        }
    }

    Context 'a V: without a usable file system is a conflict (no automatic format)' {
        BeforeEach { Add-HVEndState -W $global:HVWorld }
        It 'FileSystem <FS>: exit 1, zero changing calls, the manual Format-Volume line is shown' -ForEach @(@{ FS = '' }, @{ FS = 'RAW' }) {
            $global:HVWorld.Volumes['V'].FileSystem = $FS
            (Get-DataVolumeState -Cfg (New-HVCfg) -Protected @{}).State | Should -Be 'conflict'
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'Format-Volume -DriveLetter V -FileSystem NTFS' }).Count | Should -Be 1
        }
        It 'the same in a dry run' {
            $global:HVWorld.Volumes['V'].FileSystem = ''
            @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'the file system check comes before the size check' {
            $global:HVWorld.Volumes['V'].FileSystem = 'FAT32'; $global:HVWorld.Volumes['V'].Size = 1000000000
            (Get-DataVolumeState -Cfg (New-HVCfg) -Protected @{}).Detail | Should -Match 'FAT32'
            $global:HVWorld.Volumes['V'].FileSystem = 'NTFS'
            (Get-DataVolumeState -Cfg (New-HVCfg) -Protected @{}).Detail | Should -Match 'is only'
        }
        It 'on a protected disk it is a conflict' {
            $global:HVWorld.LetterDisk['V'] = 0
            (Get-DataVolumeState -Cfg (New-HVCfg) -Protected (Get-ProtectedDisks -Disks @(Get-Disk))).Detail | Should -Match 'protected disk'
        }
    }

    Context 'Format-Volume retries in Initialize-DataDisk' {
        It 'two failures then success: 3 calls, two sleeps of 5 s, exit 0' {
            $global:HVWorld.FormatFails = 2
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            Get-HVCallCount 'Format-Volume' | Should -Be 3
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 2
        }
        It 'three failures: it throws, exit 3, firewall step not reached' {
            $global:HVWorld.FormatFails = 5
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Format-Volume' | Should -Be 3
            Get-HVCallCount 'New-NetFirewallRule' | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'formatting it failed three times' }).Count | Should -Be 1
        }
        It 'Set-Disk is never called, also for a read-only disk' {
            $global:HVWorld.Disks[1].IsReadOnly = $true
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 1
            Get-HVCallCount 'Set-Disk' | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }

    Context 'read-only disks and DiskUniqueId' {
        It 'a read-only RAW RAID disk is SKIP with a read-only reason, also with DiskNumber' {
            $global:HVWorld.Disks[1].IsReadOnly = $true
            $r = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected @{} -MinBytes 5000000000000
            $r.Do | Should -Be 'SKIP'; $r.Reason | Should -Match 'read-only'
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; DiskNumber = 1 }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'text type: a short value is ok, more than 300 characters is not' {
            $spec = Get-SettingSpec 'DiskUniqueId'
            (Test-SettingValue -Spec $spec -Value 'ABC').Ok | Should -BeTrue
            (Test-SettingValue -Spec $spec -Value ('x' * 301)).Ok | Should -BeFalse
        }
        It 'saved DiskNumber 2 with the UniqueId of another disk: exit 1, zero changes, "disk numbers changed"' {
            $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1), (New-HVDisk -Number 2))
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; DiskNumber = 2; DiskUniqueId = 'UID-1' }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'disk numbers changed' }).Count | Should -Be 1
        }
        It 'the same with the right UniqueId proceeds on disk 2' {
            $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1), (New-HVDisk -Number 2))
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; DiskNumber = 2; DiskUniqueId = 'UID-2' }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 2 }
        }
        It 'DiskNumber given and DiskUniqueId empty: the plan sets it from the picked row' {
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; DiskNumber = 1 }
            $c.DiskUniqueId | Should -BeExactly ''
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            $c.DiskUniqueId | Should -Be 'UID-DATA'
        }
        It 'in wizard mode with DiskNumber given, the UniqueId is saved again after the pick' {
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true; DiskNumber = 1 }); $c.Source = 'questions'
            Enable-HVMarking
            Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            (Get-Content -LiteralPath $global:HVAnswersPath -Raw | ConvertFrom-Json).DiskUniqueId | Should -Be 'UID-DATA'
        }
        It 'the wizard sets DiskUniqueId when the admin picks a disk, and saves it' {
            $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1), (New-HVDisk -Number 2))
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Enable-HVMarking
            Set-HVAnswers @('', '', '2', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            $c.DiskNumber | Should -Be 2
            $c.DiskUniqueId | Should -Be 'UID-2'
            (Get-Content -LiteralPath $global:HVAnswersPath -Raw | ConvertFrom-Json).DiskUniqueId | Should -Be 'UID-2'
            Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 2 }
        }
    }

    Context 'initialise formats the partition object' {
        It 'Format-Volume gets -Partition from New-Partition' {
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $c
            Get-HVCallCount 'Format-Volume:Partition' | Should -Be 1
        }
    }

    Context 'firewall: Test-InboundPortOpen (real function) and check 12' {
        BeforeEach {
            $text = Get-Content -LiteralPath $script:ScriptPath -Raw
            $m = [regex]::Match($text, '(?s)function Test-InboundPortOpen \{.*?\r?\n\}\r?\n')
            $m.Success | Should -BeTrue
            . ([scriptblock]::Create($m.Value.Replace('function Test-InboundPortOpen', 'function Test-InboundPortOpenReal')))
            function global:New-Filter { param($Port, $Action = 'Allow', $Enabled = 'True', $Direction = 'Inbound', $Profile = 'Any')
                [pscustomobject]@{ LocalPort = $Port; Rule = [pscustomobject]@{ Enabled = $Enabled; Direction = $Direction; Action = $Action; Profile = $Profile } } }
        }
        It 'Test-PortInList: <List> has <Port> = <Want>' -ForEach @(
            @{ Port = 6600; List = '6600'; Want = $true }
            @{ Port = 6600; List = @('445', '6000-6700'); Want = $true }
            @{ Port = 6800; List = '6000-6700'; Want = $false }
            @{ Port = 445; List = 'Any'; Want = $false }
            @{ Port = 445; List = @(); Want = $false }
        ) { Test-PortInList -Port $Port -List $List | Should -Be $Want }
        It 'an Allow rule gives open, a range counts' {
            $global:HVWorld.PortFilters = @((New-Filter '6000-6700'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'open'
        }
        It 'no rule, or only a disabled or outbound one, gives closed' {
            $global:HVWorld.PortFilters = @((New-Filter '6600' -Enabled 'False'), (New-Filter '6600' -Direction 'Outbound'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'closed'
            $global:HVWorld.PortFilters = @()
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'closed'
        }
        It 'a Block rule in effect gives blocked even next to an Allow rule' {
            $global:HVWorld.PortFilters = @((New-Filter '6600'), (New-Filter '6500-6700' -Action 'Block'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'blocked'
        }
        It 'Get-LiveFirewallProfiles: none = Domain, categories are mapped' {
            @(Get-LiveFirewallProfiles (New-HVCfg)) | Should -Be @('Domain')
            $global:HVWorld.Profiles = @([pscustomobject]@{ NetworkCategory = 'DomainAuthenticated'; InterfaceAlias = 'a'; InterfaceIndex = 5 }, [pscustomobject]@{ NetworkCategory = 'Private'; InterfaceAlias = 'b'; InterfaceIndex = 5 })
            @(Get-LiveFirewallProfiles (New-HVCfg)) | Should -Be @('Domain', 'Private')
        }
        It 'Test-RuleProfileLive: <Prof> on <Live> = <Want>' -ForEach @(
            @{ Prof = 'Any'; Live = @('Public'); Want = $true }
            @{ Prof = ''; Live = @('Public'); Want = $true }
            @{ Prof = 'Domain, Private'; Live = @('Domain'); Want = $true }
            @{ Prof = 'Public'; Live = @('Domain'); Want = $false }
            @{ Prof = 'Domain'; Live = @('Public', 'Private'); Want = $false }
        ) { Test-RuleProfileLive -Rule ([pscustomobject]@{ Profile = $Prof }) -Live $Live | Should -Be $Want }
        It 'a Block rule for Public only does not block a Domain host' {
            $global:HVWorld.PortFilters = @((New-Filter '6600'), (New-Filter '6600' -Action 'Block' -Profile 'Public'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'open'
        }
        It 'a Block rule for Domain blocks a Domain host; for Public it blocks a Public host' {
            $global:HVWorld.PortFilters = @((New-Filter '6600'), (New-Filter '6600' -Action 'Block' -Profile 'Domain'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'blocked'
            $global:HVWorld.Profiles = @([pscustomobject]@{ NetworkCategory = 'Public'; InterfaceAlias = 'x'; InterfaceIndex = 5 })
            $global:HVWorld.PortFilters = @((New-Filter '6600' -Profile 'Public,Domain'), (New-Filter '6600' -Action 'Block' -Profile 'Public'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'blocked'
        }
        It 'an Allow rule for Private only is closed on a Domain host' {
            $global:HVWorld.PortFilters = @((New-Filter '6600' -Profile 'Private'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'closed'
        }
        It 'the plan warns when a policy ignores local firewall rules' {
            Add-HVEndState -W $global:HVWorld
            $global:HVWorld.FwProfiles = @([pscustomobject]@{ AllowLocalFirewallRules = 'False' })
            $null = Invoke-Setup (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' })
            ($global:HVLines | Where-Object { $_ -match '^WARN 2 Firewall: a domain policy ignores local' }).Count | Should -Be 1
            Reset-HV -Kind 'ended'
            $null = Invoke-Setup (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' })
            ($global:HVLines | Where-Object { $_ -match 'domain policy ignores' }).Count | Should -Be 0
        }
        It 'a Public iDRAC-like card on another interface does not matter: check 12 stays PASS, a Domain-only rule is open' {
            Add-HVEndState -W $global:HVWorld
            $global:HVWorld.Profiles = @(
                [pscustomobject]@{ NetworkCategory = 'DomainAuthenticated'; InterfaceAlias = 'Port1'; InterfaceIndex = 5 },
                [pscustomobject]@{ NetworkCategory = 'Public'; InterfaceAlias = 'iDRAC'; InterfaceIndex = 9 })
            @(Get-LiveFirewallProfiles (New-HVCfg)) | Should -Be @('Domain')
            $global:HVWorld.PortFilters = @((New-Filter '6600' -Profile 'Domain'))
            Test-InboundPortOpenReal -Port 6600 -Cfg (New-HVCfg) | Should -Be 'open'
            @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[11].Result | Should -Be 'PASS'
        }
        It 'the same Public card on the migration/route interface does turn check 12 into WARN' {
            Add-HVEndState -W $global:HVWorld
            $global:HVWorld.Profiles = @([pscustomobject]@{ NetworkCategory = 'Public'; InterfaceAlias = 'Port1'; InterfaceIndex = 5 })
            $r = @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[11]
            $r.Result | Should -Be 'WARN'; $r.Detail | Should -Match 'Port1'
        }
        It 'Get-MigrationInterfaceIndex: the card with an address in MigrationNetwork wins over the default route' {
            $global:HVWorld.Routes = @([pscustomobject]@{ InterfaceIndex = 6 })
            @(Get-MigrationInterfaceIndex (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' })) | Should -Be @(5)
            @(Get-MigrationInterfaceIndex (New-HVCfg)) | Should -Be @(6)
            @(Get-MigrationInterfaceIndex (New-HVCfg -Extra @{ MigrationNetwork = '172.16.0.0/16' })) | Should -Be @(6)
        }
        It 'it asks the ActiveStore for TCP' {
            $null = Test-InboundPortOpenReal -Port 445 -Cfg (New-HVCfg)
            Should -Invoke Get-NetFirewallPortFilter -Times 1 -Exactly -ParameterFilter { $PolicyStore -eq 'ActiveStore' -and $Protocol -eq 'TCP' }
        }
        It 'check 12 is FAIL when 6600 is blocked, naming it' {
            Add-HVEndState -W $global:HVWorld
            $global:HVWorld.PortsBlocked = @(6600)
            $r = @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[11]
            $r.Result | Should -Be 'FAIL'
            $r.Detail | Should -Match 'TCP 6600 blocked'
        }
        It 'a policy that ignores local rules adds a hint to the FAIL' {
            Add-HVEndState -W $global:HVWorld
            $global:HVWorld.PortsClosed = @(445)
            $global:HVWorld.FwProfiles = @([pscustomobject]@{ AllowLocalFirewallRules = 'False' })
            $r = @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[11]
            $r.Result | Should -Be 'FAIL'
            $r.Detail | Should -Match 'domain policy ignores local firewall rules'
            $global:HVWorld.FwProfiles = @([pscustomobject]@{ AllowLocalFirewallRules = 'NotConfigured' })
            @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[11].Detail | Should -Not -Match 'domain policy'
        }
    }

    Context 'check 10 and DestinationHost' {
        BeforeEach { Add-HVEndState -W $global:HVWorld }
        It 'delegation for another host only: WARN when DestinationHost is node9, PASS for node1 (short name compared)' {
            $c9 = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; DestinationHost = 'node9.corp.example' }
            @(Get-ReadinessReport $c9)[9].Result | Should -Be 'WARN'
            $c1 = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; DestinationHost = 'NODE1.other.example' }
            @(Get-ReadinessReport $c1)[9].Result | Should -Be 'PASS'
        }
        It 'an IP as DestinationHost does not filter, and the detail says so' {
            $r = @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; DestinationHost = '10.1.2.3' }))[9]
            $r.Result | Should -Be 'PASS'
            $r.Detail | Should -Match 'address'
        }
        It 'migration entry for one host and cifs entry for another: no host in both = WARN' {
            $global:HVWorld.Delegation = @{ Known = $true; Targets = @('Microsoft Virtual System Migration Service/node1.corp', 'cifs/node2.corp') }
            @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[9].Result | Should -Be 'WARN'
        }
        It 'only the migration service entry (no cifs) is WARN' {
            $global:HVWorld.Delegation = @{ Known = $true; Targets = @('Microsoft Virtual System Migration Service/node1.corp') }
            @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[9].Result | Should -Be 'WARN'
        }
    }

    Context 'a driver VLAN no longer refuses a card' {
        It 'a port with VLAN ID 10 in its driver is accepted: the plan carries on' {
            $global:HVWorld.Vlan = @{ Port1 = '10' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            Get-HVCallCount 'New-VMSwitch' | Should -Be 1
        }
    }

    Context 'switch matching' {
        It 'Get-SwitchState matches the name exactly, from the full list' {
            $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'ExtSwitch2'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() })
            Get-SwitchState (New-HVCfg) | Should -Be 'absent'
            Should -Invoke Get-VMSwitch -ParameterFilter { $null -ne $Name } -Times 0
            $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'ExtSwitch'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() })
            Get-SwitchState (New-HVCfg) | Should -Be 'ready'
        }
    }

    Context 'CPU and memory limits of the plan' {
        It 'CpuCount above the logical processors: exit 1 in a dry run and in an apply, no change' {
            $global:HVWorld.Cpus = 8
            $c = New-HVCfg -Extra @{ IsoPath = $script:Iso; CpuCount = 16 }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 1
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; CpuCount = 16 }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'MemoryGB not less than the physical memory: exit 1' {
            $global:HVWorld.Ram = [int64]64GB
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; MemoryGB = 64 }))[-1] | Should -Be 1
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ IsoPath = $script:Iso; MemoryGB = 100 }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'CpuCount equal to the logical processors and memory below the total are fine' {
            $global:HVWorld.Cpus = 4; $global:HVWorld.Ram = [int64]16GB
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; CpuCount = 4; MemoryGB = 8 }))[-1] | Should -Be 0
            Get-HVCallCount 'New-VM' | Should -Be 1
        }
    }

    Context 'ISO checked in the plan only when the VM is to be built' {
        It 'a bad ISO and no VM: FAIL line, exit 1, in a dry run and in an apply' {
            $bad = Join-Path $TestDrive 'nothere.iso'
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ IsoPath = $bad }))[-1] | Should -Be 1
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $bad }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match '^FAIL 6 ISO' }).Count | Should -Be 2
        }
        It 'a bad ISO through Invoke-HyperVNode with the VM existing: exit 0' {
            Reset-HV -Kind 'ended'
            $out = @(Invoke-HyperVNode -Bound @{ SwitchName = 'ExtSwitch'; MigrationNetwork = '10.10.50.0/24'; IsoPath = 'D:\gone.iso' })
            $out[0] | Should -Be 0
        }
        It 'a bad ISO through Invoke-HyperVNode and no VM: exit 1' {
            $out = @(Invoke-HyperVNode -Bound @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = 'D:\gone.iso' })
            $out[0] | Should -Be 1
        }
    }

    Context 'VM build rollback (Undo-NodeVM)' {
        It 'settings fail: the VM and its VHD are removed, exit 3, the message says everything was removed' {
            Mock Set-VMFirmware { Add-HVCall 'Set-VMFirmware'; throw 'firmware refused' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Should -Invoke Remove-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'VM01' -and $Force }
            Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { "$LiteralPath" -like '*VM01.vhdx' }
            $global:HVWorld.VM | Should -BeNullOrEmpty
            ($global:HVLines | Where-Object { $_ -match 'Step 7 VM failed.*firmware refused.*were removed' }).Count | Should -Be 1
        }
        It 'New-VM itself fails after it made the VM: the VM is removed too' {
            Mock New-VM {
                Add-HVCall 'New-VM'
                $global:HVWorld.VM = [pscustomobject]@{ Name = 'VM01'; Version = '10.0'; State = 'Off' }
                $global:HVWorld.VhdExists = $true
                throw 'new-vm broke'
            }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Remove-VM' | Should -Be 1
            Get-HVCallCount 'Remove-Item' | Should -Be 1
        }
        It 'New-VM fails before anything exists: nothing is removed' {
            Mock New-VM { Add-HVCall 'New-VM'; throw 'no memory' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Remove-VM' | Should -Be 0
            Get-HVCallCount 'Remove-Item' | Should -Be 0
        }
        It 'a VHD that cannot be removed: 5 tries with sleeps of 2 s, and the message names what is left' {
            Mock Set-VMFirmware { Add-HVCall 'Set-VMFirmware'; throw 'firmware refused' }
            $global:HVWorld.VhdStuck = $true
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Remove-Item' | Should -Be 5
            Get-HVCallCount 'Start-Sleep:2' | Should -Be 5
            ($global:HVLines | Where-Object { $_ -match 'Still there, remove by hand.*VM01\.vhdx' }).Count | Should -Be 1
        }
        It 'a VM that cannot be removed is named as left' {
            Mock Set-VMFirmware { Add-HVCall 'Set-VMFirmware'; throw 'firmware refused' }
            Mock Remove-VM { Add-HVCall 'Remove-VM' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            ($global:HVLines | Where-Object { $_ -match 'Still there.*the VM VM01' }).Count | Should -Be 1
        }
    }

    Context 'restarts' {
        BeforeEach { Reset-HV -Kind 'ended'; $global:HVWorld.Hypervisor = $false }
        It 'restart pending, nothing else to do, RestartIfNeeded: asks YES, then restarts' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; RestartIfNeeded = $true; IsoPath = $script:Iso }))[-1] | Should -Be 10
            Get-HVCallCount 'Read-Answer' | Should -Be 1
            ($global:HVPrompts[0]) | Should -Match 'restart Windows now'
            Get-HVCallCount 'Restart-Computer' | Should -Be 1
        }
        It 'without YES there is no restart and the exit is still 10' {
            $global:HVDefaultAnswer = 'no'
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; RestartIfNeeded = $true; IsoPath = $script:Iso }))[-1] | Should -Be 10
            Get-HVCallCount 'Restart-Computer' | Should -Be 0
        }
        It 'without RestartIfNeeded nothing is asked and nothing restarts' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 10
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            Get-HVCallCount 'Restart-Computer' | Should -Be 0
        }
    }

    Context 'Read-Answer in a session that cannot ask' {
        BeforeEach {
            $text = Get-Content -LiteralPath $script:ScriptPath -Raw
            $m = [regex]::Match($text, '(?s)function Read-Answer \{.*?\r?\n\}\r?\n')
            $m.Success | Should -BeTrue
            . ([scriptblock]::Create($m.Value.Replace('function Read-Answer', 'function Read-AnswerReal')))
            Mock Read-Host { throw 'no console' }
        }
        It 'a Read-Host exception gives an empty answer' {
            Read-AnswerReal -Prompt 'x' | Should -BeExactly ''
        }
        It 'the YES prompt then cancels: exit 2, zero changes' {
            Mock Read-Answer { Add-HVCall 'Read-Answer'; Read-AnswerReal -Prompt $Prompt }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 2
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }

    Context 'saved answers belong to a computer' {
        It 'Save-Answers writes _computer' {
            $c = New-HVCfg
            Save-Answers $c
            (Get-Content -LiteralPath $global:HVAnswersPath -Raw | ConvertFrom-Json)._computer | Should -Be 'HV-TEST'
        }
        It 'a saved file of another computer is ignored (CheckReady and Apply, no question), of this one is used' {
            $global:HVAnswersPath = Join-Path $TestDrive 'own.json'
            '{ "_computer": "HV-OTHER", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            $r = Resolve-Config -Bound @{ CheckReady = [switch]$true }
            $r.Cfg.SwitchName | Should -Be ''
            $r = Resolve-Config -Bound @{ Apply = [switch]$true }
            $r.Cfg.Source | Should -Be 'questions'
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            '{ "_computer": "HV-TEST", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be 'Saved'
        }
        It 'Save-Answers writes _serviceTag' {
            Save-Answers (New-HVCfg)
            (Get-Content -LiteralPath $global:HVAnswersPath -Raw | ConvertFrom-Json)._serviceTag | Should -Be 'ABC1234'
        }
        It 'when both sides have a service tag it decides: other tag ignored, same tag used even under another computer name' {
            $global:HVAnswersPath = Join-Path $TestDrive 'tag.json'
            '{ "_computer": "HV-TEST", "_serviceTag": "ZZZ9999", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be ''
            '{ "_computer": "HV-RENAMED", "_serviceTag": "ABC1234", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be 'Saved'
        }
        It 'without a tag on this server the computer name decides' {
            $global:HVWorld.Serial = ''
            $global:HVAnswersPath = Join-Path $TestDrive 'tag2.json'
            '{ "_computer": "HV-OTHER", "_serviceTag": "ZZZ9999", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be ''
            '{ "_computer": "HV-TEST", "_serviceTag": "ZZZ9999", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be 'Saved'
        }
        It 'Get-ServiceTag: placeholder serials give an empty tag, a real one is kept' -ForEach @(
            @{ Serial = 'To Be Filled By O.E.M.'; Want = '' }, @{ Serial = 'System Serial Number'; Want = '' }
            @{ Serial = 'Default string'; Want = '' }, @{ Serial = '0'; Want = '' }, @{ Serial = '00000000'; Want = '' }
            @{ Serial = ''; Want = '' }, @{ Serial = 'None'; Want = '' }, @{ Serial = 'ABC1234'; Want = 'ABC1234' }
        ) {
            $global:HVWorld.Serial = $Serial
            Get-ServiceTag | Should -BeExactly $Want
        }
        It 'a placeholder serial on both sides: the computer name decides' {
            $global:HVWorld.Serial = 'To Be Filled By O.E.M.'
            $global:HVAnswersPath = Join-Path $TestDrive 'ph.json'
            '{ "_computer": "HV-OTHER", "_serviceTag": "To Be Filled By O.E.M.", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be ''
            '{ "_computer": "HV-TEST", "_serviceTag": "To Be Filled By O.E.M.", "SwitchName": "Saved" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be 'Saved'
        }
        It 'Save-Answers writes an empty _serviceTag for a placeholder serial' {
            $global:HVWorld.Serial = 'Default string'
            Save-Answers (New-HVCfg)
            (Get-Content -LiteralPath $global:HVAnswersPath -Raw | ConvertFrom-Json)._serviceTag | Should -BeExactly ''
        }
        It 'a DiskNumber on the command line clears a saved DiskUniqueId' {
            $global:HVAnswersPath = Join-Path $TestDrive 'du.json'
            '{ "_computer": "HV-TEST", "_serviceTag": "ABC1234", "DiskNumber": 1, "DiskUniqueId": "UID-X" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.DiskUniqueId | Should -Be 'UID-X'
            $r = Resolve-Config -Bound @{ CheckReady = [switch]$true; DiskNumber = 2 }
            $r.Cfg.DiskNumber | Should -Be 2
            $r.Cfg.DiskUniqueId | Should -BeExactly ''
            (Resolve-Config -Bound @{ CheckReady = [switch]$true; DiskNumber = 2; DiskUniqueId = 'UID-2' }).Cfg.DiskUniqueId | Should -Be 'UID-2'
        }
        It 'a saved file without _computer is still used' {
            $global:HVAnswersPath = Join-Path $TestDrive 'old.json'
            '{ "SwitchName": "Old" }' | Set-Content -LiteralPath $global:HVAnswersPath
            (Resolve-Config -Bound @{ CheckReady = [switch]$true }).Cfg.SwitchName | Should -Be 'Old'
        }
    }

    Context 'wizard: a drive letter in conflict is asked again' {
        It 'V: is a CD-ROM: the letter is asked again, W is accepted' {
            $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'CD-ROM'; Size = 0; FileSystem = 'UDF'; FileSystemLabel = 'DVD' }
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Enable-HVMarking
            Set-HVAnswers @('', 'W', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            $c.DriveLetter | Should -Be 'W'
            $global:HVAnswers.Count | Should -Be 0
            Get-HVCallCount 'Format-Volume' | Should -Be 1
        }
        It 'three conflicting letters in a row: exit 1, nothing changed' {
            $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'CD-ROM'; Size = 0; FileSystem = 'UDF'; FileSystemLabel = 'DVD' }
            $global:HVWorld.Volumes['W'] = $global:HVWorld.Volumes['V']
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Set-HVAnswers @('', 'W', 'V')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }
}


# =====================================================================================
Describe 'Version 1.2.0: ports, VLAN, modules' {
    BeforeAll { $script:SavedComputer2 = $env:COMPUTERNAME; $env:COMPUTERNAME = 'HV-TEST' }
    AfterAll { $env:COMPUTERNAME = $script:SavedComputer2 }
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers-p.json'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    Context 'Get-PortPlan' {
        It 'orders by PCI location, names Port1..N, leaves out USB and Remote NDIS cards' {
            $W = $global:HVWorld
            $W.Adapters = @(
                (New-HVNic -Name 'Ethernet A' -Index 11 -Desc 'Card A' -Mac '00-00-00-00-00-0A'),
                (New-HVNic -Name 'Ethernet B' -Index 12 -Desc 'Card B' -Mac '00-00-00-00-00-0B'),
                (New-HVNic -Name 'iDRAC' -Index 13 -Desc 'Remote NDIS Compatible Device' -Mac '00-00-00-00-00-0C' -Pnp 'USB\VID_413C'),
                (New-HVNic -Name 'USB Eth' -Index 14 -Desc 'Some USB Ethernet' -Mac '00-00-00-00-00-0D' -Pnp 'USB\VID_0BDA'),
                (New-HVNic -Name 'Ethernet NoHw2' -Index 15 -Desc 'NoHw 2' -Mac '00-00-00-00-00-F2'),
                (New-HVNic -Name 'Ethernet NoHw1' -Index 16 -Desc 'NoHw 1' -Mac '00-00-00-00-00-F1'))
            $W.HwInfo = @(
                [pscustomobject]@{ InterfaceDescription = 'Card A'; SegmentNumber = 0; BusNumber = 5; DeviceNumber = 0; FunctionNumber = 0 },
                [pscustomobject]@{ InterfaceDescription = 'Card B'; SegmentNumber = 0; BusNumber = 2; DeviceNumber = 0; FunctionNumber = 1 })
            $W.IPs = @([pscustomobject]@{ IPAddress = '10.0.0.9'; InterfaceIndex = 12 })
            $W.Vlan = @{ 'Ethernet B' = '20' }
            $W.Switches = @([pscustomobject]@{ Name = 'OldSw'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Card A') })
            $p = @(Get-PortPlan)
            $p.Count | Should -Be 4
            ($p | ForEach-Object Current) | Should -Be @('Ethernet B', 'Ethernet A', 'Ethernet NoHw1', 'Ethernet NoHw2')
            ($p | ForEach-Object Target) | Should -Be @('Port1', 'Port2', 'Port3', 'Port4')
            ($p | ForEach-Object Number) | Should -Be @(1, 2, 3, 4)
            $p[0].Vlan | Should -Be 20; $p[0].IPv4 | Should -Be '10.0.0.9'; $p[0].Location | Should -Be 'PCI 2:0:1'
            $p[1].Bound | Should -Be 'OldSw'; $p[1].Vlan | Should -Be 0
        }
    }

    Context 'step 0 Ports: plan and rename' {
        BeforeEach {
            $W = $global:HVWorld
            $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
        }
        It 'a dry run lists the renaming and changes nothing' {
            @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match "TODO 0 Ports: rename 'Ethernet 1' -> Port1, 'Ethernet 2' -> Port2" }).Count | Should -Be 1
        }
        It 'a host whose ports are already Port1..N: OK line, no rename' {
            Reset-HV -Kind 'running'
            $null = Invoke-Setup (New-HVCfg)
            ($global:HVLines | Where-Object { $_ -match '^OK 0 Ports: Port1, Port2' }).Count | Should -Be 1
            Get-HVCallCount 'Rename-NetAdapter' | Should -Be 0
        }
        It 'apply renames first, before the storage step, in two passes through HVTmp-N' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('1') }))[-1] | Should -Be 0
            $calls = @($global:HVCalls)
            [array]::IndexOf($calls, 'Rename-NetAdapter') | Should -BeLessThan ([array]::IndexOf($calls, 'Initialize-Disk'))
            @($global:HVWorld.Renames) | Should -Be @('Ethernet 1->HVTmp-1', 'Ethernet 2->HVTmp-2', 'HVTmp-1->Port1', 'HVTmp-2->Port2')
            ($global:HVWorld.Adapters | ForEach-Object Name) | Should -Be @('Port1', 'Port2')
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Port1' }
        }
        It 'ports that already carry PortN names keep them (stable numbers), even when the PCI order differs' {
            $W = $global:HVWorld
            $W.Adapters = @((New-HVNic -Name 'Port2' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Port1' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            Get-HVCallCount 'Rename-NetAdapter' | Should -Be 0
            (@($W.Adapters | Where-Object { $_.InterfaceDescription -eq 'Intel X710 #1' }))[0].Name | Should -Be 'Port2'
        }
        It 'a kept PortN name leaves its number out: the others get the free numbers in PCI order' {
            $W = $global:HVWorld
            $W.Adapters = @(
                (New-HVNic -Name 'Port2' -Index 5 -Desc 'Card K' -Mac '00-00-00-00-00-01'),
                (New-HVNic -Name 'Ethernet X' -Index 6 -Desc 'Card X' -Mac '00-00-00-00-00-02'),
                (New-HVNic -Name 'Ethernet Y' -Index 7 -Desc 'Card Y' -Mac '00-00-00-00-00-03'))
            $W.HwInfo = @(
                [pscustomobject]@{ InterfaceDescription = 'Card K'; SegmentNumber = 0; BusNumber = 9; DeviceNumber = 0; FunctionNumber = 0 },
                [pscustomobject]@{ InterfaceDescription = 'Card X'; SegmentNumber = 0; BusNumber = 2; DeviceNumber = 0; FunctionNumber = 0 },
                [pscustomobject]@{ InterfaceDescription = 'Card Y'; SegmentNumber = 0; BusNumber = 4; DeviceNumber = 0; FunctionNumber = 0 })
            $p = @(Get-PortPlan)
            (@($p | Where-Object Card -eq 'Card K'))[0].Target | Should -Be 'Port2'
            (@($p | Where-Object Card -eq 'Card X'))[0].Target | Should -Be 'Port1'
            (@($p | Where-Object Card -eq 'Card Y'))[0].Target | Should -Be 'Port3'
        }
        It 'a port with an empty PCI field sorts by MAC after the others; rows carry Mac, IfIndex, Old, Team, VlanKeyword' {
            $W = $global:HVWorld
            $W.Adapters = @(
                (New-HVNic -Name 'E1' -Index 21 -Desc 'Card P' -Mac '00-00-00-00-00-09'),
                (New-HVNic -Name 'E2' -Index 22 -Desc 'Card Q' -Mac '00-00-00-00-00-01'),
                (New-HVNic -Name 'E3' -Index 23 -Desc 'Card R' -Mac '00-00-00-00-00-05'))
            $W.HwInfo = @(
                [pscustomobject]@{ InterfaceDescription = 'Card P'; SegmentNumber = 0; BusNumber = 3; DeviceNumber = 0; FunctionNumber = 0 },
                [pscustomobject]@{ InterfaceDescription = 'Card Q'; SegmentNumber = 0; BusNumber = 1; FunctionNumber = 0 })
            $W.Team = @([pscustomobject]@{ InterfaceDescription = 'Card R'; Team = 'Team1' })
            $p = @(Get-PortPlan)
            ($p | ForEach-Object Current) | Should -Be @('E1', 'E2', 'E3')
            $p[0].Mac | Should -Be '00-00-00-00-00-09'; $p[0].IfIndex | Should -Be 21; $p[0].Old | Should -BeExactly ''; $p[0].VlanKeyword | Should -Be 'VlanID'
            $p[2].Team | Should -Be 'Team1'
            Get-AdapterProblem -Names @('Port3') -Plan $p -SwitchName 'S' | Should -Match "NIC team 'Team1'"
        }
        It 'renaming keeps a map of old and new names (by MAC) next to the script' {
            $global:HVWorld.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso })
            $m = @(Get-Content -LiteralPath $global:HVMapPath -Raw | ConvertFrom-Json)
            $m.Count | Should -Be 2
            $m[0].Old | Should -Be 'Ethernet 1'; $m[0].New | Should -Be 'Port1'; $m[0].Mac | Should -Be '00-11-22-33-44-01'
            $m[1].Old | Should -Be 'Ethernet 2'
            Get-HVCallCount 'Rename-NetAdapter' | Should -Be 4
        }
        It 'a port that cannot get its new name goes back to its old name with a WARN; the rest goes on' {
            $W = $global:HVWorld
            $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            $W.RenameFail = @('Port2')
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            ($W.Adapters | ForEach-Object Name) | Should -Be @('Port1', 'Ethernet 2')
            ($global:HVLines | Where-Object { $_ -match "^WARN 0 Ports: Ethernet 2 could not be named Port2" }).Count | Should -Be 1
            $m = @(Get-Content -LiteralPath $global:HVMapPath -Raw | ConvertFrom-Json)
            $m.Count | Should -Be 1
            Get-HVCallCount 'New-VM' | Should -Be 1
        }
        It 'a port that cannot even get the temporary name keeps its name with a WARN' {
            $W = $global:HVWorld
            $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            $W.RenameFail = @('HVTmp-1')
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso })
            ($W.Adapters | ForEach-Object Name) | Should -Be @('Ethernet 1', 'Port2')
            ($global:HVLines | Where-Object { $_ -match '^WARN 0 Ports: Ethernet 1 keeps its name' }).Count | Should -Be 1
        }
        It 'a non-port adapter that holds a port name: that port keeps its name with a WARN, nothing is blocked' {
            $global:HVWorld.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            $global:HVWorld.VirtAdapters = @((New-HVNic -Name 'Port1' -Index 40 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-01' -Pnp 'ROOT\VMS_MP'))
            @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match "^WARN 0 Ports: Ethernet 1 keeps its name: 'Port1' is held by" }).Count | Should -Be 1
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('2') }))[-1] | Should -Be 0
            (@($global:HVWorld.Adapters | Where-Object { $_.InterfaceDescription -eq 'Intel X710 #1' }))[0].Name | Should -Be 'Ethernet 1'
            (@($global:HVWorld.Adapters | Where-Object { $_.InterfaceDescription -eq 'Intel X710 #2' }))[0].Name | Should -Be 'Port2'
            $plan = @(Get-PortPlan)
            @(Set-PortRenameHolds -Plan $plan).Count | Should -Be 1
        }
    }

    Context 'choosing ports by number or name' {
        It 'adapters setting: <Raw> -> <Out>' -ForEach @(
            @{ Raw = '1 2'; Out = @('1', '2') }, @{ Raw = '1,2'; Out = @('1', '2') }, @{ Raw = '1;2'; Out = @('1', '2') },
            @{ Raw = 'Port1, Port2'; Out = @('Port1', 'Port2') }, @{ Raw = '2'; Out = @('2') }
        ) {
            $t = Test-SettingValue -Spec (Get-SettingSpec 'NetAdapterName') -Value $Raw
            $t.Ok | Should -BeTrue
            @($t.Value) | Should -Be $Out
        }
        It 'JSON [1,2] is read as the numbers 1 and 2' {
            $p = Join-Path $TestDrive 'ports.json'; '{ "NetAdapterName": [1,2] }' | Set-Content $p
            @((Read-ConfigFile -Path $p).Values.NetAdapterName) | Should -Be @('1', '2')
        }
        It 'Resolve-PortSelection: numbers, new name, present name, old name from the map (by MAC), at most 2' {
            $W = $global:HVWorld
            $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Port2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            $plan = @(Get-PortPlan)
            (Resolve-PortSelection -Tokens @('2') -Plan $plan).Targets | Should -Be @('Port2')
            (Resolve-PortSelection -Tokens @('Port1') -Plan $plan).Targets | Should -Be @('Port1')
            (Resolve-PortSelection -Tokens @('Ethernet 1') -Plan $plan).Targets | Should -Be @('Port1')
            (Resolve-PortSelection -Tokens @('1', 'Port1') -Plan $plan).Targets | Should -Be @('Port1')
            $map = @([pscustomobject]@{ Old = 'Old LAN'; New = 'Port2'; Mac = '00-11-22-33-44-02' })
            (Resolve-PortSelection -Tokens @('Old LAN') -Plan $plan -Map $map).Targets | Should -Be @('Port2')
            (Resolve-PortSelection -Tokens @('Old LAN') -Plan $plan).Error | Should -Match 'not a port'
            (Resolve-PortSelection -Tokens @('9') -Plan $plan).Error | Should -Match 'is not a port of this server'
            $W.Adapters = @($W.Adapters) + (New-HVNic -Name 'Port3' -Index 7 -Desc 'Card3' -Mac '00-11-22-33-44-03')
            (Resolve-PortSelection -Tokens @('1', '2', '3') -Plan @(Get-PortPlan)).Error | Should -Match 'at most 2 ports'
            Get-AdapterProblem -Names @('Port1', 'Port2', 'Port3') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match 'at most 2 ports'
        }
        It 'a current name works before the renaming' {
            $global:HVWorld.Adapters[0].Name = 'Ethernet 1'
            (Resolve-PortSelection -Tokens @('Ethernet 1') -Plan @(Get-PortPlan)).Targets | Should -Be @('Port1')
        }
        It 'an unknown number: FAIL NetAdapterName ... is not a port of this server, exit 1, no change' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('9') }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match "FAIL NetAdapterName: .*is not a port of this server" }).Count | Should -Be 1
        }
        It 'numbers 1 and 2 make a teamed switch on Port1 and Port2' {
            Set-HVOneIp
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('1', '2') })
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $EnableEmbeddedTeaming -eq $true -and $NetAdapterName -contains 'Port1' -and $NetAdapterName -contains 'Port2' }
        }
        It 'with nothing to mark with (no window, no console keys) the wizard gives a FAIL and exit 1, nothing changed, no typed question' {
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Set-HVAnswers @('', '', '', '', 'ExtSw')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'FAIL The ports are marked in a window or a console check list, never typed' }).Count | Should -Be 1
            ($global:HVPrompts | Where-Object { $_ -match 'Ports for the switch' }).Count | Should -Be 0
        }
    }

    Context 'Get-AdapterProblem and the VLAN of the host' {
        It 'refuses a port bound to another switch, allows the switch of the same name' {
            $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'Other'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Intel X710 #1') })
            $plan = @(Get-PortPlan)
            Get-AdapterProblem -Names @('Port1') -Plan $plan -SwitchName 'ExtSwitch' | Should -Match "already used by the virtual switch 'Other'"
            Get-AdapterProblem -Names @('Port1') -Plan $plan -SwitchName 'Other' | Should -BeExactly ''
        }
        It 'refuses chosen ports with different VLAN IDs, accepts the same ID' {
            Set-HVOneIp
            $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '30' }
            Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match 'different VLAN IDs'
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('1', '2') }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '20' }
            Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -BeExactly ''
        }
        It 'unknown port and empty list are refused' {
            Get-AdapterProblem -Names @('Port9') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match 'not a port'
            Get-AdapterProblem -Names @() -Plan @(Get-PortPlan) -SwitchName 'S' | Should -Match 'no port'
        }
        It 'VLAN 20 on the ports: moved to the switch card, then cleared on each port, in this order' {
            Set-HVOneIp
            $global:HVWorld.Vlan = @{ Port1 = '20'; Port2 = '20' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('1', '2') }))[-1] | Should -Be 0
            Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $Access -and $VlanId -eq 20 }
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryKeyword -eq 'VlanID' -and $RegistryValue -eq 0 }
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port2' -and $RegistryKeyword -eq 'VlanID' -and $RegistryValue -eq 0 }
            $c = @($global:HVCalls)
            [array]::IndexOf($c, 'Set-VMNetworkAdapterVlan') | Should -BeGreaterThan ([array]::IndexOf($c, 'New-VMSwitch'))
            [array]::IndexOf($c, 'Set-NetAdapterAdvancedProperty') | Should -BeGreaterThan ([array]::IndexOf($c, 'Set-VMNetworkAdapterVlan'))
            ($global:HVLines | Where-Object { $_ -match '5 Switch: create .*VLAN 20' }).Count | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match '^WARN the host' }).Count | Should -Be 0
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
        }
        It 'VLAN 0: no VLAN call at all' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            Get-HVCallCount 'Set-VMNetworkAdapterVlan' | Should -Be 0
            Get-HVCallCount 'Set-NetAdapterAdvancedProperty' | Should -Be 0
        }
        It 'the host address does not come back: 24 sleeps of 5 s, the switch is removed, the VLAN put back, exit 3' {
            $global:HVWorld.Vlan = @{ Port1 = '20' }
            $global:HVWorld.NoIpBack = $true
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
            Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 20 }
            $global:HVWorld.Vlan['Port1'] | Should -Be '20'
            @($global:HVWorld.Switches).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match "^FAIL Step 5 Switch failed: .*The switch was removed, the ports' VLAN put back and the host's address restored" }).Count | Should -Be 1
            Get-HVCallCount 'New-VM' | Should -Be 0
        }
        It 'Wait-HostNetwork with no address to wait for returns at once' {
            Wait-HostNetwork -Cfg (New-HVCfg) -Ips @() | Should -BeExactly ''
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
        }
    }

    Context 'VMVlanId' {
        It 'int 0..4094: <V> -> <Ok>' -ForEach @(@{ V = '0'; Ok = $true }, @{ V = '4094'; Ok = $true }, @{ V = '4095'; Ok = $false }, @{ V = '-1'; Ok = $false }, @{ V = 'x'; Ok = $false }) {
            (Test-SettingValue -Spec (Get-SettingSpec 'VMVlanId') -Value $V).Ok | Should -Be $Ok
        }
        It 'a VM VLAN of 30 is set on the VM adapter in the VM step' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; VMVlanId = 30 }))[-1] | Should -Be 0
            Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $VMName -eq 'VM01' -and $Access -and $VlanId -eq 30 }
        }
        It 'VMVlanId 0: no VM VLAN call' {
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso })
            Get-HVCallCount 'Set-VMNetworkAdapterVlan' | Should -Be 0
        }
        It 'the VM line of the plan ends with <End>' -ForEach @(@{ V = 0; End = ', no VLAN' }, @{ V = 30; End = ', VLAN 30' }) {
            $null = Invoke-Setup (New-HVCfg -Extra @{ IsoPath = $script:Iso; VMVlanId = $V })
            ($global:HVLines | Where-Object { $_ -match ('7 VM: .*' + [regex]::Escape($End) + '$') }).Count | Should -Be 1
        }
        It 'the wizard asks it after GuestOS and before the version' {
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Enable-HVMarking
            Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', 'Linux', '40', '', $script:Iso, 'YES')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            $c.VMVlanId | Should -Be 40
            $g = @($global:HVPrompts | Where-Object { $_ -match 'Guest OS' }).Count
            $i = [array]::FindIndex(@($global:HVPrompts), [Predicate[object]] { param($x) "$x" -match 'Guest OS' })
            "$($global:HVPrompts[$i + 1])" | Should -Match 'VLAN'
            "$($global:HVPrompts[$i + 2])" | Should -Match 'Destination version'
            Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $VMName -eq 'VM01' -and $VlanId -eq 40 }
        }
        It 'check 7 reads the VM VLAN: PASS names it, FAIL when VMVlanId differs, untagged is named' {
            Add-HVEndState -W $global:HVWorld
            $cfg = { param($v) New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; VMVlanId = $v } }
            $r = @(Get-ReadinessReport (& $cfg 0))
            $r.Count | Should -Be 12
            $r[6].Result | Should -Be 'PASS'; $r[6].Detail | Should -Match 'untagged'
            $global:HVWorld.VMVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 30 })
            $r = @(Get-ReadinessReport (& $cfg 30)); $r[6].Result | Should -Be 'PASS'; $r[6].Detail | Should -Match 'VLAN 30'
            $r = @(Get-ReadinessReport (& $cfg 40)); $r[6].Result | Should -Be 'FAIL'; $r[6].Detail | Should -Match 'expected VLAN 40'
            $r = @(Get-ReadinessReport (& $cfg 0)); $r[6].Result | Should -Be 'PASS'; $r[6].Detail | Should -Match 'VLAN 30'
            $global:HVWorld.VMVlan = @([pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 })
            @(Get-ReadinessReport (& $cfg 30))[6].Result | Should -Be 'FAIL'
        }
    }

    Context 'PowerShell modules' {
        It 'a missing module command: exit 1, the module named, zero changing calls, nothing asked' {
            Hide-HVCommand 'Get-NetRoute'
            $out = @(Invoke-HyperVNode -Bound @{})
            $out[0] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'FAIL PowerShell modules missing on this computer: NetTCPIP \(Get-NetRoute\)' }).Count | Should -Be 1
            Get-HVCallCount 'Get-CimInstance' | Should -Be 0 -Because 'it stops before anything else'
        }
        It 'every command of both lists has a stub (so the other tests are not hit by this check)' {
            foreach ($m in $script:RequiredCommands.Keys) { foreach ($c in $script:RequiredCommands[$m]) { Get-Command -Name $c -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because $c } }
            foreach ($c in $script:HyperVCommands) { Get-Command -Name $c -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because $c }
        }
        It 'a missing Hyper-V command on a host with the role installed: role NoModule, plan step 3 adds the module' {
            Reset-HV -Kind 'ended'
            Hide-HVCommand 'Get-VMNetworkAdapterVlan'
            Get-HyperVRoleState | Should -Be 'NoModule'
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'TODO 3 Hyper-V: add the Hyper-V PowerShell module' }).Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'and with -Apply the Hyper-V-PowerShell feature is installed' {
            Reset-HV -Kind 'ended'
            Hide-HVCommand 'Get-VMNetworkAdapterVlan'
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' })
            Should -Invoke Install-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -contains 'Hyper-V-PowerShell' }
        }
    }
}

# =====================================================================================
Describe 'Round 6: marked ports, VLAN keyword, switch safety' {
    BeforeAll { $script:SavedComputer3 = $env:COMPUTERNAME; $env:COMPUTERNAME = 'HV-TEST' }
    AfterAll { $env:COMPUTERNAME = $script:SavedComputer3 }
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers-r6.json'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Three = {
            $global:HVWorld.Adapters = @($global:HVWorld.Adapters) + (New-HVNic -Name 'Port3' -Index 7 -Desc 'Intel X710 #3' -Mac '00-11-22-33-44-03')
            $global:HVWorld.HwInfo = @($global:HVWorld.HwInfo) + [pscustomobject]@{ InterfaceDescription = 'Intel X710 #3'; SegmentNumber = 0; BusNumber = 1; DeviceNumber = 0; FunctionNumber = 2 }
        }
    }

    Context 'marking the ports (console check list and window)' {
        It 'keys 1, 2, Enter mark Port1 and Port2' {
            $global:HVCanReadKey = $true; Set-HVKeys @('1', '2', 'Enter')
            $r = Show-PortCheckList -Plan @(Get-PortPlan) -Max 2
            $r.Shown | Should -BeTrue; $r.Cancelled | Should -BeFalse
            @($r.Picked) | Should -Be @('Port1', 'Port2')
        }
        It 'a third mark is refused with a WARN; the first two stay' {
            & $script:Three
            $global:HVCanReadKey = $true; Set-HVKeys @('1', '2', '3', 'Enter')
            $r = Show-PortCheckList -Plan @(Get-PortPlan) -Max 2
            @($r.Picked) | Should -Be @('Port1', 'Port2')
            ($global:HVLines | Where-Object { $_ -match '^WARN At most 2 ports' }).Count | Should -Be 1
        }
        It 'pressing a number again unmarks it, so a third port can be marked' {
            & $script:Three
            $global:HVCanReadKey = $true; Set-HVKeys @('1', '2', '2', '3', 'Enter')
            @((Show-PortCheckList -Plan @(Get-PortPlan) -Max 2).Picked) | Should -Be @('Port1', 'Port3')
        }
        It 'Enter with nothing marked warns and goes on asking' {
            $global:HVCanReadKey = $true; Set-HVKeys @('Enter', '2', 'Enter')
            @((Show-PortCheckList -Plan @(Get-PortPlan) -Max 2).Picked) | Should -Be @('Port2')
            ($global:HVLines | Where-Object { $_ -match 'Mark at least one port' }).Count | Should -Be 1
        }
        It 'Esc cancels' {
            $global:HVCanReadKey = $true; Set-HVKeys @('1', 'Esc')
            $r = Show-PortCheckList -Plan @(Get-PortPlan) -Max 2
            $r.Cancelled | Should -BeTrue; $r.Shown | Should -BeTrue
        }
        It 'no console keys, or a port number above 35: not shown' {
            $global:HVCanReadKey = $false
            (Show-PortCheckList -Plan @(Get-PortPlan) -Max 2).Shown | Should -BeFalse
            $global:HVCanReadKey = $true
            $plan = @(Get-PortPlan); $plan[0].Number = 36
            (Show-PortCheckList -Plan $plan -Max 2).Shown | Should -BeFalse
        }
        It 'no desktop: Show-PortDialog is not shown' {
            (Show-PortDialog -Plan @(Get-PortPlan) -Max 2).Shown | Should -BeFalse
        }
        It 'Select-Ports prefers the window, then the console list' {
            Mock Show-PortDialog { @{ Shown = $true; Picked = @('Port2'); Cancelled = $false } }
            @((Select-Ports -Plan @(Get-PortPlan) -Max 2).Picked) | Should -Be @('Port2')
            Get-HVCallCount 'Read-Key' | Should -Be 0
        }
        It 'the wizard takes the marked ports without a typed question (14 prompts)' {
            Set-HVOneIp
            $global:HVCanReadKey = $true; Set-HVKeys @('1', '2', 'Enter')
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            @($c.NetAdapterName) | Should -Be @('Port1', 'Port2')
            $global:HVPrompts.Count | Should -Be 14
            ($global:HVPrompts | Where-Object { $_ -match 'Ports for the switch' }).Count | Should -Be 0
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $EnableEmbeddedTeaming -eq $true }
        }
        It 'the wizard with the window: Esc/Cancel gives exit 2 and nothing changes' {
            Mock Show-PortDialog { @{ Shown = $true; Picked = @(); Cancelled = $true } }
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Set-HVAnswers @('', '', '', '', 'ExtSw')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 2
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'the wizard with the console list: Esc gives exit 2' {
            $global:HVCanReadKey = $true; Set-HVKeys @('Esc')
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Set-HVAnswers @('', '', '', '', 'ExtSw')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 2
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }

    Context 'Get-PortVlanInfo' {
        It 'matches the keyword VlanID, *VlanID (any case) or the display name VLAN ID' {
            $W = $global:HVWorld
            $W.AdvProps = @{
                A = @([pscustomobject]@{ RegistryKeyword = '*VLANID'; DisplayName = 'x'; RegistryValue = @('30') })
                B = @([pscustomobject]@{ RegistryKeyword = 'Odd'; DisplayName = 'VLAN ID'; RegistryValue = @('40') })
                C = @([pscustomobject]@{ RegistryKeyword = 'VlanIDX'; DisplayName = 'Other'; RegistryValue = @('50') })
                D = @([pscustomobject]@{ RegistryKeyword = 'VlanID'; DisplayName = 'VLAN ID'; RegistryValue = @('') })
            }
            $a = Get-PortVlanInfo 'A'; $a.Vlan | Should -Be 30; $a.Keyword | Should -Be '*VLANID'
            $b = Get-PortVlanInfo 'B'; $b.Vlan | Should -Be 40; $b.Keyword | Should -Be 'Odd'
            (Get-PortVlanInfo 'C').Vlan | Should -Be 0
            (Get-PortVlanInfo 'D').Vlan | Should -Be 0
            $n = Get-PortVlanInfo 'None'; $n.Vlan | Should -Be 0; $n.Keyword | Should -Be 'VlanID'
        }
        It 'the driver VLAN is cleared with the keyword that was found' {
            $W = $global:HVWorld
            $W.AdvProps = @{ Port1 = @([pscustomobject]@{ RegistryKeyword = '*VLANID'; DisplayName = 'VLAN ID'; RegistryValue = @('20') }) }
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso })
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryKeyword -eq '*VLANID' -and $RegistryValue -eq 0 }
            Should -Invoke Get-NetAdapterAdvancedProperty -ParameterFilter { $null -ne $Name -and $null -eq $RegistryKeyword }
        }
    }

    Context 'New-NodeSwitch' {
        It 'ports with a host address: the host gets a card, the gateway is tested before, current names are used' {
            $global:HVWorld.Adapters[1].Name = 'Ethernet 2'
            $global:HVWorld.RenameFail = @('Port2')
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('2') }))[-1] | Should -Be 0
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Ethernet 2' }
        }
        It 'host address on the ports: AllowManagementOS, the gateway is pinged before the switch is made' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $AllowManagementOS -eq $true -and $NetAdapterName -contains 'Port1' }
            $c = @($global:HVCalls)
            [array]::IndexOf($c, 'Test-Connection') | Should -BeGreaterThan -1
            [array]::IndexOf($c, 'Test-Connection') | Should -BeLessThan ([array]::IndexOf($c, 'New-VMSwitch'))
        }
        It 'ports without a host address: no host card, and the driver VLAN still goes to 0 (VMs only)' {
            $W = $global:HVWorld
            $W.IPs = @(); $W.Vlan = @{ Port1 = '20' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $AllowManagementOS -eq $false }
            Should -Invoke Set-VMNetworkAdapterVlan -Times 0 -ParameterFilter { $ManagementOS }
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 0 }
            ($global:HVLines | Where-Object { $_ -match 'VLAN 20 moved .* to the VMs only' }).Count | Should -Be 1
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
        }
        It 'no gateway answered before the switch: it is not waited for, a note says so, the step ends OK' {
            $global:HVWorld.GwUp = $false
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'checked by its address only' }).Count | Should -Be 1
            Get-HVCallCount 'Remove-VMSwitch' | Should -Be 0
        }
        It 'the gateway answered before but not after: switch removed, VLAN put back, exit 3, the gateway is named' {
            $global:HVWorld.GwBreaks = $true; $global:HVWorld.Vlan = @{ Port1 = '20' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
            Get-HVCallCount 'Remove-VMSwitch' | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match 'the gateway 10.10.50.1 does not answer' }).Count | Should -Be 1
            $global:HVWorld.Vlan['Port1'] | Should -Be '20'
        }
        It 'Get-HostCardIndex finds vEthernet (<switch>) and a numbered twin' {
            $global:HVWorld.VirtAdapters = @((New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 50 -Desc 'v' -Mac '00-15-5D-00-00-50'), (New-HVNic -Name 'vEthernet (ExtSwitch) 2' -Index 51 -Desc 'v2' -Mac '00-15-5D-00-00-51'), (New-HVNic -Name 'vEthernet (Other)' -Index 52 -Desc 'v3' -Mac '00-15-5D-00-00-52'))
            @(Get-HostCardIndex (New-HVCfg)) | Should -Be @(50, 51)
        }
    }

    Context 'a switch that exists: finishing the VLAN move' {
        BeforeEach {
            Add-HVEndState -W $global:HVWorld
            $global:HVWorld.Vlan = @{ Port1 = '20' }
            $global:HVWorld.HostCards = @([pscustomobject]@{ Name = 'ExtSwitch' })
            $global:HVWorld.VirtAdapters = @((New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 99 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-99' -Pnp 'ROOT\VMS_MP'))
            $global:HVWorld.IPs = @($global:HVWorld.IPs) + [pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 99 }
        }
        It 'a dry run shows TODO finish the VLAN move and changes nothing' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'TODO 5 Switch: finish the VLAN move: VLAN 20 still set in the drivers of Port1' }).Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'apply with a host card: card VLAN, then driver VLAN 0, exit 0' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 0
            Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $ManagementOS -and $VMNetworkAdapterName -eq 'ExtSwitch' -and $VlanId -eq 20 }
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 0 }
            Get-HVCallCount 'New-VMSwitch' | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'VLAN move finished' }).Count | Should -Be 1
        }
        It 'apply without a host card on the switch: only the driver VLAN is cleared' {
            $global:HVWorld.HostCards = @()
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 0
            Get-HVCallCount 'Set-VMNetworkAdapterVlan' | Should -Be 0
            Get-HVCallCount 'Set-NetAdapterAdvancedProperty' | Should -Be 1
        }
        It 'over a remote session: apply refuses (exit 1, no change), a dry run only warns' {
            $global:HVRemote = $true
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match "^WARN 5 Switch: this server's own network" }).Count | Should -Be 1
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'the port selection is not resolved once the switch exists (an old token does not fail)' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; NetAdapterName = @('9') }))[-1] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'FAIL NetAdapterName' }).Count | Should -Be 0
        }
    }

    Context 'remote sessions and the switch step' {
        It 'switch to be made on ports with the host address, over RDP: apply refuses, dry run warns' {
            $global:HVRemote = $true
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ IsoPath = $script:Iso }))[-1] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match "^WARN 5 Switch: this server's own network" }).Count | Should -Be 1
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match "^FAIL 5 Switch: this server's own network" }).Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'ports without a host address are fine over a remote session' {
            $global:HVRemote = $true; $global:HVWorld.IPs = @()
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 0
            Get-HVCallCount 'New-VMSwitch' | Should -Be 1
        }
        It 'Test-RemoteSession is true for the RDP session name (real function)' {
            $text = Get-Content -LiteralPath $script:ScriptPath -Raw
            $m = [regex]::Match($text, '(?s)function Test-RemoteSession \{.*?\r?\n\}\r?\n')
            . ([scriptblock]::Create($m.Value.Replace('function Test-RemoteSession', 'function Test-RemoteSessionReal')))
            $old = $env:SESSIONNAME
            try {
                $env:SESSIONNAME = 'RDP-Tcp#3'; Test-RemoteSessionReal | Should -BeTrue
                $env:SESSIONNAME = 'Console'; Test-RemoteSessionReal | Should -BeFalse
            }
            finally { $env:SESSIONNAME = $old }
        }
    }

    Context 'after the renaming the chosen ports are re-mapped by number' {
        It 'a present name chosen before the renaming ends as the new name on the switch' {
            $W = $global:HVWorld
            $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('Ethernet 2') }))[-1] | Should -Be 0
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Port2' -and $NetAdapterName.Count -eq 1 }
        }
        It 'an old name from the map still finds its port in a later run' {
            $global:HVWorld.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'), (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso })
            $r = Resolve-PortSelection -Tokens @('Ethernet 2') -Plan @(Get-PortPlan) -Map @(Read-PortNameMap)
            $r.Error | Should -BeExactly ''
        }
    }

    Context 'VMVlanId defaults to the ports driver VLAN' {
        It 'file mode: VMVlanId not given -> the ports VLAN with an INFO line, and the VM card gets it' {
            $global:HVWorld.Vlan = @{ Port1 = '20' }
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            $c.VMVlanId | Should -Be 20
            ($global:HVLines | Where-Object { $_ -match '^INFO VMVlanId: VLAN 20 of the ports' }).Count | Should -Be 1
            Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $VMName -eq 'VM01' -and $VlanId -eq 20 }
        }
        It 'file mode: VMVlanId given as 0 stays 0, no INFO line' {
            $global:HVWorld.Vlan = @{ Port1 = '20' }
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; VMVlanId = 0 }
            $null = Invoke-Setup $c
            $c.VMVlanId | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'VMVlanId: VLAN' }).Count | Should -Be 0
            Should -Invoke Set-VMNetworkAdapterVlan -Times 0 -ParameterFilter { $VMName }
        }
        It 'wizard: the ports VLAN is the shown default of the question, Enter keeps it' {
            $global:HVWorld.Vlan = @{ Port1 = '20' }
            $c = New-NodeConfig -Values ([ordered]@{ Apply = $true }); $c.Source = 'questions'
            Enable-HVMarking
            Set-HVAnswers @('', '', '', '', 'ExtSw', '', '', '', '', '', '', '', $script:Iso, 'YES')
            [int]@(Invoke-Setup $c)[-1] | Should -Be 0
            ($global:HVPrompts | Where-Object { $_ -match 'VLAN.*\[20\]' }).Count | Should -Be 1
            $c.VMVlanId | Should -Be 20
        }
        It 'no driver VLAN: the default stays 0' {
            $c = New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }
            $null = Invoke-Setup $c
            $c.VMVlanId | Should -Be 0
        }
    }
}


# =====================================================================================
Describe 'Round 7: address safety, undo, check list keys' {
    BeforeAll { $script:SavedComputer4 = $env:COMPUTERNAME; $env:COMPUTERNAME = 'HV-TEST' }
    AfterAll { $env:COMPUTERNAME = $script:SavedComputer4 }
    BeforeEach {
        Reset-HV -Kind 'running'
        $global:HVAnswersPath = Join-Path $TestDrive 'answers-r7.json'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    Context 'every command of the module lists has a stub' {
        It 'NetTCPIP and DnsClient commands exist' {
            foreach ($c in 'New-NetIPAddress', 'New-NetRoute', 'Get-NetIPInterface', 'Set-NetIPInterface', 'Get-DnsClientServerAddress', 'Set-DnsClientServerAddress') {
                Get-Command -Name $c -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because $c
            }
            $script:RequiredCommands.Keys | Should -Contain 'DnsClient'
            foreach ($c in 'New-NetIPAddress', 'New-NetRoute', 'Set-NetIPInterface', 'Set-DnsClientServerAddress') { $global:HVChangingCmdlets | Should -Contain $c }
        }
        It 'a missing DnsClient command stops the run with exit 1 and the module named' {
            Hide-HVCommand 'Set-DnsClientServerAddress'
            @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match 'DnsClient \(Set-DnsClientServerAddress\)' }).Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
    }

    Context 'Read-PortNameMap with two entries' {
        It 'unrolls the array and an old name of the second entry resolves' {
            $json = '[ { "Old": "LAN A", "New": "Port1", "Mac": "00-11-22-33-44-01" }, { "Old": "LAN B", "New": "Port2", "Mac": "00-11-22-33-44-02" } ]'
            Set-Content -LiteralPath $global:HVMapPath -Value $json
            $m = @(Read-PortNameMap)
            $m.Count | Should -Be 2
            (Resolve-PortSelection -Tokens @('LAN B') -Plan @(Get-PortPlan) -Map $m).Targets | Should -Be @('Port2')
        }
        It 'a missing or broken map file gives an empty map' {
            @(Read-PortNameMap).Count | Should -Be 0
            Set-Content -LiteralPath $global:HVMapPath -Value '{ broken'
            @(Read-PortNameMap).Count | Should -Be 0
        }
    }

    Context 'two chosen ports with an address' {
        It 'Get-AdapterProblem refuses them, one address is fine' {
            $plan = @(Get-PortPlan)
            Get-AdapterProblem -Names @('Port1', 'Port2') -Plan $plan -SwitchName 'S' | Should -Match 'both chosen ports carry an address'
            Set-HVOneIp
            Get-AdapterProblem -Names @('Port1', 'Port2') -Plan @(Get-PortPlan) -SwitchName 'S' | Should -BeExactly ''
        }
        It 'a run with two ports that both carry an address stops: exit 1, no change' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('1', '2') }))[-1] | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'both chosen ports carry an address' }).Count | Should -BeGreaterThan 0
        }
        It 'the port with the address goes first on the switch' {
            $global:HVWorld.IPs = @($global:HVWorld.IPs | Where-Object { [int]$_.InterfaceIndex -ne 5 })
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('1', '2') }))[-1] | Should -Be 0
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName[0] -eq 'Port2' -and $NetAdapterName[1] -eq 'Port1' -and $AllowManagementOS -eq $true }
        }
    }

    Context 'Test-RealAddress' {
        It 'a 169.254 address or a Duplicate/Invalid address is no host address' -ForEach @(
            @{ Ip = '10.1.1.1'; State = 'Preferred'; Want = $true }
            @{ Ip = '10.1.1.1'; State = ''; Want = $true }
            @{ Ip = '169.254.10.4'; State = 'Preferred'; Want = $false }
            @{ Ip = '10.1.1.1'; State = 'Tentative'; Want = $true }
            @{ Ip = '10.1.1.1'; State = 'Deprecated'; Want = $true }
            @{ Ip = '10.1.1.1'; State = 'Duplicate'; Want = $false }
            @{ Ip = '10.1.1.1'; State = 'Invalid'; Want = $false }
        ) { Test-RealAddress ([pscustomobject]@{ IPAddress = $Ip; AddressState = $State }) | Should -Be $Want }
        It 'a port with only 169.254.10.4 has no IPv4 in the plan; two such ports can team without a host card' {
            $global:HVWorld.IPs = @([pscustomobject]@{ IPAddress = '169.254.10.4'; InterfaceIndex = 5 }, [pscustomobject]@{ IPAddress = '169.254.10.5'; InterfaceIndex = 6 })
            $p = @(Get-PortPlan)
            $p[0].IPv4 | Should -BeExactly ''
            Get-AdapterProblem -Names @('Port1', 'Port2') -Plan $p -SwitchName 'S' | Should -BeExactly ''
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso; NetAdapterName = @('1', '2') }))[-1] | Should -Be 0
            Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $AllowManagementOS -eq $false -and $EnableEmbeddedTeaming -eq $true }
        }
        It 'a Duplicate address is left out of the plan, a Tentative or Preferred one kept' {
            $global:HVWorld.IPs = @([pscustomobject]@{ IPAddress = '10.0.0.7'; InterfaceIndex = 5; AddressState = 'Duplicate' }, [pscustomobject]@{ IPAddress = '10.0.0.8'; InterfaceIndex = 6; AddressState = 'Tentative' })
            $p = @(Get-PortPlan)
            $p[0].IPv4 | Should -BeExactly ''; $p[1].IPv4 | Should -Be '10.0.0.8'
        }
        It 'Save-PortIpConfig keeps only real addresses' {
            $W = $global:HVWorld
            $W.IPs = @([pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 5; PrefixLength = 24 }, [pscustomobject]@{ IPAddress = '169.254.1.1'; InterfaceIndex = 5; PrefixLength = 16 })
            $row = [pscustomobject]@{ IPv4 = '10.10.50.5'; IfIndex = 5; Current = 'Port1' }
            $s = @(Save-PortIpConfig -Rows @($row))
            @($s[0].Addresses).Count | Should -Be 1
            $s[0].Addresses[0].Ip | Should -Be '10.10.50.5'; $s[0].Addresses[0].Prefix | Should -Be 24
            $s[0].Gateway | Should -Be '10.10.50.1'
            @($s[0].Dns) | Should -Be @('10.10.50.2')
            $s[0].Dhcp | Should -BeFalse
        }
    }

    Context 'Wait-HostNetwork needs every saved address' {
        It 'one of two addresses on the host card is not enough: 24 sleeps, 120 s, the missing address is named' {
            $W = $global:HVWorld
            $W.VirtAdapters = @((New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 99 -Desc 'v' -Mac '00-15-5D-00-00-99'))
            $W.IPs = @([pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 99 })
            $why = Wait-HostNetwork -Cfg (New-HVCfg) -Ips @('10.10.50.5', '10.10.50.6') -Gateway ''
            $why | Should -Match 'after 120 s'
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
            $global:HVCalls.Clear()
            Wait-HostNetwork -Cfg (New-HVCfg) -Ips @('10.10.50.5') -Gateway '' | Should -BeExactly ''
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 0
        }
    }

    Context 'undoing a failed switch' {
        BeforeEach { $global:HVWorld.Vlan = @{ Port1 = '20' }; $global:HVWorld.NoIpBack = $true; $global:HVWorld.MoveIp = $true }
        It 'the address and the gateway are restored on the port, DNS too (static port); the sentence says so' {
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
            Should -Invoke Remove-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSwitch' }
            Should -Invoke New-NetIPAddress -Times 1 -Exactly -ParameterFilter { $IPAddress -eq '10.10.50.5' -and $InterfaceIndex -eq 5 }
            Should -Invoke New-NetRoute -Times 1 -Exactly -ParameterFilter { $NextHop -eq '10.10.50.1' -and $InterfaceIndex -eq 5 }
            Should -Invoke Set-DnsClientServerAddress -Times 1 -Exactly
            Should -Invoke Set-NetAdapterAdvancedProperty -ParameterFilter { $Name -eq 'Port1' -and $RegistryValue -eq 20 }
            ($global:HVLines | Where-Object { $_ -match "host's address restored on its port" }).Count | Should -Be 1
            ($global:HVLines | Where-Object { $_ -match 'NOT back' }).Count | Should -Be 0
        }
        It 'an address that appears on the 2nd try: one more sleep, no NOT back' {
            $global:HVWorld.NewIpFails = 1
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 25
            Get-HVCallCount 'New-NetIPAddress' | Should -Be 2
            ($global:HVLines | Where-Object { $_ -match 'NOT back' }).Count | Should -Be 0
        }
        It 'an address that never comes back: 6 tries, the sentence says the address is NOT back' {
            $global:HVWorld.NewIpFails = 99
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'New-NetIPAddress' | Should -Be 6
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 30
            ($global:HVLines | Where-Object { $_ -match 'address 10.10.50.5 on Port1 is NOT back' }).Count | Should -Be 1
        }
        It 'a switch that cannot be removed: the sentence says COULD NOT, nothing is restored' {
            Mock Remove-VMSwitch { Add-HVCall 'Remove-VMSwitch'; throw 'busy' }
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            ($global:HVLines | Where-Object { $_ -match 'could NOT be removed \(busy\).*Remove-VMSwitch -Name ' }).Count | Should -Be 1
            Get-HVCallCount 'New-NetIPAddress' | Should -Be 0
            Get-HVCallCount 'Set-DnsClientServerAddress' | Should -Be 0
        }
        It 'a DHCP port gets DHCP back and no DNS written' {
            $global:HVWorld.Dhcp = 'Enabled'
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; IsoPath = $script:Iso }))[-1] | Should -Be 3
            Get-HVCallCount 'Set-NetIPInterface' | Should -BeGreaterThan 0
            Get-HVCallCount 'Set-DnsClientServerAddress' | Should -Be 0
            Get-HVCallCount 'New-NetIPAddress' | Should -Be 0
        }
    }

    Context 'finishing the VLAN move, host card rules' {
        BeforeEach {
            Add-HVEndState -W $global:HVWorld
            $W = $global:HVWorld
            $W.Vlan = @{ Port1 = '20' }
            $W.HostCards = @([pscustomobject]@{ Name = 'ExtSwitch' })
            $W.VirtAdapters = @((New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 99 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-99' -Pnp 'ROOT\VMS_MP'))
            $W.IPs = @($W.IPs) + [pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 99 }
            $W.Routes = @($W.Routes) + [pscustomobject]@{ InterfaceIndex = 99; NextHop = '10.10.50.1'; RouteMetric = 10 }
        }
        It 'a host card that already carries a VLAN: nothing to finish' {
            $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 20 })
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'finish the VLAN move' }).Count | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'the gateway does not come back: the host card is untagged again, the driver VLAN put back, exit 3' {
            $global:HVWorld.GwBreaksOnVlan = $true
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 3
            Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -ParameterFilter { $ManagementOS -and $Untagged }
            $global:HVWorld.Vlan['Port1'] | Should -Be '20'
            Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
            ($global:HVLines | Where-Object { $_ -match "finishing the VLAN move cut the host's network" }).Count | Should -Be 1
        }
        It 'the gateway is tested before the move' {
            $null = Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' })
            $c = @($global:HVCalls)
            [array]::IndexOf($c, 'Test-Connection') | Should -BeLessThan ([array]::IndexOf($c, 'Set-VMNetworkAdapterVlan'))
        }
        It 'over a remote session with no host card on the switch the finish is not refused' {
            $global:HVRemote = $true; $global:HVWorld.HostCards = @(); $global:HVWorld.VirtAdapters = @()
            [int]@(Invoke-Setup (New-HVCfg -Extra @{ Apply = $true; MigrationNetwork = '10.10.50.0/24' }))[-1] | Should -Be 0
            Get-HVCallCount 'Set-NetAdapterAdvancedProperty' | Should -Be 1
        }
        It 'file mode, VMVlanId not given: it is taken from the host card access VLAN with an INFO line' {
            $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 20 })
            $c = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
            $null = Invoke-Setup $c
            $c.VMVlanId | Should -Be 20
            ($global:HVLines | Where-Object { $_ -match "^INFO VMVlanId: VLAN 20 of the host's card on 'ExtSwitch'" }).Count | Should -Be 1
        }
        It 'a given VMVlanId (also 0) is kept' {
            $global:HVWorld.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 20 })
            $c = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; VMVlanId = 0 }
            $null = Invoke-Setup $c
            $c.VMVlanId | Should -Be 0
            ($global:HVLines | Where-Object { $_ -match 'VMVlanId: VLAN' }).Count | Should -Be 0
        }
    }

    Context 'check list keys 1-9 then a-z' {
        BeforeEach {
            $script:Plan12 = @(1..12 | ForEach-Object { [pscustomobject]@{ Number = $_; Target = "Port$_"; Current = "Port$_"; Status = 'Up'; Speed = '10 Gbps'; Vlan = 0; IPv4 = ''; Card = "Card $_" } })
        }
        It 'Get-PortKey: <N> -> <Key>' -ForEach @(@{ N = 1; Key = '1' }, @{ N = 9; Key = '9' }, @{ N = 10; Key = 'a' }, @{ N = 11; Key = 'b' }, @{ N = 35; Key = 'z' }) {
            Get-PortKey $N | Should -BeExactly $Key
        }
        It 'the keys a and B (any case) mark ports 10 and 11' {
            $global:HVCanReadKey = $true; Set-HVKeys @('a', 'B', 'Enter')
            @((Show-PortCheckList -Plan $script:Plan12 -Max 2).Picked) | Should -Be @('Port10', 'Port11')
        }
        It 'up to 35 ports are shown, 36 are not' {
            $global:HVCanReadKey = $true; Set-HVKeys @('1', 'Enter')
            (Show-PortCheckList -Plan $script:Plan12 -Max 2).Shown | Should -BeTrue
            $big = @(1..36 | ForEach-Object { [pscustomobject]@{ Number = $_; Target = "Port$_"; Current = "Port$_"; Status = 'Up'; Speed = ''; Vlan = 0; IPv4 = ''; Card = 'c' } })
            (Show-PortCheckList -Plan $big -Max 2).Shown | Should -BeFalse
        }
        It 'a key that belongs to no port is ignored' {
            $global:HVCanReadKey = $true; Set-HVKeys @('z', '3', 'Enter')
            @((Show-PortCheckList -Plan $script:Plan12 -Max 2).Picked) | Should -Be @('Port3')
        }
    }
}
