# The sizing report (phase 4), part 6: the findings of the Checks tab about the transfer rate: measured, tried without success,
# not measured. The INFO for 'not measured' says "choose phase 3 again and say yes to the transfer test"; figures are written by
# Format-Number in invariant culture. A measured transfer whose write rate is 0 says "could not be measured", is a WARN and adds that
# the move time rests on the network rate alone (Add-ReportMeasuredCheck).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the findings about the transfer rate' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $script:Path = {
            param($Over = @{})
            $p = @{ measured = $true; node = 'N1'; sizeMB = 1024; downloadMBps = 880.4; uploadMBps = 905.2; diskWriteMBps = 310.5
                error = ''; direct = $true; capped = $false; linkGbps = 25 }
            foreach ($k in $Over.Keys) { $p[$k] = $Over[$k] }
            return $p
        }
        $script:Transfer = {
            param($Over = @{})
            return , @(Get-ReportChecks -Data (New-HVScanData -Path (& $script:Path $Over)))
        }
        $script:Measured = { param($Over = @{}) return (Find-HVScanCheck (& $script:Transfer $Over) 'Path' '^Transfer measured')[0] }
    }

    Context 'measured' {
        It 'the transfer: measured gives PASS with the rates of the node and of the data volume' {
            $f = & $script:Measured
            $f.level | Should -Be 'PASS'
            $f.title | Should -Be "Transfer measured with N1: 880 MB/s from the node, 905 MB/s to it; this host's data volume takes 311 MB/s"
            $f.detail | Should -Be ("A test file of 1024 MB, written to and read from the node's system drive under its management name (SMB)." +
                " A real move reads the VMs from the cluster's storage and may use other network cards: take the figure as a floor, not as a promise.")
        }
        It 'the volume is the slowest stage: a second WARN with both rates' {
            $f = (Find-HVScanCheck (& $script:Transfer) 'Path' 'data volume is the slowest stage')[0]
            $f.level | Should -Be 'WARN'; $f.title | Should -Be "This host's data volume is the slowest stage: 311 MB/s against 880 MB/s from the network"
            $f.detail | Should -Match 'A parity volume \(RAID 5\) writes slowly'
        }
        It 'the volume is not the slowest stage: no such finding' {
            $c = & $script:Transfer @{ diskWriteMBps = 900 }
            (Find-HVScanCheck $c 'Path' 'slowest stage').Count | Should -Be 0
        }
        It 'a pass that could not leave the file cache out: WARN, and the figure may be too high' {
            $f = & $script:Measured @{ direct = $false }
            $f.level | Should -Be 'WARN'; $f.detail | Should -Match 'On one pass the file cache could not be left out: that figure may be too high\.$'
        }
        It 'a figure cut to the link speed says so' {
            $f = & $script:Measured @{ capped = $true }
            $f.level | Should -Be 'PASS'; $f.detail | Should -Match 'A figure above what the link can carry was cut to the link speed\.$'
        }
        It 'a write rate of 0: "could not be measured", a WARN, and the move time rests on the network rate alone' {
            $f = & $script:Measured @{ diskWriteMBps = 0 }
            $f.level | Should -Be 'WARN'
            $f.title | Should -Be ('Transfer measured with N1: 880 MB/s from the node, 905 MB/s to it; ' +
                "the write rate of this host's data volume could not be measured")
            $f.detail | Should -Match 'The move time rests on the network rate alone\.$'
        }
        It 'a write rate of 0: no finding about a slowest stage (there is no figure to compare)' {
            (Find-HVScanCheck (& $script:Transfer @{ diskWriteMBps = 0 }) 'Path' 'slowest stage').Count | Should -Be 0
        }
        It 'a write rate that was measured does not say so' {
            (& $script:Measured).title | Should -Not -Match 'could not be measured'
            (& $script:Measured).detail | Should -Not -Match 'network rate alone'
        }
        It 'a write rate of 0 and the file cache: both notes are in the detail' {
            $f = & $script:Measured @{ diskWriteMBps = 0; direct = $false }
            $f.detail | Should -Match 'may be too high\. The move time rests on the network rate alone\.$'
        }
    }

    Context 'not measured' {
        It 'not measured gives INFO naming phase 3 and the assumption: 30 % of the link speed' {
            $f = (Find-HVScanCheck (& $script:Transfer @{ measured = $false }) 'Path' 'was not measured')[0]
            $f.level | Should -Be 'INFO'; $f.title | Should -Be 'The transfer rate was not measured'
            $f.detail | Should -Be ('The move time rests on an assumption: 30 % of the link speed (25.0 Gbps, the fastest connected card of the slower side,' +
                ' which need not be the card a move uses). For a measured rate choose phase 3 again and say yes to the transfer test.')
        }
        It 'a transfer test that did not work: WARN with the reason and the assumption' {
            $f = (Find-HVScanCheck (& $script:Transfer @{ measured = $false; error = 'the test file could not be written' }) 'Path' 'did not work')[0]
            $f.level | Should -Be 'WARN'; $f.title | Should -Be 'The transfer test did not work'
            $f.detail | Should -Match '^the test file could not be written\. The move time rests on an assumption: 30 %'
        }
        It 'no finding of a measured transfer when nothing was measured' {
            (Find-HVScanCheck (& $script:Transfer @{ measured = $false }) 'Path' '^Transfer measured').Count | Should -Be 0
        }
    }
}
