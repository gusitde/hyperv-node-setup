# Marking the place for the VMs (Select-Storage): the window, the console list with keys, and the data volume
# that exists already (Get-DataVolumeState). Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:NewRow = {
        param([string]$Key)
        $row = @{ Key = $Key; Kind = 'volume'; Letter = 'D'; Label = 'x'; FileSystem = 'NTFS'; FreeBytes = 1GB; SizeBytes = 200GB }
        $row.What = 'w'; $row.Disk = 'd'
        return [pscustomobject]$row
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Storage: Select-Storage marks one place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'D' | Out-Null
        $script:Rows = @(Get-HVCands)   # D:, keep D: and Disk1
    }

    It 'the window path: one mark, Max 1, the title and the letter in the label' {
        Mock Show-MarkDialog { @{ Indexes = @(1); Cancelled = $false; Shown = $true } }
        $r = Select-Storage -Rows $script:Rows -Letter 'V'
        $r.Key | Should -Be 'keep D:'; $r.Shown | Should -BeTrue; $r.Cancelled | Should -BeFalse
        Should -Invoke Show-MarkDialog -Times 1 -Exactly -ParameterFilter {
            $Max -eq 1 -and $Title -eq 'Where the VMs go' -and $Label -match 'any other place gets V:' -and @($Lines).Count -eq 3
        }
        Get-HVCallCount 'Read-Key' | Should -Be 0
    }
    It 'the window cancelled' {
        Mock Show-MarkDialog { @{ Indexes = @(); Cancelled = $true; Shown = $true } }
        $r = Select-Storage -Rows $script:Rows -Letter 'V'
        $r.Cancelled | Should -BeTrue; $r.Key | Should -BeExactly ''
    }
    It 'the console path: key 1 marks the first row, Enter takes it' {
        Enable-HVMarking @('1', 'Enter') -NoStorage
        (Select-Storage -Rows $script:Rows -Letter 'V').Key | Should -Be 'D:'
    }
    It 'Max 1: a second mark moves the mark, with no WARN' {
        Enable-HVMarking @('1', '2', 'Enter') -NoStorage
        (Select-Storage -Rows $script:Rows -Letter 'V').Key | Should -Be 'keep D:'
        (Get-HVLineMatch '^WARN At most').Count | Should -Be 0
    }
    It 'pressing the marked key again unmarks it; Enter then asks for a mark' {
        Enable-HVMarking @('1', '1', 'Enter', '3', 'Enter') -NoStorage
        (Select-Storage -Rows $script:Rows -Letter 'V').Key | Should -Be 'Disk1'
        (Get-HVLineMatch 'Mark at least one line').Count | Should -Be 1
    }
    It 'Enter with nothing marked warns; Esc cancels' {
        Enable-HVMarking @('Enter', 'Esc') -NoStorage
        $r = Select-Storage -Rows $script:Rows -Letter 'V'
        $r.Cancelled | Should -BeTrue
        (Get-HVLineMatch 'Mark at least one line').Count | Should -Be 1
    }
    It 'letter keys a-z select lines 10 and above' {
        $many = @(1..12 | ForEach-Object { & $script:NewRow "K$_" })
        Enable-HVMarking @('b', 'Enter') -NoStorage
        (Select-Storage -Rows $many -Letter 'V').Key | Should -Be 'K11'
    }
    It 'not shown: no window and no console keys' {
        $r = Select-Storage -Rows $script:Rows -Letter 'V'
        $r.Shown | Should -BeFalse; $r.Key | Should -BeExactly ''; $r.Cancelled | Should -BeFalse
    }
}

