# The identity of the place for the VMs: how a place is saved (Get-PlaceId), found again (Test-PlaceMatch,
# Resolve-DataTarget) and checked right before a change (Assert-TargetStillSafe). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage place: the identity of a place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'one identity format per kind: volume, asis, free, raw; the serial replaces an empty UniqueId; none without both' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' -Offset 2MB | Out-Null
        Set-HVStorage 'free'
        $rows = Get-HVCands
        Get-PlaceId ($rows | Where-Object Key -eq 'D:') | Should -Be 'volume:UID-BOOT:2097152'
        Get-PlaceId ($rows | Where-Object Key -eq 'Disk1Free') | Should -Be ('free:UID-DATA:' + [int64]6TB)
        Get-PlaceId ([pscustomobject]@{ Kind = 'disk'; DiskUniqueId = 'X' }) | Should -Be 'raw:X'
        Get-PlaceId ([pscustomobject]@{ Kind = 'asis'; DiskUniqueId = 'X'; Offset = 5 }) | Should -Be 'asis:X:5'
        Get-PlaceId ([pscustomobject]@{ Kind = 'volume'; DiskUniqueId = ''; Serial = 'SER1'; Offset = 7 }) | Should -Be 'volume:sn-SER1:7'
        Get-PlaceId ([pscustomobject]@{ Kind = 'disk'; DiskUniqueId = ''; Serial = 'SER1' }) | Should -Be 'raw:sn-SER1'
        Get-PlaceId ([pscustomobject]@{ Kind = 'volume'; DiskUniqueId = ''; Serial = ''; Offset = 1 }) | Should -BeExactly ''
    }
    It 'the row carries the trimmed Serial of the disk' {
        $global:HVWorld.Disks[1].SerialNumber = '  SN-777  '
        (Get-HVCands | Where-Object Key -eq 'Disk1').Serial | Should -Be 'SN-777'
    }
    It 'Test-PlaceMatch: exact match, no match, empty id, and raw to free only with OnlyMsr' {
        Set-HVStorage 'free'
        $row = @(Get-HVCands | Where-Object Key -eq 'Disk1Free')[0]
        $row.OnlyMsr | Should -BeTrue
        Test-PlaceMatch -Row $row -Id (Get-PlaceId $row) | Should -BeTrue
        Test-PlaceMatch -Row $row -Id 'raw:UID-DATA' | Should -BeTrue
        Test-PlaceMatch -Row $row -Id 'raw:OTHER' | Should -BeFalse
        Test-PlaceMatch -Row $row -Id '' | Should -BeFalse
        Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Size 1GB | Out-Null
        $row2 = @(Get-HVCands | Where-Object Key -eq 'Disk1Free')[0]
        $row2.OnlyMsr | Should -BeFalse
        Test-PlaceMatch -Row $row2 -Id 'raw:UID-DATA' | Should -BeFalse
    }
    It 'a disk whose partitions are all Reserved has an OnlyMsr free row' {
        Set-HVStorage 'free'
        Add-HVPart -W $global:HVWorld -Disk 1 -Num 1 -Type 'Reserved' -Size 16MB | Out-Null
        (Get-HVCands | Where-Object Key -eq 'Disk1Free').OnlyMsr | Should -BeTrue
    }
    It 'a disk without UniqueId is identified by its serial: raw:sn-<serial> is found again after a renumbering' {
        $global:HVWorld.Disks[1].UniqueId = ''; $global:HVWorld.Disks[1].SerialNumber = 'SER77'
        $row = @(Get-HVCands | Where-Object Key -eq 'Disk1')[0]
        Get-PlaceId $row | Should -Be 'raw:sn-SER77'
        $cfg = [pscustomobject]@{ DataTarget = 'Disk4'; DataTargetId = 'raw:sn-SER77' }
        (Resolve-DataTarget -Cfg $cfg -Rows @($row)).Row.Key | Should -Be 'Disk1'
    }
}

