# A record of the moves that another computer wrote is never written over without a copy being kept: the first save of this server
# copies it, byte for byte, to HyperV-Node.moves.<computer>.json next to it, reads the copy back and says where it is. A copy that
# cannot be made stops the save: the other computer's record stays as it was. Texts of an entry that are too long for the record are
# cut when they are written, so that they are read back. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Every name a copy of the record of OTHER-SRV may get is taken by an older copy (.json, then .2.json to .99.json).
    function script:Set-TakenCopyNames {
        $base = Join-Path (Split-Path -Parent (Get-MoveRecordPath)) 'HyperV-Node.moves.OTHER-SRV'
        [System.IO.File]::WriteAllText("$base.json", 'older')
        foreach ($n in 2..99) { [System.IO.File]::WriteAllText("$base.$n.json", 'older') }
    }
}
AfterAll { Restore-HVEnvironment }

Describe "Another computer's record and the first save of this server" {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Path = Get-MoveRecordPath
        $script:Dir = Split-Path -Parent $script:Path
        $null = Set-HVMoveProof -Computer 'OTHER-SRV' -Node 'azl-n9.corp.example'
        $script:Bytes = [System.IO.File]::ReadAllBytes($script:Path)
        $script:Copy = Join-Path $script:Dir 'HyperV-Node.moves.OTHER-SRV.json'
    }
    It 'the copy holds what was there, byte for byte; the record is this server''s own afterwards; a line says where the copy is' {
        $r = Read-MoveRecord
        $r.State | Should -Be 'other'
        Save-MoveRecord -Record $r | Should -BeTrue
        [System.IO.File]::Exists($script:Copy) | Should -BeTrue
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:Copy)) | Should -BeExactly ([Convert]::ToBase64String($script:Bytes))
        (Get-Content -LiteralPath $script:Path -Raw | ConvertFrom-Json)._computer | Should -Be "$env:COMPUTERNAME"
        $line = '^INFO The record of the moves that OTHER-SRV wrote is kept as .*HyperV-Node\.moves\.OTHER-SRV\.json: this server writes its own record '
        @(Get-HVLineMatch ($line + 'in its place\.$')).Count | Should -Be 1
    }
    It 'the second and the third save keep no further copy: the other record is kept once, and still holds what was there' {
        $r = Read-MoveRecord
        $null = Save-MoveRecord -Record $r
        $null = Save-MoveRecord -Record $r
        $null = Save-MoveRecord -Record $r
        @(Get-ChildItem -LiteralPath $script:Dir -Filter 'HyperV-Node.moves.*.json').Name | Should -Be @('HyperV-Node.moves.OTHER-SRV.json')
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:Copy)) | Should -BeExactly ([Convert]::ToBase64String($script:Bytes))
    }
    It 'a copy of that name kept before is never written over: the new copy gets a number' {
        [System.IO.File]::WriteAllText($script:Copy, 'an older copy')
        $null = Save-MoveRecord -Record (Read-MoveRecord)
        [System.IO.File]::ReadAllText($script:Copy) | Should -Be 'an older copy'
        $second = Join-Path $script:Dir 'HyperV-Node.moves.OTHER-SRV.2.json'
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($second)) | Should -BeExactly ([Convert]::ToBase64String($script:Bytes))
    }
    It 'the save before a change (Save-MoveIntent) keeps the copy too, and the entry is read back' {
        $r = Read-MoveRecord
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01'
        $entry = ConvertTo-MoveEntry -Entry (New-HVMoveEntry -Vm $vm -Way 'to the cluster' -Result 'moving')
        Save-MoveIntent -Record $r -Entry $entry
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:Copy)) | Should -BeExactly ([Convert]::ToBase64String($script:Bytes))
        @((Read-MoveRecord).Moves).Count | Should -Be 1
    }
    It 'a computer name that is no computer name: the copy is named another-computer' {
        $null = Set-HVMoveProof -Computer ('ab' + [char]27 + 'cd')
        $bytes = [System.IO.File]::ReadAllBytes($script:Path)
        $null = Save-MoveRecord -Record (Read-MoveRecord)
        $copy = Join-Path $script:Dir 'HyperV-Node.moves.another-computer.json'
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($copy)) | Should -BeExactly ([Convert]::ToBase64String($bytes))
    }
    It 'a copy that cannot be made (every name for it is taken): the save fails with a WARN line, the other record is not written over' {
        Set-TakenCopyNames
        Save-MoveRecord -Record (Read-MoveRecord) | Should -BeFalse
        @(Get-HVLineMatch '^WARN The record of the moves could not be saved .*the names for a copy of .* are all taken').Count | Should -Be 1
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:Path)) | Should -BeExactly ([Convert]::ToBase64String($script:Bytes))
    }
    It 'Save-MoveIntent with a copy that cannot be made: nothing is changed, the step would fail before any change' {
        Set-TakenCopyNames
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01'
        $entry = ConvertTo-MoveEntry -Entry (New-HVMoveEntry -Vm $vm -Way 'to the cluster' -Result 'moving')
        { Save-MoveIntent -Record (Read-MoveRecord) -Entry $entry } | Should -Throw '*nothing is changed*'
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:Path)) | Should -BeExactly ([Convert]::ToBase64String($script:Bytes))
    }
}

Describe 'Texts of an entry too long for the record are cut when it is written' {
    BeforeEach { Initialize-HVMoveTest }
    It 'a result of 400 characters is written as 300, ends in ..., and is read back as it was written' {
        $r = Read-MoveRecord
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01'
        $entry = ConvertTo-MoveEntry -Entry (New-HVMoveEntry -Vm $vm -Way 'to the cluster' -Result 'moved')
        $entry.result = 'not moved: ' + ('x' * 389)
        $entry.note = 'n' * 301
        Add-MoveEntry -Record $r -Entry $entry
        Save-MoveRecord -Record $r | Should -BeTrue
        $back = @((Read-MoveRecord).Moves)[0]
        $back.result.Length | Should -Be 300
        $back.result | Should -BeLike 'not moved: xxx*...'
        $back.note.Length | Should -Be 300
    }
}
