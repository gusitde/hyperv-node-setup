# Phase 1 finds the saved place for the VMs again (DataTarget with its DataTargetId): after a renumbering, when it is
# gone, when key and identity name different places; in a settings file and in the questions. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage place: a settings file names the place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = {
            param([hashtable]$Extra)
            New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra)
        }
        $script:Gone = ("the place marked before (DataTarget 'Disk1') is not in the STORAGE list any more: " +
            'it changed since it was marked')
    }

    It 'a renumbered disk is found by its identity: INFO says so, the new key is used, the disk is set up' {
        Set-HVDefaultAnswer 'yes'
        $cfg = & $script:Cfg @{ DataTarget = 'Disk2'; DataTargetId = 'raw:UID-DATA' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        (Get-HVLineMatch '^INFO The place marked as Disk2 is now Disk1 \(the disk numbers changed\): Disk1 is used\.').Count | Should -Be 1
        Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 1 }
    }
    It 'a RAW disk that is now free space (only Reserved partitions) is found by raw:<id>' {
        Set-HVStorage 'free'
        Set-HVCanAsk $false
        $cfg = & $script:Cfg @{ DataTarget = 'Disk1'; DataTargetId = 'raw:UID-DATA' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        (Get-HVLineMatch '^INFO The place marked as Disk1 is now Disk1Free').Count | Should -Be 1
        (Get-HVLineMatch '^TODO 1\.2 Storage: a new volume V:').Count | Should -Be 1
        $cfg.DataTarget | Should -Be 'Disk1Free'
    }
    It 'identity mismatch: FAIL "changed since it was marked", exit 1, no change, nothing asked (dry run and go)' {
        $cfg = & $script:Cfg @{ DataTarget = 'Disk1'; DataTargetId = 'raw:SOMEONE-ELSE' }
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        Set-HVCanAsk $true
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DataTarget = 'Disk1'; DataTargetId = 'raw:SOMEONE-ELSE' })) | Should -Be 1
        $text = '^FAIL ' + [regex]::Escape($script:Gone) + '\. Mark it again \(the questions of phase 1\), or set DataTarget to a key of ' +
        'the STORAGE list above and DataTargetId to empty\.'
        (Get-HVLineMatch $text).Count | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'a key that names another place than the identity: FAIL with both places, exit 1, no change' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        Set-HVDefaultAnswer 'yes'
        $cfg = & $script:Cfg @{ DataTarget = 'E:'; DataTargetId = 'raw:UID-DATA' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        $text = "^FAIL DataTarget 'E:' and the saved identity of the place \(DataTargetId\) name different places: E: and Disk1\. " +
        'Mark it again \(the questions of phase 1\)'
        (Get-HVLineMatch $text).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'no identity: the old key text' {
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DataTarget = 'Disk9' })) | Should -Be 1
        (Get-HVLineMatch "^FAIL DataTarget 'Disk9' is not in the STORAGE list\. Set DataTarget to a key").Count | Should -Be 1
    }
    It 'V: exists and a DataTarget is given: INFO that it is not used, nothing changes' {
        Add-HVEndState -W $global:HVWorld
        Set-HVCanAsk $false
        $null = Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DataTarget = 'Disk1'; MigrationNetwork = '10.10.50.0/24' })
        (Get-HVLineMatch "^INFO DataTarget 'Disk1' is not used: V: exists").Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a free place whose size changed between the plan and the step: exit 3, nothing changed' {
        Set-HVStorage 'free'
        $script:Swap = $false
        Mock Read-Answer { Add-HVCall 'Read-Answer'; $script:Swap = $true; Get-HVNextAnswer -Prompt $Prompt }
        Mock Get-Disk {
            Add-HVCall 'Get-Disk'
            foreach ($d in @($global:HVWorld.Disks)) {
                $c = $d.PSObject.Copy()
                if ($script:Swap -and $c.Number -eq 1) { $c.LargestFreeExtent = [int64]5TB }
                if ($null -eq $Number -or $c.Number -eq $Number) { $c }
            }
        }
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DataTarget = 'Disk1Free' })) | Should -Be 3
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL Step 1\.2 Storage failed: the free space on disk 1 changed since the plan').Count | Should -Be 1
    }
}

Describe 'Storage place: the wizard finds the saved place again' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Wizard = {
            param($Cfg)
            Invoke-Wizard -Cfg $Cfg -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -Running $true -Ports @(Get-PortPlan)
        }
        $script:Saved = {
            param([string]$Key, [string]$Id)
            $c = New-HVQuestionsCfg
            $c.DataTarget = $Key; $c.DataTargetId = $Id
            $c
        }
    }

    It 'a saved place that is gone gives a WARN and is marked again; DataTarget and DataTargetId are both set' {
        $c = & $script:Saved 'Disk9' 'raw:GONE'
        Enable-HVMarking @('1', 'Enter')
        Set-HVAnswers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        & $script:Wizard $c | Should -Be 0
        $text = "^WARN the place marked before \(DataTarget 'Disk9'\) is not in the STORAGE list any more: " +
        'it changed since it was marked\. Mark the place again\.'
        (Get-HVLineMatch $text).Count | Should -Be 1
        $c.DataTarget | Should -Be 'Disk1'
        $c.DataTargetId | Should -Be 'raw:UID-DATA'
    }
    It 'a saved place that is still there is used without marking, its key updated after a renumbering' {
        $c = & $script:Saved 'Disk5' 'raw:UID-DATA'
        Enable-HVMarking @('1', 'Enter') -NoStorage
        Set-HVAnswers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        & $script:Wizard $c | Should -Be 0
        $c.DataTarget | Should -Be 'Disk1'
        (Get-HVLineMatch '^INFO The place marked as Disk5 is now Disk1 \(the disk numbers changed\)').Count | Should -Be 1
        Get-HVCallCount 'Read-Key' | Should -Be 2 -Because 'only the ports are marked'
    }
    It 'edited key against a saved identity: the wizard warns and marks again' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        $c = & $script:Saved 'E:' 'raw:UID-DATA'
        $global:HVCanReadKey = $true
        Set-HVKeys @('3', 'Enter', '1', 'Enter')
        Set-HVAnswers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        & $script:Wizard $c | Should -Be 0
        $text = "^WARN DataTarget 'E:' and the saved identity of the place \(DataTargetId\) name different places: E: and Disk1\. " +
        'Mark the place again\.'
        (Get-HVLineMatch $text).Count | Should -Be 1
        $c.DataTarget | Should -Be 'Disk1'
        $c.DataTargetId | Should -Be 'raw:UID-DATA'
    }
    It 'no candidate at all: the notes, then the text of no place, and phase 1 ends with exit 1' {
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0])
        $c = New-HVQuestionsCfg
        Get-HVExit (Invoke-PhaseSetup -Cfg $c) | Should -Be 1
        (Get-HVLineMatch ('^FAIL ' + [regex]::Escape($script:NoPlaceText) + '$')).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'V: is ready: the wizard asks neither the drive letter nor a label' {
        Add-HVEndState -W $global:HVWorld
        $c = New-HVQuestionsCfg
        $null = & $script:Wizard $c
        (Get-HVConsoleMatch 'Label of the data volume').Count | Should -Be 0
        (Get-HVConsoleMatch 'Drive letter').Count | Should -Be 0
    }
}
