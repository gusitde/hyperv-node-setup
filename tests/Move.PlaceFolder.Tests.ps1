# Phase 5, the folder of a VM and the switches it wants (Move/Place.ps1): Get-MoveFolder (on the cluster: the folder it came from when
# that fits, on any workload volume the cluster lists now), Get-HostMoveFolder (on this server, under Hyper-V's folder of the settings),
# Get-MoveWantedSwitches and Get-MoveWishes. A folder that comes from the record is used only where it may lie. Nothing here changes
# anything. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:New-FolderRow {
        param([string]$Name = 'APP-WEB01', [string]$Id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b', $Cards = @())
        return [pscustomobject]@{ name = $Name; id = $Id; cards = @($Cards) }
    }
    function script:New-Vol {
        param([string]$Path, [string]$State = 'Online', [bool]$Infra = $false)
        return @{ Name = "Cluster Virtual Disk ($(($Path -split '\\')[-1]))"; Path = $Path; State = $State; Infra = $Infra; Disk = ($Path -split '\\')[-1] }
    }
    function script:Get-Folder {
        param($Origin, [string]$Fqdn = '')
        return (Get-MoveFolder -Volume $script:V1 -Volumes $script:All -Row (New-FolderRow) -Origin $Origin -Fqdn $Fqdn)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-MoveFolder: the folder of a VM on the cluster' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:V1 = New-Vol -Path 'C:\ClusterStorage\Volume1'
        $script:V2 = New-Vol -Path 'C:\ClusterStorage\Volume2'
        $script:Infra = New-Vol -Path 'C:\ClusterStorage\Infrastructure_1' -Infra $true
        $script:All = @($script:V1, $script:V2, $script:Infra)
    }
    It 'no record: the chosen volume path and the folder name of the VM' {
        $r = Get-MoveFolder -Volume $script:V1 -Volumes $script:All -Row (New-FolderRow) -Origin $null -Fqdn 'azl-n1.corp.example'
        $r.Folder | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01'
        $r.Volume | Should -Be $script:V1
    }
    It 'a VM that came from Volume2 while Volume1 was chosen goes back to Volume2, and the volume of the folder is returned' {
        $origin = @{ fromFolder = 'C:\ClusterStorage\Volume2\APP-WEB01' }
        $r = Get-MoveFolder -Volume $script:V1 -Volumes $script:All -Row (New-FolderRow) -Origin $origin -Fqdn 'azl-n1.corp.example'
        $r.Folder | Should -Be 'C:\ClusterStorage\Volume2\APP-WEB01'
        $r.Volume.Path | Should -Be 'C:\ClusterStorage\Volume2'
    }
    It 'a trailing backslash of the recorded folder is dropped' {
        $r = Get-MoveFolder -Volume $script:V1 -Volumes $script:All -Row (New-FolderRow) -Origin @{ fromFolder = 'C:\ClusterStorage\Volume2\x\' } -Fqdn ''
        $r.Folder | Should -Be 'C:\ClusterStorage\Volume2\x'
    }
    It 'a recorded folder on the volume of Azure Local itself is not reused: the chosen volume is used' {
        $r = Get-Folder -Origin @{ fromFolder = 'C:\ClusterStorage\Infrastructure_1\APP-WEB01' }
        $r.Folder | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01'
        $r.Volume | Should -Be $script:V1
    }
    It 'a recorded folder on a volume that the cluster does not list now, or that is not Online, is not reused' {
        $gone = @{ fromFolder = 'C:\ClusterStorage\Volume9\APP-WEB01' }
        (Get-Folder -Origin $gone).Folder | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01'
        $script:V2.State = 'Offline'
        $off = @{ fromFolder = 'C:\ClusterStorage\Volume2\APP-WEB01' }
        (Get-Folder -Origin $off).Folder | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01'
    }
    It 'a recorded folder that is no safe path, or that lies where a record may not lead, is ignored (a forged record)' {
        $forged = @('C:\Windows\System32', 'C:\ClusterStorage\Volume2\..\..\Windows', 'C:\ClusterStorage\Volume2\a|b', '\\evil\share\x', 'relative',
            'D:\ClusterStorage\Volume2\x')
        foreach ($bad in $forged) {
            $r = Get-Folder -Origin @{ fromFolder = $bad }
            $r.Folder | Should -Be 'C:\ClusterStorage\Volume1\APP-WEB01' -Because $bad
        }
    }
    It 'a recorded folder is taken as it is, even when files are in it: the check stops the move, there is no silent fallback' {
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume2\APP-WEB01' -Files @('old.vhdx')
        $r = Get-Folder -Origin @{ fromFolder = 'C:\ClusterStorage\Volume2\APP-WEB01' } -Fqdn 'azl-n1.corp.example'
        $r.Folder | Should -Be 'C:\ClusterStorage\Volume2\APP-WEB01'
    }
    It 'a name that is no safe folder name gives the id of the VM as the folder' {
        $id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
        foreach ($name in "x'; Remove-Item C:\ -Recurse #", 'CON', '..\..\x', "a$([char]7)b", 'ends with a dot.', ' lead') {
            $r = Get-MoveFolder -Volume $script:V1 -Volumes $script:All -Row (New-FolderRow -Name $name) -Origin $null -Fqdn ''
            $r.Folder | Should -Be "C:\ClusterStorage\Volume1\$id" -Because $name
        }
    }
    It 'no volume path: no folder is named' {
        $none = @{ Path = ''; State = 'Online' }
        (Get-MoveFolder -Volume $none -Volumes @() -Row (New-FolderRow) -Origin $null -Fqdn '').Folder | Should -Be ''
    }
}

