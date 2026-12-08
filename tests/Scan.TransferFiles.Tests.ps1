# The scan (phase 3), part 10: the real file work of the transfer test, on a real temporary folder (no mocks of files):
# Measure-FileRate and Remove-TransferFiles. Measure-FileRate returns @{ MBps; Direct }; it tries the way past the file cache first
# and falls back to the cached way (Direct false); data goes in chunks of 4 MB.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Scan: the file work of the transfer test' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocksPrinting
        $script:Dir = Get-HVFolder
        $script:File = Join-Path $script:Dir 'rate.bin'
    }

    Context 'Measure-FileRate' {
        It 'write makes a file of exactly SizeMB (a multiple of the 4 MB chunk) and returns a rate above 0; read returns a rate' {
            $w = Measure-FileRate -Path $script:File -Mode write -SizeMB 8
            $w.MBps | Should -BeGreaterThan 0
            (Get-Item -LiteralPath $script:File).Length | Should -Be 8MB
            (Measure-FileRate -Path $script:File -Mode read).MBps | Should -BeGreaterThan 0
        }
        It 'the answer is @{ MBps; Direct }: the rate and whether the file cache was left out' {
            $w = Measure-FileRate -Path $script:File -Mode write -SizeMB 4
            @($w.Keys | Sort-Object) -join ',' | Should -Be 'Direct,MBps'
            $w.Direct | Should -BeOfType [bool]
            $w.MBps | Should -BeOfType [double]
        }
        It 'a write of 2 MB makes one whole block of 4 MB: a size is rounded up to whole blocks' {
            # A write past the file cache takes whole blocks only (Copy-RateData says so). The wizard itself asks for 1024 MB.
            $null = Measure-FileRate -Path $script:File -Mode write -SizeMB 2
            (Get-Item -LiteralPath $script:File).Length | Should -Be 4MB
        }
        It 'a missing file to read gives 0 and not direct (both ways failed)' {
            $r = Measure-FileRate -Path (Join-Path $script:Dir 'nothing.bin') -Mode read
            $r.MBps | Should -Be 0; $r.Direct | Should -BeFalse
        }
        It 'a folder that does not exist to write in gives 0' {
            $r = Measure-FileRate -Path (Join-Path $script:Dir 'no-folder/x.bin') -Mode write -SizeMB 4
            $r.MBps | Should -Be 0; $r.Direct | Should -BeFalse
        }
        It 'an empty file to read gives 0' {
            [System.IO.File]::WriteAllBytes($script:File, [byte[]]@())
            (Measure-FileRate -Path $script:File -Mode read).MBps | Should -Be 0
        }
        It 'a time limit of 0 seconds moves no data: 0' {
            (Measure-FileRate -Path $script:File -Mode write -SizeMB 8 -MaxSeconds 0).MBps | Should -Be 0
        }
        It 'Mode is validated: write or read only' {
            { Measure-FileRate -Path $script:File -Mode 'sideways' } | Should -Throw
        }
    }

    Context 'Remove-TransferFiles' {
        It 'deletes the test files of this script and nothing else, also those an earlier run left' {
            foreach ($n in 'HVNode-speedtest-aaaa1111.tmp', 'HVNode-speedtest-bbbb2222.tmp', 'keep.txt', 'HVNode-other.tmp') {
                [System.IO.File]::WriteAllText((Join-Path $script:Dir $n), 'x')
            }
            Remove-TransferFiles -Folder $script:Dir
            @(Get-ChildItem -LiteralPath $script:Dir -Filter 'HVNode-speedtest-*.tmp').Count | Should -Be 0
            Test-Path -LiteralPath (Join-Path $script:Dir 'keep.txt') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $script:Dir 'HVNode-other.tmp') | Should -BeTrue
        }
        It 'a folder that cannot be checked: a WARN, unless it is quiet; it never throws' {
            $gone = Join-Path $script:Dir 'no-such-folder'
            { Remove-TransferFiles -Folder $gone } | Should -Not -Throw
            (Get-HVLineMatch '^WARN The folder .*no-such-folder could not be checked for a test file left behind').Count | Should -Be 1
            Clear-HVRun
            Remove-TransferFiles -Folder $gone -Quiet
            $global:HVLines.Count | Should -Be 0
        }
        It 'it returns what may still be there: nothing left gives an empty list' {
            [System.IO.File]::WriteAllText((Join-Path $script:Dir 'HVNode-speedtest-aaaa1111.tmp'), 'x')
            $left = @(Remove-TransferFiles -Folder $script:Dir)
            $left.Count | Should -Be 0
            @(Remove-TransferFiles -Folder $script:Dir).Count | Should -Be 0
        }
        It 'a file that cannot be deleted is returned by its full name, with its WARN' {
            $file = Join-Path $script:Dir 'HVNode-speedtest-aaaa1111.tmp'
            [System.IO.File]::WriteAllText($file, 'x')
            Mock Remove-Item { }
            $left = @(Remove-TransferFiles -Folder $script:Dir)
            $left | Should -Be @($file)
            (Get-HVLineMatch '^WARN The test file .*HVNode-speedtest-aaaa1111\.tmp could not be deleted: delete it by hand\.$').Count | Should -Be 1
        }
        It 'a folder that cannot be read is returned as a text that says what to look for, unless it is quiet' {
            $gone = Join-Path $script:Dir 'no-such-folder'
            $left = @(Remove-TransferFiles -Folder $gone)
            $left.Count | Should -Be 1
            $left[0] | Should -Be "$gone (not checked: look for HVNode-speedtest-*.tmp there)"
            @(Remove-TransferFiles -Folder $gone -Quiet).Count | Should -Be 0
        }
    }
}
