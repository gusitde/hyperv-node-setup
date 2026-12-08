# The sizing report (phase 4), part 9: the report page and the VM list written next to the answers file (Write-SizingReport,
# Save-VMList).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: writing the page and the VM list' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        $script:Out = Join-Path (Get-HVFolder) 'HyperV-Node.report.html'
        $script:Json = {
            param($Page)
            $html = Get-Content -LiteralPath $Page -Raw
            return [regex]::Match($html, '(?s)<script id="report-data" type="application/json">(.*?)</script>').Groups[1].Value
        }
    }

    Context 'Write-SizingReport' {
        It 'writes the template with the data put in, next to the answers file; the JSON parses' {
            $data = [ordered]@{ meta = @{ script = '1.4.0' }; fit = @{ fitCount = 3 }; vms = @(@{ name = 'A' }) }
            $page = Write-SizingReport -Data $data
            $page | Should -Be $script:Out
            Test-Path $page | Should -BeTrue
            $json = & $script:Json $page
            $json | Should -Not -BeNullOrEmpty
            $j = $json | ConvertFrom-Json
            $j.fit.fitCount | Should -Be 3; $j.vms[0].name | Should -Be 'A'; $j.meta.script | Should -Be '1.4.0'
            (Get-Content -LiteralPath $page -Raw) | Should -Not -Match '__REPORT_DATA__'
        }
        It 'a VM name that closes the script block cannot end it: every less-than sign is written as an escape' {
            $evil = '</script><b>x'
            $page = Write-SizingReport -Data ([ordered]@{ vms = @(@{ name = $evil }) })
            $html = Get-Content -LiteralPath $page -Raw
            $tpl = Get-Content -LiteralPath (Join-Path $global:HVRoot 'REPORT-TEMPLATE.html') -Raw
            ([regex]::Matches($html, '</script>')).Count | Should -Be ([regex]::Matches($tpl, '</script>')).Count
            $json = & $script:Json $page
            $json | Should -Match '\\u003c/script>\\u003cb>x'
            ($json | ConvertFrom-Json).vms[0].name | Should -Be $evil
        }
        It 'a missing template: a WARN and no file' {
            Mock Get-ReportTemplatePath { Join-Path (Get-HVFolder) 'no-template.html' }
            Write-SizingReport -Data ([ordered]@{ a = 1 }) | Should -BeExactly ''
            Test-Path $script:Out | Should -BeFalse
            (Get-HVLineMatch '^WARN REPORT-TEMPLATE.html is not next to the script').Count | Should -Be 1
        }
        It 'no folder of the script (no template path at all): the same WARN and no file' {
            Mock Get-ReportTemplatePath { '' }
            Write-SizingReport -Data ([ordered]@{ a = 1 }) | Should -BeExactly ''
            (Get-HVLineMatch '^WARN REPORT-TEMPLATE.html is not next to the script').Count | Should -Be 1
        }
        It 'a folder that cannot be written: a WARN and no file' {
            Mock Get-OutputPath { Join-Path (Join-Path (Get-HVFolder) 'no-folder-here') $Name }
            Write-SizingReport -Data ([ordered]@{ a = 1 }) | Should -BeExactly ''
            (Get-HVLineMatch '^WARN The report page could not be written').Count | Should -Be 1
        }
        It 'the data keeps its depth: records inside records inside lists are all in the page' {
            $data = [ordered]@{ a = @{ b = @{ c = @(@{ d = @{ e = 'deep' } }) } } }
            $j = (& $script:Json (Write-SizingReport -Data $data)) | ConvertFrom-Json
            $j.a.b.c[0].d.e | Should -Be 'deep'
        }
    }

    Context 'Save-VMList' {
        It 'writes the VM list next to the answers file, one line a VM, the columns as the rows have them' {
            $rows = @([pscustomobject]@{ side = 'cluster'; name = 'APP-SQL01'; cpu = 16 }, [pscustomobject]@{ side = 'host'; name = 'VM01'; cpu = 2 })
            $csv = Save-VMList -Rows $rows
            $csv | Should -Be (Join-Path (Get-HVFolder) 'HyperV-Node.vms.csv')
            $back = @(Import-Csv -LiteralPath $csv -UseCulture)
            $back.Count | Should -Be 2; $back[0].name | Should -Be 'APP-SQL01'; $back[1].side | Should -Be 'host'; $back[1].cpu | Should -Be 2
        }
        It 'the separator is the list separator of the language of the server, so that Excel opens it in columns' {
            $culture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('de-DE')
            try { $csv = Save-VMList -Rows @([pscustomobject]@{ side = 'host'; name = 'VM01' }) }
            finally { [System.Threading.Thread]::CurrentThread.CurrentCulture = $culture }
            (Get-Content -LiteralPath $csv)[0] | Should -Match '^"side";"name"$'
        }
        It 'a folder that cannot be written: a WARN and no path' {
            Mock Get-OutputPath { Join-Path (Join-Path (Get-HVFolder) 'no-folder-here') $Name }
            Save-VMList -Rows @([pscustomobject]@{ name = 'A' }) | Should -BeExactly ''
            (Get-HVLineMatch '^WARN The VM list could not be saved').Count | Should -Be 1
        }
    }
}