Describe 'Storage: the window unchecks the other row (the ItemCheck handler, run on stand-ins)' {
    BeforeAll {
        $body = [regex]::Match((Get-HVSourceText), '(?s)function Show-MarkDialog \{.*?\r?\n\}\r?\n').Value
        $h = [regex]::Match($body, '(?s)Add_ItemCheck\(\{(.*?)\}\.GetNewClosure\(\)\)').Groups[1].Value
        $script:Handler = [scriptblock]::Create($h.Replace('[System.Windows.Forms.CheckState]::Checked', "'Checked'"))
        $script:HandlerText = $h
        $script:Src = {
            param($Indexes)
            $s = [pscustomobject]@{ CheckedIndices = @($Indexes); CheckedItems = @($Indexes | ForEach-Object { "i$_" }) }
            $s | Add-Member -MemberType ScriptMethod -Name SetItemChecked -Value { param($i, $v) $global:HVUnchecked += [int]$i }
            return $s
        }
    }
    BeforeEach { $global:HVUnchecked = @() }
    AfterAll { Remove-Variable -Name HVUnchecked -Scope Global -ErrorAction SilentlyContinue }

    It 'the handler is found in Show-MarkDialog' {
        $script:HandlerText | Should -Not -BeNullOrEmpty
    }
    It 'Max 1: a new check unchecks the other row and enables the OK button' {
        $Max = 1; $ok = [pscustomobject]@{ Enabled = $false }
        $e = [pscustomobject]@{ NewValue = 'Checked'; CurrentValue = 'Unchecked'; Index = 1 }
        & $script:Handler (& $script:Src @(0)) $e
        @($global:HVUnchecked) | Should -Be @(0)
        $ok.Enabled | Should -BeTrue
        $e.NewValue | Should -Be 'Checked'
    }
    It 'the same row being checked is not unchecked' {
        $Max = 1; $ok = [pscustomobject]@{ Enabled = $false }
        $e = [pscustomobject]@{ NewValue = 'Checked'; CurrentValue = 'Unchecked'; Index = 0 }
        & $script:Handler (& $script:Src @(0)) $e
        @($global:HVUnchecked).Count | Should -Be 0
    }
    It 'Max 2: a third check is refused' {
        $Max = 2; $ok = [pscustomobject]@{ Enabled = $false }
        $e = [pscustomobject]@{ NewValue = 'Checked'; CurrentValue = 'Unchecked'; Index = 2 }
        & $script:Handler (& $script:Src @(0, 1)) $e
        $e.NewValue | Should -Be 'Unchecked'
    }
}

Describe 'Storage: Get-DataVolumeState' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'ready for a volume of 100 GB or more on the disk of C:' {
        Add-HVEndState -W $global:HVWorld
        $global:HVWorld.LetterDisk['V'] = 0
        $r = Get-DataVolumeState -Cfg (New-HVCfg)
        $r.State | Should -Be 'ready'; $r.Detail | Should -Match 'free'
    }
    It 'conflict: <Case>' -ForEach @(
        @{ Case = 'RAW'; FS = 'RAW'; Match = 'no file system' }
        @{ Case = 'no file system'; FS = ''; Match = 'no file system' }
        @{ Case = 'another file system'; FS = 'FAT32'; Match = 'not NTFS or ReFS' }
    ) {
        Add-HVEndState -W $global:HVWorld
        $global:HVWorld.Volumes['V'].FileSystem = $FS
        $r = Get-DataVolumeState -Cfg (New-HVCfg)
        $r.State | Should -Be 'conflict'; $r.Detail | Should -Match $Match
    }
    It 'conflict: under 100 GB, not Fixed, network or substituted drive' {
        Add-HVEndState -W $global:HVWorld
        $global:HVWorld.Volumes['V'].Size = [int64]99GB
        (Get-DataVolumeState -Cfg (New-HVCfg)).Detail | Should -Match 'is only'
        $global:HVWorld.Volumes['V'].Size = [int64]7TB; $global:HVWorld.Volumes['V'].DriveType = 'CD-ROM'
        (Get-DataVolumeState -Cfg (New-HVCfg)).Detail | Should -Match 'CD-ROM drive'
        Reset-HV; Install-HVMocks
        $global:HVWorld.PSDrives['V'] = [pscustomobject]@{ Name = 'V' }
        (Get-DataVolumeState -Cfg (New-HVCfg)).Detail | Should -Match 'network or substituted'
    }
}