Describe 'Get-HostMoveFolder: the folder of a VM on this server' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Cfg = New-HVCfg
    }
    It 'under Hyper-V own folder of the settings, named after the VM' {
        Get-HostMoveFolder -Cfg $script:Cfg -Row (New-FolderRow) | Should -Be 'V:\Hyper-V\APP-WEB01'
    }
    It 'the folder it had here before (the record) is taken when it lies under that same folder' {
        Get-HostMoveFolder -Cfg $script:Cfg -Row (New-FolderRow) -Wish 'V:\Hyper-V\Old Name\' | Should -Be 'V:\Hyper-V\Old Name'
    }
    It 'a wish that lies elsewhere, is no safe path, or climbs out is ignored: a path from the record never leads anywhere else' {
        foreach ($wish in 'C:\Windows\System32', 'V:\Other\x', 'V:\Hyper-V\..\Windows', 'V:\Hyper-V2\x', '\\evil\share', 'relative') {
            Get-HostMoveFolder -Cfg $script:Cfg -Row (New-FolderRow) -Wish $wish | Should -Be 'V:\Hyper-V\APP-WEB01' -Because $wish
        }
    }
    It 'a name that is no safe folder name gives the id' {
        $id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
        Get-HostMoveFolder -Cfg $script:Cfg -Row (New-FolderRow -Name 'NUL') | Should -Be "V:\Hyper-V\$id"
        Get-HostMoveFolder -Cfg $script:Cfg -Row (New-FolderRow -Name "x'; Stop-Computer #") | Should -Be "V:\Hyper-V\$id"
    }
    It 'no root in the settings: no folder' {
        Get-HostMoveFolder -Cfg ([pscustomobject]@{ Root = '' }) -Row (New-FolderRow) | Should -Be ''
    }
}

Describe 'Get-MoveWishes and Get-MoveWantedSwitches' {
    BeforeEach { Initialize-HVMoveTest }
    It 'Get-MoveWishes: the switch each card was on, by its MAC address; cards without a switch or a MAC are left out; no entry is an empty table' {
        $origin = @{ cards = @(@{ mac = '00-15-5d-00-00-01'; was = 'Old1' }, @{ mac = '00155D000002'; was = '' }, @{ mac = ''; was = 'Old3' }, $null) }
        $w = Get-MoveWishes -Origin $origin
        $w.Count | Should -Be 1
        $w['00155D000001'] | Should -Be 'Old1'
        (Get-MoveWishes -Origin $null).Count | Should -Be 0
    }
    It 'Get-MoveWantedSwitches: for each card the switch it was on there before, else the switch it is on now; each name once' {
        $id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
        $rec = New-HVEngRecord
        $rec.Moves = @(@{ id = $id; way = 'to this server'; result = 'moved'; cards = @(@{ mac = '00155D000001'; was = 'ClusterOld' }) })
        $cards = @(@{ Mac = '00155D000001'; Switch = 'HostSwitch' }, @{ Mac = '00155D000002'; Switch = 'ExtSwitch' },
            @{ Mac = '00155D000003'; Switch = 'ExtSwitch' })
        $rows = @((New-FolderRow -Id $id -Cards $cards), (New-FolderRow -Name 'OTHER' -Id '11111111-2222-4333-8444-555555555555' -Cards $cards))
        $wanted = @(Get-MoveWantedSwitches -Record $rec -Rows $rows)
        $wanted | Should -Be @('ClusterOld', 'ExtSwitch', 'HostSwitch')
    }
    It 'Get-MoveWantedSwitches: a switch of Azure Local itself is left out, and so is a card that is not connected' {
        $cards = @(@{ Mac = '00155D000001'; Switch = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' }, @{ Mac = '00155D000002'; Switch = '' },
            @{ Mac = '00155D000003'; Switch = 'ExtSwitch' })
        $wanted = @(Get-MoveWantedSwitches -Record (New-HVEngRecord) -Rows @(New-FolderRow -Cards $cards))
        $wanted | Should -Be @('ExtSwitch')
    }
    It 'Get-MoveWantedSwitches: a record that names a switch of Azure Local itself as the wish does not ask for it either' {
        $id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
        $rec = New-HVEngRecord
        $rec.Moves = @(@{ id = $id; way = 'to this server'; result = 'moved'; cards = @(@{ mac = '00155D000001'; was = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' }) })
        @(Get-MoveWantedSwitches -Record $rec -Rows @(New-FolderRow -Id $id -Cards @(@{ Mac = '00155D000001'; Switch = 'ExtSwitch' }))).Count | Should -Be 0
    }
}
