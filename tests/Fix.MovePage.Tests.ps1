# Phase 5, the page: the WARN line about a record of the moves that another computer wrote says what
# really happens to that file: before the first move or change of a cluster role, phase 5 copies it to
# HyperV-Node.moves.<computer>.json and then writes this server's own record in its place. The second test holds the sentence to what
# the record code does (Write-MoveRecordFile). ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the record of another computer on the page' {
    BeforeEach { Initialize-HVP5 }
    It 'the WARN line says that it is not used, where it is copied before the first change, and that without the copy nothing is changed' {
        $path = Set-HVMoveProof -Care 'proven' -Computer 'OTHER-PC'
        $copy = $path -replace '\.json$', '.OTHER-PC.json'
        $null = Invoke-HVP5 -Answers @('4')
        $said = ('^WARN ' + [regex]::Escape($path) + ' was written on OTHER-PC: it is not used\. Before the first move or change of a cluster ' +
            'role, phase 5 copies it to ' + [regex]::Escape($copy) + ' and then writes this server''s own record in its place; when that copy ' +
            'cannot be made, nothing is changed\.$')
        (Get-HVLineMatch $said).Count | Should -Be 1
        [System.IO.File]::Exists($copy) | Should -BeFalse
    }
    It 'what the line says is what the record code does: the first write keeps the file of the other computer as that copy' {
        $path = Set-HVMoveProof -Care 'proven' -Computer 'OTHER-PC'
        $copy = $path -replace '\.json$', '.OTHER-PC.json'
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $record = Read-MoveRecord
        $record.State | Should -Be 'other'
        Write-MoveRecordFile -Record $record
        [System.IO.File]::ReadAllBytes($copy) | Should -Be $bytes
        [System.IO.File]::ReadAllText($path) | Should -Not -Match 'OTHER-PC'
    }
}
