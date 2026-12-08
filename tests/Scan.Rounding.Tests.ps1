# The figures: Format-Number rounds a half UP (away from zero) on every PowerShell and in every language
# of the server, with a point and thousands separators; Get-FitCount with no VM counts none, and Get-FitSummary then says fitsAll.
# (Windows PowerShell 5.1 rounds 64.5 to 65 and PowerShell 7 to 64 when the formatter is left to do it.) Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Totals = @{ MemHost = 8; CpuHost = 2; UsedNow = 100 }
    $script:Caps = @{ Mem = 40; Cpu = 64; Disk = 500 }
}
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Format-Number: a half is rounded up' {
    BeforeAll { $script:Culture = [System.Threading.Thread]::CurrentThread.CurrentCulture }
    AfterEach { [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:Culture }

    It '<Value> with <Decimals> decimals is <Want>' -ForEach @(
        @{ Value = 64.5; Decimals = 0; Want = '65' }, @{ Value = 310.5; Decimals = 0; Want = '311' }
        @{ Value = 0.5; Decimals = 0; Want = '1' }, @{ Value = 1.5; Decimals = 0; Want = '2' }, @{ Value = 2.5; Decimals = 0; Want = '3' }
        @{ Value = 0.125; Decimals = 2; Want = '0.13' }, @{ Value = 0.375; Decimals = 2; Want = '0.38' }
        @{ Value = 2.25; Decimals = 1; Want = '2.3' }
        @{ Value = 64.4; Decimals = 0; Want = '64' }, @{ Value = 0; Decimals = 0; Want = '0' }, @{ Value = 0; Decimals = 2; Want = '0.00' }
    ) {
        Format-Number $Value $Decimals | Should -BeExactly $Want
    }
    It 'negative values are rounded away from zero: <Value> is <Want>' -ForEach @(
        @{ Value = -64.5; Decimals = 0; Want = '-65' }, @{ Value = -0.125; Decimals = 2; Want = '-0.13' }
        @{ Value = -310.5; Decimals = 0; Want = '-311' }, @{ Value = -2.4; Decimals = 0; Want = '-2' }
    ) {
        Format-Number $Value $Decimals | Should -BeExactly $Want
    }
    It 'thousands separators and a point, whatever the figure: <Value> is <Want>' -ForEach @(
        @{ Value = 1234.5; Decimals = 1; Want = '1,234.5' }, @{ Value = 1234567; Decimals = 0; Want = '1,234,567' }
        @{ Value = 1234567.5; Decimals = 0; Want = '1,234,568' }, @{ Value = 1023.5; Decimals = 0; Want = '1,024' }
        @{ Value = 999.5; Decimals = 0; Want = '1,000' }, @{ Value = 12345.125; Decimals = 2; Want = '12,345.13' }
    ) {
        Format-Number $Value $Decimals | Should -BeExactly $Want
    }
    It 'a value that arrives as text is read with a point: "64.5" is 65' {
        Format-Number '64.5' | Should -BeExactly '65'
    }
    It 'in the language <Culture> the result is the same' -ForEach @(
        @{ Culture = 'de-DE' }, @{ Culture = 'fr-FR' }, @{ Culture = 'en-US' }, @{ Culture = 'sv-SE' }
    ) {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
        Format-Number 64.5 | Should -BeExactly '65'
        Format-Number 1234.125 2 | Should -BeExactly '1,234.13'
        Format-Number 1234567 | Should -BeExactly '1,234,567'
    }
    It 'Format-GB rounds the same way: 64.5 GB is 65 GB, and 1536 GB is 1.50 TB' {
        Format-GB 64.5 | Should -BeExactly '65 GB'
        Format-GB 1536 | Should -BeExactly '1.50 TB'
    }
}

Describe 'Get-FitCount: no VM, none counted' {
    It 'no order at all: 0 and no limit' {
        $fit = Get-FitCount -Order $null -Totals $script:Totals -Caps $script:Caps
        $fit.Count | Should -Be 0
        $fit.Limit | Should -BeExactly ''
    }
    It 'an empty order: 0 and no limit' {
        $fit = Get-FitCount -Order @() -Totals $script:Totals -Caps $script:Caps
        $fit.Count | Should -Be 0
        $fit.Limit | Should -BeExactly ''
    }
    It 'one VM that fits is counted, one that is too big names what ran out first and is left out' {
        $small = [pscustomobject]@{ Vm = [pscustomobject]@{ memNeedGB = 8; cpu = 2 }; Disk = 50 }
        $big = [pscustomobject]@{ Vm = [pscustomobject]@{ memNeedGB = 64; cpu = 2 }; Disk = 50 }
        $fit = Get-FitCount -Order @($big, $small) -Totals $script:Totals -Caps $script:Caps
        $fit.Count | Should -Be 1
        $fit.Limit | Should -Be 'memory'
    }
}

Describe 'Get-FitSummary: no incoming VM' {
    BeforeEach {
        $hostCap = [pscustomobject]@{ known = $true; logical = 16; memoryGB = 64 }
        $volume = @{ sizeGB = 1000; freeGB = 800 }
        $hostVMs = @([pscustomobject]@{ memNeedGB = 8; cpu = 2 })
        $script:Fit = Get-FitSummary -HostCap $hostCap -Volume $volume -HostVMs $hostVMs -Incoming @() -Policy $script:FitPolicy
    }

    It 'nothing is counted and everything fits: fitCount 0, fitsAll true, judged' {
        $script:Fit.vms | Should -Be 0
        $script:Fit.fitCount | Should -Be 0
        $script:Fit.fitsAll | Should -BeTrue
        $script:Fit.judged | Should -BeTrue
    }
}
