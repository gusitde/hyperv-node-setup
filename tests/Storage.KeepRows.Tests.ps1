# The "keep" rows of the STORAGE list: a volume with a letter can be used as it is under its own letter, and a
# volume that something uses by its letter offers only that. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Keep rows: what the STORAGE list offers' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Share = [pscustomobject]@{ Name = 'Data'; Type = 0; Path = 'E:\Data' }
    }

    It 'a lettered volume gives a volume row and a keep row; a volume without a letter gives only the volume row' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 4 | Out-Null
        $keys = @(Get-HVCands | Where-Object Kind -ne 'disk' | ForEach-Object Key)
        $keys | Should -Be @('E:', 'keep E:', 'Disk0Part4')
    }
    It 'a letter in use: only the keep row, with the users in its What' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        $global:HVWorld.Shares = @($script:Share)
        @(Get-HVCands | Where-Object Kind -ne 'disk' | ForEach-Object Key) | Should -Be @('keep E:')
        (@(Get-HVCands | Where-Object Key -eq 'keep E:')[0]).What | Should -Be 'in use, keeps the letter E: (share Data)'
    }
    It 'a volume whose letter a share uses is an asis row with the user as the reason' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' | Out-Null
        $global:HVWorld.Shares = @([pscustomobject]@{ Name = 'Data'; Type = 0; Path = 'E:\\Data' })
        @(Get-HVCands | ForEach-Object Key) | Should -Not -Contain 'E:' -Because 'a letter in use cannot move'
        $r = @(Get-HVCands | Where-Object Key -eq 'keep E:')[0]
        $r.Kind | Should -Be 'asis'
        $r.Users | Should -Be 'share Data'
        $r.Letter | Should -Be 'E'
        $r.What | Should -Be 'in use, keeps the letter E: (share Data)'
        Get-PlaceId $r | Should -Be 'asis:UID-BOOT:1048576'
    }
    It 'a volume with the page-file letter is an asis row (Windows, the page file ...); C: is never a row' {
        $W = $global:HVWorld
        $W.PageFile = 'D:\\pagefile.sys'
        Add-HVPart -W $W -Disk 0 -Num 3 -Letter 'C' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 4 -Letter 'D' | Out-Null
        $rows = @(Get-HVCands | Where-Object { $_.Kind -ne 'disk' })
        ($rows | ForEach-Object Key) | Should -Be @('keep D:')
        $rows[0].Kind | Should -Be 'asis'
        $rows[0].Users | Should -Be 'Windows, the page file, this script, its log or TEMP'
    }
    It 'the step explains the place (Get-SetupStorageNotes); there is no separate list of notes (Write-StorageNotes)' {
        Get-Command -Name Write-StorageNotes -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        Get-Command -Name Get-SetupStorageNotes -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        (Get-HVSourceText) | Should -Not -Match 'Write-StorageNotes'
    }
}

Describe 'Keep rows: how they are shown and resolved' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E' -Label 'Data' | Out-Null
        $global:HVWorld.Shares = @([pscustomobject]@{ Name = 'Data'; Type = 0; Path = 'E:\Data' })
    }

    It 'Show-Storage and Format-StorageLine show the Now column for asis too' {
        $rows = Get-HVCands
        $asis = $rows | Where-Object Key -eq 'keep E:'
        Format-StorageLine $asis | Should -Match "E: 'Data' NTFS"
        Mock Write-Table { $global:HVTable = @($Rows) }
        Show-Storage $rows
        (@($global:HVTable | Where-Object Key -eq 'keep E:')[0]).Now | Should -Match "E: 'Data' NTFS"
        (@($global:HVTable | Where-Object Key -eq 'Disk1')[0]).Now | Should -Be '-'
    }
    It 'the window label ends with "a volume in use keeps its letter."' {
        Mock Show-MarkDialog { @{ Indexes = @(0); Cancelled = $false; Shown = $true } }
        $null = Select-Storage -Rows @(Get-HVCands) -Letter 'V'
        $label = "^Mark the ONE place for the VMs; Hyper-V's folders go there\. A 'keep' line keeps its own drive letter; " +
        'any other place gets V:\. An existing volume keeps its data\.$'
        Should -Invoke Show-MarkDialog -Times 1 -Exactly -ParameterFilter { $Label -match $label }
    }
    It 'DataTarget E: (no identity) with only the keep row gives the in-use Why and the DriveLetter Fix' {
        $r = Resolve-DataTarget -Cfg ([pscustomobject]@{ DataTarget = 'E:'; DataTargetId = '' }) -Rows @(Get-HVCands)
        $r.Row | Should -BeNullOrEmpty
        $r.Why | Should -Be 'E: is in use (share Data) and keeps its letter'
        $r.Fix | Should -Be 'To put the VMs on it as it is, set DriveLetter to E and DataTarget to empty.'
    }
    It 'a settings file with DataTarget E: ends phase 1 with that FAIL line, exit 1, no change' {
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ DataTarget = 'E:' })) | Should -Be 1
        $text = '^FAIL E: is in use \(share Data\) and keeps its letter\. To put the VMs on it as it is, ' +
        'set DriveLetter to E and DataTarget to empty\.$'
        (Get-HVLineMatch $text).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
