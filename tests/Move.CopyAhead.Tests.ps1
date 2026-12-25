# Step 5 and step 16, the move by copy: the next block of a file is read while this one is written and counted into the checksum
# (S-COPYFAST-1 to S-COPYFAST-12), one case each, named after its id. Given is the set-up, When the action, Then and As measured by the
# assertions. The files are real files in the temp folder of the test (Helpers/Extra.MoveKeep.ps1). A block is made small for the
# test, so that a file of a few blocks is a small file; its checksum is compared with one that .NET takes of the whole file at once.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')

    # One disk of a copy list: a real file of $Bytes bytes, every block of it filled with another number, and the odd byte at the end.
    function New-HVAheadFile {
        param([int]$Bytes)
        $from = Add-HVKeepFile -Path 'C:\ClusterStorage\Volume1\APP-VM-01\APP-VM-01.vhdx' -Fqdn $global:HVKeepNode -Bytes 1
        $data = New-Object byte[] $Bytes
        for ($i = 0; $i -lt $Bytes; $i++) { $data[$i] = [byte](([math]::Floor($i / $script:CopyBlock) * 37 + $i % 251) % 256) }
        [System.IO.File]::WriteAllBytes($from, $data)
        return @{ From = $from; To = (Get-HVKeepOpen -Path 'V:\Hyper-V\APP-VM-01\APP-VM-01.vhdx'); Kind = 'disk'; Leaf = 'APP-VM-01.vhdx' }
    }

    # The SHA-256 of a real file, as hex, taken of all its bytes at once.
    function Get-HVAheadHash {
        param([string]$Path)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        return ([System.BitConverter]::ToString($sha.ComputeHash([System.IO.File]::ReadAllBytes($Path))) -replace '-', '')
    }

    # True when nobody holds the file open any more: it can be opened for this test alone.
    function Test-HVAheadFree {
        param([string]$Path)
        try { ([System.IO.File]::Open($Path, 'Open', 'ReadWrite', 'None')).Close(); return $true } catch { return $false }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A copy reads its next block while this one is written' {
    BeforeEach { Initialize-HVKeep; $script:CopyBlock = 8192 }

    It 'S-COPYFAST-1: a file of <bytes> bytes is copied whole and in order, and its checksum is that of the file' -ForEach @(
        @{ bytes = 0 }, @{ bytes = 1 }, @{ bytes = 8191 }, @{ bytes = 8192 }, @{ bytes = 8193 }
        @{ bytes = 16384 }, @{ bytes = 24576 }, @{ bytes = 40961 }, @{ bytes = 300007 }
    ) {
        $file = New-HVAheadFile -Bytes $bytes
        $hash = Copy-MoveFile -File $file -What 'Copying' -PollSeconds 1
        $file.Bytes | Should -Be $bytes
        [System.IO.File]::ReadAllBytes($file.To).Length | Should -Be $bytes
        $hash | Should -Be (Get-HVAheadHash $file.From)
        (Get-HVAheadHash $file.To) | Should -Be $hash
        (Get-MoveFileHash -Path $file.To -What 'Reading back' -PollSeconds 1) | Should -Be $hash
        (Test-HVAheadFree $file.From) -and (Test-HVAheadFree $file.To) | Should -BeTrue
    }

    It 'S-COPYFAST-2: while the first block is worked on, the second one is read already' {
        $file = New-HVAheadFile -Bytes 40000
        $global:HVAheadAt = @()
        $each = {
            param($buffer, $n)
            $until = [DateTime]::UtcNow.AddSeconds(3)
            $want = [math]::Min(40000, ($global:HVAheadAt.Count + 2) * 8192)
            while ($in.Position -lt $want -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 5 }
            $global:HVAheadAt += [int64]$in.Position
        }
        Read-MoveFileStream -Path $file.From -What 'Reading' -PollSeconds 1 -Each $each | Should -Be 40000
        $global:HVAheadAt -join ' ' | Should -Be '16384 24576 32768 40000 40000'
    }

    It 'S-COPYFAST-3: the numbers of a block are not touched by the read of the next one' {
        $file = New-HVAheadFile -Bytes 40000
        $data = [System.IO.File]::ReadAllBytes($file.From)
        $global:HVAheadBad = 0; $global:HVAheadDone = 0
        $each = {
            param($buffer, $n)
            Start-Sleep -Milliseconds 30
            for ($i = 0; $i -lt $n; $i += 97) { if ($buffer[$i] -ne $data[$global:HVAheadDone + $i]) { $global:HVAheadBad++ } }
            $global:HVAheadDone += $n
        }
        $null = Read-MoveFileStream -Path $file.From -What 'Reading' -PollSeconds 1 -Each $each
        "$global:HVAheadDone read, $global:HVAheadBad wrong" | Should -Be '40000 read, 0 wrong'
    }

    It 'S-COPYFAST-4: a piece that fails to be read ends the copy with what Windows says, and both files are closed' {
        $file = New-HVAheadFile -Bytes 40000
        $lock = [System.IO.File]::Open($file.From, 'Open', 'ReadWrite', 'ReadWrite')
        try {
            $lock.Lock(20000, 100)
            { Read-MoveFileStream -Path $file.From -What 'Reading' -PollSeconds 1 -Each { param($buffer, $n) } -Shared } |
                Should -Throw "$($file.From) could not be read: *locked a portion of the file*"
        }
        finally { $lock.Unlock(20000, 100); $lock.Close() }
        Test-HVAheadFree $file.From | Should -BeTrue
    }

    It 'S-COPYFAST-5: work on a block that fails stops the read at once: that error is said, and the file is closed' {
        $file = New-HVAheadFile -Bytes 40000
        $global:HVAheadAt = 0
        $each = { param($buffer, $n) $global:HVAheadAt++; if ($global:HVAheadAt -eq 2) { throw 'V:\x.vhdx could not be written: the disk is full' } }
        { Read-MoveFileStream -Path $file.From -What 'Reading' -PollSeconds 1 -Each $each } | Should -Throw 'V:\x.vhdx could not be written: the disk is full'
        $global:HVAheadAt | Should -Be 2
        Test-HVAheadFree $file.From | Should -BeTrue
    }

    It 'S-COPYFAST-6: a block that cannot be written stops the copy with the path and the words of Windows, and the copy can be removed' {
        $file = New-HVAheadFile -Bytes 40000
        $gone = { throw (New-Object System.IO.IOException "The specified network name is no longer available.`r`n") }
        { Invoke-MoveStream -Said 'X could not be written' -Call $gone } |
            Should -Throw 'X could not be written: The specified network name is no longer available.'
        $global:HVAheadEnds = 0
        Mock Invoke-MoveStream { throw "${Said}: The specified network name is no longer available." } -ParameterFilter {
            "$Call" -like '*EndWrite*' -and (++$global:HVAheadEnds) -eq 3
        }
        { Copy-MoveFile -File $file -What 'Copying' -PollSeconds 1 } | Should -Throw "$($file.To) could not be written: *no longer available."
        $file.Made | Should -BeTrue
        @(Remove-MoveCopies -List @($file)).Count | Should -Be 0
        [System.IO.File]::Exists($file.To) | Should -BeFalse
    }

    It 'S-COPYFAST-8: a disk that gives fewer bytes than it holds was not read, and a copy that ends early never counts as one' {
        $file = New-HVAheadFile -Bytes 40000
        $global:HVAheadEnds = 0
        Mock Invoke-MoveStream { 0 } -ParameterFilter { "$Call" -like '*EndRead*' -and (++$global:HVAheadEnds) -gt 2 }
        { Copy-MoveFile -File $file -What 'Copying' -PollSeconds 1 } | Should -Throw "$($file.From) could not be read to its end: 16384 of its 40000 bytes came"
        $file.Contains('Bytes') | Should -BeFalse
        $global:HVAheadEnds = 0
        { Get-MoveFileHash -Path $file.From -What 'Reading' -PollSeconds 1 } | Should -Throw '*to its end: 16384 of its 40000 bytes came'
        Test-HVAheadFree $file.From | Should -BeTrue
    }

    It 'S-COPYFAST-9: the copy has its size before its first block, and ends where the read ended (the file said <said> bytes)' -ForEach @(
        @{ said = 40000 }, @{ said = 90000 }, @{ said = 10000 }, @{ said = 0 }
    ) {
        $file = New-HVAheadFile -Bytes 40000
        $file.Kind = 'configuration'
        $global:HVAheadFrom = $file.From; $global:HVAheadTo = $file.To; $global:HVAheadAt = @()
        Mock Get-MoveFileLength { $said } -ParameterFilter { $Path -eq $global:HVAheadFrom }
        Mock Write-MoveReadBar { $global:HVAheadAt += (New-Object System.IO.FileInfo $global:HVAheadTo).Length }
        $hash = Copy-MoveFile -File $file -What 'Copying' -PollSeconds 1
        $global:HVAheadAt[0] | Should -Be ([math]::Max($said, 8192))
        $file.Bytes | Should -Be 40000
        [System.IO.File]::ReadAllBytes($file.To).Length | Should -Be 40000
        (Get-HVAheadHash $file.To) | Should -Be $hash
    }

    It 'S-COPYFAST-10: a volume without room for the file says so before the first block, and the empty copy can be removed' {
        $file = New-HVAheadFile -Bytes 40000
        Mock Invoke-MoveStream { throw "${Said}: There is not enough space on the disk." } -ParameterFilter { "$Call" -like '*SetLength($size)*' }
        Mock Read-MoveFileStream { throw 'a block was read' }
        { Copy-MoveFile -File $file -What 'Copying' -PollSeconds 1 } |
            Should -Throw "$($file.To) could not be made with its size of 39 KB: There is not enough space on the disk."
        @(Remove-MoveCopies -List @($file)).Count | Should -Be 0
        [System.IO.File]::Exists($file.To) | Should -BeFalse
    }

    It 'S-COPYFAST-11: both files are opened plain, so that the write to a share runs beside the checksum and not before it' {
        $file = New-HVAheadFile -Bytes 40000
        $global:HVAheadAt = @()
        Mock Write-MoveReadBar { $global:HVAheadAt += $Stream.IsAsync }
        Mock Invoke-MoveStream { $global:HVAheadAt += $out.IsAsync; & $Call } -ParameterFilter { "$Call" -like '*$out.BeginWrite*' }
        $null = Copy-MoveFile -File $file -What 'Copying' -PollSeconds 1
        $global:HVAheadAt.Count | Should -Be 10
        @($global:HVAheadAt | Where-Object { $_ }).Count | Should -Be 0
    }

    It 'S-COPYFAST-12: a read that brings fewer bytes than were asked for is written and counted with just these bytes' {
        $file = New-HVAheadFile -Bytes 100
        Mock Read-MoveFileStream { & $Each ([byte[]](1..100)) 40; & $Each ([byte[]](101..200)) 60; 100 }
        $hash = Copy-MoveFile -File $file -What 'Copying' -PollSeconds 1
        [System.IO.File]::ReadAllBytes($file.To) -join ' ' | Should -Be ((@(1..40) + @(101..160)) -join ' ')
        (Get-HVAheadHash $file.To) | Should -Be $hash
    }

    It 'S-COPYFAST-7: the bar says how much is done, how fast, and how long the rest takes: <said>' -ForEach @(
        @{ done = 30GB; total = 120GB; seconds = 300; said = '30.0 of 120.0 GB, 102 MB/s, about 15 min left'; percent = 25 }
        @{ done = 0; total = 120GB; seconds = 0; said = '0.0 of 120.0 GB, 0 MB/s'; percent = 0 }
        @{ done = 120GB; total = 120GB; seconds = 1200; said = '120.0 of 120.0 GB, 102 MB/s'; percent = 100 }
        @{ done = 2TB; total = 6TB; seconds = 20000; said = '2,048.0 of 6,144.0 GB, 105 MB/s, about 11 h 07 min left'; percent = 33 }
    ) {
        $now = Get-MoveReadProgress -Done $done -Total $total -Seconds $seconds
        $now.Status | Should -Be $said
        $now.Percent | Should -Be $percent
    }
}
