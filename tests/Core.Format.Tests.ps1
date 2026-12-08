# How the wizard writes sizes and numbers (Core/Format.ps1), and where it keeps its files (Core/Paths.ps1). The sizes of the tables of
# phase 1 (Format-Size) and of the scan (Format-GB) are written with a point and thousands separators in every language of Windows;
# a file lands next to the script, or in the TEMP folder when the folder of the script is not known.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Format-Size, Format-GB and Format-Number give the same text in every language' {
    BeforeAll { $script:Culture = [System.Threading.Thread]::CurrentThread.CurrentCulture }
    AfterEach { [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:Culture }

    It 'in <Culture>: the figures of the phase 1 tables and of the scan read as they do in English' -ForEach @(
        @{ Culture = 'de-DE' }, @{ Culture = 'fr-FR' }, @{ Culture = 'en-US' }
    ) {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
        Format-Size 7e12 | Should -BeExactly '7.00 TB'
        Format-Size 1234567890123 | Should -BeExactly '1.23 TB'
        Format-Size 500e9 | Should -BeExactly '500 GB'
        Format-Size 999.5e9 | Should -BeExactly '1,000 GB'
        Format-Size 12345e9 | Should -BeExactly '12.35 TB'
        Format-GB 1536 | Should -BeExactly '1.50 TB'
        Format-GB 12345 | Should -BeExactly '12.06 TB'
        Format-GB 64.5 | Should -BeExactly '65 GB'
        Format-GB $null | Should -BeExactly '?'
        Format-Number 1234567.891 2 | Should -BeExactly '1,234,567.89'
    }
    It 'the same text in the three languages, compared with each other' {
        $texts = foreach ($c in 'de-DE', 'fr-FR', 'en-US') {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($c)
            (Format-Size 6.37e12) + '|' + (Format-Size 1500e9) + '|' + (Format-GB 4096) + '|' + (Format-Number 25 1)
        }
        @($texts | Select-Object -Unique).Count | Should -Be 1
        $texts[0] | Should -BeExactly '6.37 TB|1.50 TB|4.00 TB|25.0'
    }
}

Describe 'Format-Number never writes a minus sign before a zero' {
    It '<Value> with <Decimals> decimals is <Want>' -ForEach @(
        @{ Value = -0.04; Decimals = 0; Want = '0' }, @{ Value = -0.04; Decimals = 1; Want = '0.0' }, @{ Value = -0.004; Decimals = 2; Want = '0.00' }
        @{ Value = -0.49; Decimals = 0; Want = '0' }, @{ Value = -0.0; Decimals = 0; Want = '0' }, @{ Value = -0.5; Decimals = 0; Want = '-1' }
        @{ Value = -0.05; Decimals = 1; Want = '-0.1' }, @{ Value = 0.04; Decimals = 1; Want = '0.0' }
    ) {
        Format-Number $Value $Decimals | Should -BeExactly $Want
    }
    It 'sizes and GB figures that round to zero from below have no minus sign either' {
        Format-GB -0.2 | Should -BeExactly '0 GB'
        Format-Size -1e8 | Should -BeExactly '0 GB'
    }
}

Describe 'Get-OutputPath' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-OutputPath'
    }
    AfterAll { Remove-Item 'function:global:Get-OutputPathReal' -ErrorAction SilentlyContinue }

    It 'a file lands in the folder of the script' {
        Mock Get-ScriptFolder { '/srv/wizard' }
        Get-OutputPathReal -Name 'HyperV-Node.scan.json' | Should -Be ([System.IO.Path]::Combine('/srv/wizard', 'HyperV-Node.scan.json'))
    }
    It 'when the folder of the script is not known it lands in the TEMP folder' {
        Mock Get-ScriptFolder { '' }
        Get-OutputPathReal -Name 'HyperV-Node.scan.json' | Should -Be ([System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), 'HyperV-Node.scan.json'))
    }
}
