# Phase 1, the dry run of step 1.2 (Write-SetupPlanStorage): the plan line for each kind of place, the warning for too little
# room, the STORAGE section, and the cases where no place is named. A session that cannot ask is the dry run: nothing is
# changed and nothing is asked. It prints one MEASURE line with the count of changing calls. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $global:HVMeasure = @{ S1storage = 0; S1storageCases = 0 }
}
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1 dry run: the plan line of step 1.2 for each kind of place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVCanAsk $false
        $script:Iso = New-HVIso -Dir $TestDrive
    }
    AfterAll {
        $m = $global:HVMeasure
        $head = 'MEASURE storage dry runs: changing calls in the dry runs of the STORAGE kinds'
        [Console]::WriteLine("$head = $($m['S1storage']) (target 0); cases run $($m['S1storageCases'])")
    }

    It 'kind <Kind>: the plan line, and 0 calls of Set-Partition, New-Partition, Initialize-Disk, Format-Volume' -ForEach @(
        @{ Kind = 'volume'; Key = 'D:'; Line = "1\.2 Storage: the volume D: \('Data', .*\) gets the letter V:; nothing on it is erased" }
        @{ Kind = 'free'; Key = 'Disk1Free'; Line = "1\.2 Storage: a new volume V: 'HyperV-Data' \(NTFS 64 KB\) in the .* free space of disk 1 .*; " +
            'the other partitions stay' }
        @{ Kind = 'disk'; Key = 'Disk1'; Line = "1\.2 Storage: ERASE the RAW disk 1 .* and set it up as V: 'HyperV-Data' \(GPT, NTFS 64 KB\)" }
    ) {
        Set-HVStorage $Kind
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = $Key })) | Should -Be 0
        (Get-HVLineMatch ('^TODO ' + $Line)).Count | Should -Be 1
        foreach ($n in 'Set-Partition', 'New-Partition', 'Initialize-Disk', 'Format-Volume') { Get-HVCallCount $n | Should -Be 0 -Because $n }
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        $global:HVMeasure['S1storage'] += @(Get-HVChangeCalls).Count
        $global:HVMeasure['S1storageCases']++
    }
    It 'the RAW disk line no longer repeats the size: the disk text holds it once' {
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'Disk1' })
        $line = @(Get-HVLineMatch '^TODO 1\.2 Storage: ERASE the RAW disk 1')[0]
        ([regex]::Matches($line, '7\.00 TB')).Count | Should -Be 1
    }
    It 'the disk picked by itself: the plan says ERASE disk 1 with its name and size, then the letter and the label' {
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })
        $line = @(Get-HVLineMatch '^TODO 1\.2 Storage: ERASE disk 1 \(DELL VD1, 7\.00 TB\) -> GPT, NTFS 64 KB, V: ')[0]
        $line | Should -Match "V: 'HyperV-Data'$"
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a place with less free space than DiskGB + 20 GB gives a WARN' {
        Set-HVStorage 'free'; $global:HVWorld.Disks[1].LargestFreeExtent = [int64]120GB
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'Disk1Free' })
        (Get-HVLineMatch '^WARN 1\.2 Storage: only .* free on Disk1Free; the VM disk can grow to 127 GB').Count | Should -Be 1
    }
    It 'enough free space gives no WARN' {
        Set-HVStorage 'free'
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'Disk1Free' })
        (Get-HVLineMatch '^WARN 1\.2 Storage').Count | Should -Be 0
    }
    It 'the STORAGE section lists the places, or says there is none' {
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })
        Should -Invoke Write-Section -ParameterFilter { $Title -eq 'STORAGE' }
        $global:HVWorld.Disks[1].Size = [int64]50GB
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })
        (Get-HVLineMatch '^INFO No volume, free space or empty disk of 100 GB or more qualifies').Count | Should -Be 1
    }
    It 'the data volume exists: its line, the DataTarget is not used, no STORAGE list' {
        Reset-HV -Kind 'ended'
        Set-HVCanAsk $false
        $script:Iso = New-HVIso -Dir $TestDrive
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'Disk1' })
        (Get-HVLineMatch '^OK 1\.2 Storage: V: ').Count | Should -Be 1
        (Get-HVLineMatch "^INFO DataTarget 'Disk1' is not used: V: exists").Count | Should -Be 1
        Should -Invoke Write-Section -Times 0 -Exactly -ParameterFilter { $Title -eq 'STORAGE' }
    }
}

Describe 'Phase 1 dry run: no DataTarget given' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'a DiskNumber that cannot be used: FAIL DiskNumber, the reason text, exit 1, no question' {
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DiskNumber = 0 })) | Should -Be 1
        (Get-HVLineMatch '^FAIL DiskNumber: disk 0 cannot be used: ').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'no candidate and no disk: FAIL No place for the VMs, exit 1' {
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0])
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 1
        (Get-HVLineMatch '^FAIL No place for the VMs').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'two candidates, a session that cannot ask: the plan says the place is missing (ASK line), exit 1, no change' {
        Set-HVStorage 'free'
        $global:HVWorld.Disks[1].BusType = 'SAS'   # a place to CHOOSE, not picked by itself
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' | Out-Null
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 1 -Because 'DataTarget is missing'
        (Get-HVLineMatch '^ASK 1\.2 Storage: the place for the VMs').Count | Should -Be 1
        (Get-HVLineMatch 'mark it in the STORAGE list \(the wizard asks at the console\)').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'two candidates, settings from a file, a session that can ask: Missing DataTarget, exit 1, no change, no question' {
        Set-HVStorage 'free'
        $global:HVWorld.Disks[1].BusType = 'SAS'
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' | Out-Null
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 1
        (Get-HVLineMatch 'FAIL Missing setting\(s\): DataTarget').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'exactly one empty RAID disk is still picked by itself: the erase is asked with the typed yes, then done' {
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
    }
}
