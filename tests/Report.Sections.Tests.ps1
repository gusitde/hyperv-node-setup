# The sizing report (phase 4), part 7: what the sizing writes on the console (the sizing lines, the fit verdict, the move line, the
# findings, the VM tables): the functions of Report/Sections.ps1. "processors run out first" but "memory runs out first"; a node
# missing from the scan: the verdict is never a plain yes.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the lines of the sizing on the console' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocksPrinting
        $script:Verdict = {
            param($Over = @{}, [int]$Missing = 0)
            $data = New-HVScanData -Fit (New-HVScanFit $Over)
            $data.cluster.missingNodes = $Missing
            Clear-HVRun
            Write-ReportFitVerdict -Data $data
            return , @($global:HVLines)
        }
    }

    Context 'Write-ReportFitVerdict' {
        It 'all fit: OK, and the number of VMs' {
            $l = & $script:Verdict @{ vms = 4; fitCount = 4 }
            $l.Count | Should -Be 1; $l[0] | Should -Be 'OK Fit: all 4 VM(s) fit comfortably on this host'
        }
        It 'memory runs out first: "memory runs out first" (a singular verb)' {
            $l = & $script:Verdict @{ vms = 4; fitCount = 3; fitsAll = $false; limit = 'memory' }
            $l[0] | Should -Be 'WARN Fit: 3 of 4 VM(s) fit comfortably, the smallest first; memory runs out first'
        }
        It 'processors run out first: "processors run out first" (a plural verb)' {
            $l = & $script:Verdict @{ vms = 4; fitCount = 2; fitsAll = $false; limit = 'processors' }
            $l[0] | Should -Be 'WARN Fit: 2 of 4 VM(s) fit comfortably, the smallest first; processors run out first'
        }
        It 'disk runs out first' {
            $l = & $script:Verdict @{ vms = 4; fitCount = 0; fitsAll = $false; limit = 'disk' }
            $l[0] | Should -Be 'WARN Fit: 0 of 4 VM(s) fit comfortably, the smallest first; disk runs out first'
        }
        It 'a host that was not read: FAIL naming what could not be read; no yes' {
            $l = & $script:Verdict @{ judged = $false; unknown = @('memory', 'data volume'); fitsAll = $false; fitCount = 0 }
            $l | Should -Be @("FAIL Fit: cannot be judged: this host's memory and data volume could not be read")
        }
        It 'no VM in the fit: INFO' {
            (& $script:Verdict @{ vms = 0; fitCount = 0 })[0] | Should -Be 'INFO Fit: no VM of the cluster is in the fit'
        }
        It 'a node missing from the scan: never a plain yes, the line is a WARN and says so' {
            $l = & $script:Verdict @{ vms = 4; fitCount = 4 } 1
            $l[0] | Should -Be 'WARN Fit: all 4 VM(s) fit comfortably on this host; 1 node(s) are missing from the scan, so this counts the scanned VMs only'
        }
        It 'VMs counted without their disks: a WARN with their number' {
            $l = & $script:Verdict @{ vms = 4; fitCount = 4; noSize = 2 }
            $l[0] | Should -Be 'WARN Fit: all 4 VM(s) fit comfortably on this host; 2 VM(s) are counted without their disks (size not readable)'
        }
        It 'a missing node, VMs without a size and a limit: the notes follow in this order' {
            $l = & $script:Verdict @{ vms = 4; fitCount = 3; fitsAll = $false; limit = 'memory'; noSize = 1 } 2
            $l[0] | Should -Be ('WARN Fit: 3 of 4 VM(s) fit comfortably, the smallest first; memory runs out first; 2 node(s) are missing from the scan,' +
                ' so this counts the scanned VMs only; 1 VM(s) are counted without their disks (size not readable)')
        }
    }

    Context 'the time and the move line' {
        It 'the time as words: <Name>' -ForEach @(
            @{ Name = 'nothing'; E = @{ dataGB = 0; hours = 0.0 }; Want = 'nothing to transfer' }
            @{ Name = 'no rate'; E = @{ dataGB = 50; hours = $null }; Want = 'time unknown' }
            @{ Name = 'a few minutes'; E = @{ dataGB = 5; hours = 0.0 }; Want = 'a few minutes of transfer' }
            @{ Name = 'one tenth'; E = @{ dataGB = 50; hours = 0.1 }; Want = 'about 0.1 hours of transfer' }
            @{ Name = 'hours'; E = @{ dataGB = 600; hours = 12.34 }; Want = 'about 12.3 hours of transfer' }
            @{ Name = 'thousands'; E = @{ dataGB = 600; hours = 1234.5 }; Want = 'about 1,234.5 hours of transfer' }
        ) { Get-ReportTimeText -Estimate $E | Should -Be $Want }
        It 'the move line: <Basis>' -ForEach @(
            @{ Basis = 'measured'; Want = 'INFO Move: 607 GB to transfer for the VMs in the fit; about 0.7 hours of transfer (240 MB/s, measured with N1)' }
            @{ Basis = 'assumed'; Want = ('INFO Move: 607 GB to transfer for the VMs in the fit; about 0.7 hours of transfer ' +
                '(240 MB/s, assumed from the 10.0 Gbps link)') }
            @{ Basis = 'none'; Want = 'INFO Move: 607 GB to transfer for the VMs in the fit; about 0.7 hours of transfer (no rate known)' }
        ) {
            $data = New-HVScanData -Path @{ node = 'N1'; linkGbps = 10 }
            $data.estimate = @{ dataGB = 607; rateMBps = 240; hours = 0.7; basis = $Basis }
            Clear-HVRun
            Write-ReportMoveLine -Data $data
            $global:HVLines | Should -Be @($Want)
        }
        It 'a move of 2048 GB is written in TB' {
            $data = New-HVScanData
            $data.estimate = @{ dataGB = 2048; rateMBps = 0; hours = $null; basis = 'none' }
            Clear-HVRun
            Write-ReportMoveLine -Data $data
            $global:HVLines[0] | Should -Be 'INFO Move: 2.00 TB to transfer for the VMs in the fit; time unknown (no rate known)'
        }
    }
}