Describe 'Storage place: Resolve-DataTarget, every outcome' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        $script:Rows = Get-HVCands   # E: (volume) and Disk1 (RAW)
        $script:Resolve = {
            param([string]$Target, [string]$Id = '')
            Resolve-DataTarget -Cfg ([pscustomobject]@{ DataTarget = $Target; DataTargetId = $Id }) -Rows $script:Rows
        }
    }

    It 'a key without an identity is found by its key, with no text' {
        $r = & $script:Resolve 'Disk1'
        $r.Row.Key | Should -Be 'Disk1'
        $r.Why | Should -BeExactly ''
        $r.Fix | Should -BeExactly ''
        $r.Note | Should -BeExactly ''
    }
    It 'a key that is not in the list: the Why and the Fix' {
        $r = & $script:Resolve 'Disk9'
        $r.Row | Should -BeNullOrEmpty
        $r.Why | Should -Be "DataTarget 'Disk9' is not in the STORAGE list"
        $r.Fix | Should -Be 'Set DataTarget to a key of the STORAGE list above.'
    }
    It 'a key and an identity that agree: found, no note' {
        $r = & $script:Resolve 'Disk1' 'raw:UID-DATA'
        $r.Row.Key | Should -Be 'Disk1'
        $r.Note | Should -BeExactly ''
        $r.Fix | Should -BeExactly ''
    }
    It 'a renumbered disk is found by its identity, and the note says so' {
        $r = & $script:Resolve 'Disk9' 'raw:UID-DATA'
        $r.Row.Key | Should -Be 'Disk1'
        $r.Note | Should -Be 'The place marked as Disk9 is now Disk1 (the disk numbers changed): Disk1 is used.'
    }
    It 'an identity that is gone: no row, "changed since it was marked", and the new way to mark it again' {
        $r = & $script:Resolve 'Disk1' 'raw:OTHER'
        $r.Row | Should -BeNullOrEmpty
        $r.Why | Should -Be ("the place marked before (DataTarget 'Disk1') is not in the STORAGE list any more: " +
            'it changed since it was marked')
        $r.Fix | Should -Be ('Mark it again (the questions of phase 1), or set DataTarget to a key of the STORAGE list above ' +
            'and DataTargetId to empty.')
    }
    It 'a key that names another place than the identity: no row, both places named' {
        $r = & $script:Resolve 'E:' 'raw:UID-DATA'
        $r.Row | Should -BeNullOrEmpty
        $r.Why | Should -Be "DataTarget 'E:' and the saved identity of the place (DataTargetId) name different places: E: and Disk1"
        $r.Fix | Should -Match '^Mark it again \(the questions of phase 1\)'
    }
}

Describe 'Storage place: the settings DataTarget and DataTargetId' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'DataTargetId is a text setting that is not asked and is read from the answers file' {
        (Get-SettingSpec 'DataTargetId').Type | Should -Be 'text'
        $keys = @($script:Settings | ForEach-Object { $_.Key })
        [array]::IndexOf($keys, 'DataTargetId') | Should -BeLessThan ([array]::IndexOf($keys, 'DataTarget'))
        $p = Join-Path (Get-HVFolder) 'id.json'; '{ "DataTargetId": "disk:ABC" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Values.DataTargetId | Should -Be 'disk:ABC'
    }
    It 'DataTarget on the command line clears a DataTargetId from the file; without it the id stays' {
        $p = Join-Path (Get-HVFolder) 'id2.json'; '{ "DataTarget": "Disk1", "DataTargetId": "disk:ABC" }' | Set-Content $p
        (Resolve-Config -Bound @{ ConfigFile = $p; DataTarget = 'Disk2' }).Cfg.DataTargetId | Should -BeExactly ''
        (Resolve-Config -Bound @{ ConfigFile = $p }).Cfg.DataTargetId | Should -Be 'disk:ABC'
    }
    It 'New-NodeConfig normalizes DataTarget: disk02 -> Disk2, d -> D:' {
        (New-NodeConfig -Values ([ordered]@{ DataTarget = 'disk02' })).DataTarget | Should -BeExactly 'Disk2'
        (New-NodeConfig -Values ([ordered]@{ DataTarget = 'd' })).DataTarget | Should -BeExactly 'D:'
        (New-NodeConfig -Values ([ordered]@{ DataTarget = 'disk1part03' })).DataTarget | Should -BeExactly 'Disk1Part3'
    }
    It 'the target check accepts D to Z only: "<In>" is <Ok>' -ForEach @(
        @{ In = 'D'; Ok = $true }, @{ In = 'z:'; Ok = $true }, @{ In = 'C'; Ok = $false }, @{ In = 'a:'; Ok = $false }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value $In).Ok | Should -Be $Ok
    }
    It 'the key "keep E:" is not a setting value: the check and a settings file refuse it' {
        (Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value 'keep E:').Ok | Should -BeFalse
        $p = Join-Path (Get-HVFolder) 'keep.json'; '{ "DataTarget": "keep E:" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Error | Should -Match 'DataTarget'
    }
}

Describe 'Storage place: the check right before a change, and the serial number' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'Assert-TargetStillSafe throws when the serial changed, also when only the serial changed' {
        $global:HVWorld.Disks[1].SerialNumber = ' SN-1 '
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk1')[0]
        $t.Serial | Should -Be 'SN-1'
        { Assert-TargetStillSafe $t } | Should -Not -Throw
        $global:HVWorld.Disks[1].SerialNumber = 'SN-2'
        { Assert-TargetStillSafe $t } | Should -Throw '*disk numbers changed*'
        { Set-DataTarget -Cfg (New-HVCfg) -Target $t } | Should -Throw
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'Assert-TargetStillSafe throws when the UniqueId changed, and nothing is changed' {
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk1')[0]
        $global:HVWorld.Disks[1].UniqueId = 'SWAPPED'
        { Set-DataTarget -Cfg (New-HVCfg) -Target $t } | Should -Throw '*disk numbers changed*'
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
