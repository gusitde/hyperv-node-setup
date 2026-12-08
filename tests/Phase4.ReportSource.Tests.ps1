# Phase 4, the source of the report: the page names the version that scanned (meta.script), and a scan that is a day old or more is
# said to be old. Get-ScanAgeDays is tried with a table; the report is opened through the desktop in Phase4.ReportRuns.Tests.ps1.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-ScanAgeDays: whole days since the scan' {
    BeforeAll {
        $script:Plain = [System.Globalization.CultureInfo]::InvariantCulture
        $script:Ago = { param($Span) ((Get-Date) - $Span).ToString('yyyy-MM-dd HH:mm', $script:Plain) }
    }

    It 'a scan of this minute is 0 days old, a scan of 23 hours ago is 0, of 25 hours ago is 1' {
        Get-ScanAgeDays -ScannedAt (& $script:Ago ([timespan]::Zero)) | Should -Be 0
        Get-ScanAgeDays -ScannedAt (& $script:Ago ([timespan]::FromHours(23))) | Should -Be 0
        Get-ScanAgeDays -ScannedAt (& $script:Ago ([timespan]::FromHours(25))) | Should -Be 1
    }
    It 'three days ago is 3, ten days ago is 10, a year ago is 365 or 366' {
        Get-ScanAgeDays -ScannedAt (& $script:Ago ([timespan]::FromDays(3).Add([timespan]::FromMinutes(5)))) | Should -Be 3
        Get-ScanAgeDays -ScannedAt (& $script:Ago ([timespan]::FromDays(10).Add([timespan]::FromMinutes(5)))) | Should -Be 10
        Get-ScanAgeDays -ScannedAt (& $script:Ago ([timespan]::FromDays(366))) | Should -BeIn @(365, 366)
    }
    It 'a text that is not a time of the form 2026-12-08 09:41 is -1: <Text>' -ForEach @(
        @{ Text = '' }, @{ Text = 'x' }, @{ Text = 'unreadable' }, @{ Text = '2026-12-08' }, @{ Text = '2026-13-45 10:00' }
        @{ Text = '08.12.2026 09.41' }, @{ Text = '2026-12-08 09:41:30' }, @{ Text = '2026/12/08 09:41' }, @{ Text = '  ' }
    ) {
        Get-ScanAgeDays -ScannedAt $Text | Should -Be -1
    }
    It 'a null is -1, and the age does not depend on the language of the server' {
        Get-ScanAgeDays -ScannedAt $null | Should -Be -1
        $text = & $script:Ago ([timespan]::FromDays(2).Add([timespan]::FromMinutes(5)))
        Invoke-HVInCulture -Culture 'th-TH' -Script { Get-ScanAgeDays -ScannedAt $text } | Should -Be 2
        Invoke-HVInCulture -Culture 'fi-FI' -Script { Get-ScanAgeDays -ScannedAt $text } | Should -Be 2
    }
}

Describe 'Write-ReportSource: the line and the WARN of an old scan' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Saved = { param($At) [pscustomobject]@{ Meta = @{ scannedAt = $At }; HostSide = @{ Name = 'HV-NODE-01' }
                Scan = [pscustomobject]@{ Cluster = $null; Nodes = @(); Rows = @() } } }
        $script:Old = ((Get-Date).AddDays(-3).AddMinutes(-5)).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    }

    It 'a scan of today: the INFO line names it, no WARN' {
        $now = (Get-Date).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
        Write-ReportSource -Saved (& $script:Saved $now)
        (Get-HVLineMatch "^INFO From the scan of ${now}: HV-NODE-01").Count | Should -Be 1
        (Get-HVLineMatch '^WARN').Count | Should -Be 0
    }
    It 'a scan of three days ago: the INFO line, then a WARN that says 3 days and what to do' {
        Write-ReportSource -Saved (& $script:Saved $script:Old)
        (Get-HVLineMatch "^INFO From the scan of ${script:Old}: HV-NODE-01").Count | Should -Be 1
        $warn = '^WARN This scan is 3 day\(s\) old: the report shows both sides as they were then\. Choose phase 3 first for the figures of today\.$'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        @($global:HVLines).Count | Should -Be 2
        $global:HVLines[0] | Should -Match '^INFO '
    }
    It 'a time that cannot be read says no WARN (the age is not known)' {
        Write-ReportSource -Saved (& $script:Saved 'unreadable')
        (Get-HVLineMatch '^WARN').Count | Should -Be 0
    }
}

Describe 'Phase 4: the page is made from the scan, and the scan says which version made it' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Invoke-HVTestScan | Should -Be 0
    }

    It 'the page names the version that scanned, not the version that made the page' {
        $json = Read-HVScanJson
        $json.meta.script = '1.9.9-scan'
        Write-HVScanJson $json
        Invoke-HVTestReport | Should -Be 0
        $meta = (Get-HVSavedReport).meta
        $meta.script | Should -Be '1.9.9-scan'
        $meta.script | Should -Not -Be $script:ScriptVersion
    }
    It 'a scan that names no version: the page names the version that made it' {
        $json = Read-HVScanJson
        $json.meta.script = ''
        Write-HVScanJson $json
        Invoke-HVTestReport | Should -Be 0
        (Get-HVSavedReport).meta.script | Should -Be $script:ScriptVersion
    }
    It 'a scan of today: no WARN about its age, exit 0' {
        Invoke-HVTestReport | Should -Be 0
        (Get-HVLineMatch '^WARN This scan is ').Count | Should -Be 0
    }
    It 'a scan of three days ago: the report is made all the same, with the WARN before the steps, exit 0' {
        $json = Read-HVScanJson
        $json.meta.scannedAt = ((Get-Date).AddDays(-3).AddMinutes(-5)).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
        Write-HVScanJson $json
        Invoke-HVTestReport | Should -Be 0
        (Get-HVLineMatch '^WARN This scan is 3 day\(s\) old: the report shows both sides as they were then\.').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 4 is complete').Count | Should -Be 1
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.report.html') | Should -BeTrue
    }
}

Describe 'New-ReportData: meta.script comes from the scan' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Invoke-HVTestScan | Should -Be 0
        $script:Read = Read-ScanFile
    }

    It 'meta.script is the version in the scan (<Given>), or this version when the scan has none' -ForEach @(
        @{ Given = '2.0.0'; Expect = '2.0.0' }, @{ Given = '1.3.2'; Expect = '1.3.2' }, @{ Given = ''; Expect = $null }
    ) {
        $read = $script:Read
        $read.Meta['script'] = $Given
        $path = New-ReportPath -HostSide $read.HostSide -Nodes $read.Scan.Nodes
        $parts = @{ Meta = $read.Meta; HostSide = $read.HostSide; Scan = $read.Scan; Path = $path; Incoming = @($read.Scan.Rows) }
        $data = New-ReportData @parts -Policy $script:FitPolicy
        if ($null -eq $Expect) { $Expect = $script:ScriptVersion }
        $data.meta.script | Should -Be $Expect
    }
}
