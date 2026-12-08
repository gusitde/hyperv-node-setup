# The saved scan keeps lists as lists. ConvertTo-Record (Phases/ScanFile.ps1) turns what was read from the scan file back into tables
# and lists at every depth, keeps a VM row (an object with "side") as it is, and a scan that is saved, read and saved again has the same
# JSON: no "Count" and no "value" keys that the first JSON did not have. Windows PowerShell 5.1 writes a list that a function returns
# through the pipeline as {"value":[...],"Count":n}, so no function of the module may return a list with the unary comma.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'ConvertTo-Record keeps lists as lists' {
    BeforeAll { $script:Read = { param($Text) ConvertTo-Record -Value ($Text | ConvertFrom-Json) } }

    It 'a list inside an object inside a list stays a list at every depth' {
        $r = & $script:Read '{ "nodes": [ { "name": "AZL-N1", "nics": [ { "speed": 25, "tags": ["a", "b"] } ] } ] }'
        ($r.nodes -is [array]) | Should -BeTrue
        ($r.nodes[0].nics -is [array]) | Should -BeTrue
        ($r.nodes[0].nics[0].tags -is [array]) | Should -BeTrue
        $r.nodes[0].nics[0].tags | Should -Be @('a', 'b')
        $r.nodes[0].nics[0].speed | Should -Be 25
    }
    It 'an empty list stays an empty list, a list of one stays a list of one' {
        $r = & $script:Read '{ "none": [], "one": [ { "name": "AZL-N1" } ], "text": ["x"] }'
        ($r.none -is [array]) | Should -BeTrue; $r.none.Count | Should -Be 0
        ($r.one -is [array]) | Should -BeTrue; $r.one.Count | Should -Be 1
        ($r.text -is [array]) | Should -BeTrue; $r.text.Count | Should -Be 1; $r.text[0] | Should -Be 'x'
    }
    It 'a VM row (an object with "side") is kept as it is, inside a list too' {
        $r = & $script:Read '{ "vms": [ { "side": "cluster", "name": "APP-SQL01", "flags": "" } ] }'
        $r.vms[0] | Should -BeOfType [System.Management.Automation.PSCustomObject]
        $r.vms[0].side | Should -Be 'cluster'
        $r.vms[0].name | Should -Be 'APP-SQL01'
    }
    It 'an object that is no VM row becomes an ordered table that keeps the order of its keys' {
        $r = & $script:Read '{ "meta": { "script": "2.0.0", "account": "CORP\\hvadmin", "scannedAt": "2026-12-08 10:00" } }'
        $r.meta | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]
        @($r.meta.Keys) | Should -Be @('script', 'account', 'scannedAt')
    }
}

Describe 'A scan that is saved, read and saved again' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Json = { Get-Content -LiteralPath (Get-ScanFilePath) -Raw -Encoding UTF8 }
    }

    It 'the JSON of the second saving has the same keys as the first, and no "Count" and no "value" key' {
        Invoke-HVTestScan | Should -Be 0
        $first = & $script:Json
        $read = Read-ScanFile
        $read.Error | Should -BeExactly ''
        $record = [ordered]@{ meta = $read.Meta; host = [ordered]@{ name = $read.HostSide.Name; versions = @($read.HostSide.Versions)
            switches = @($read.HostSide.Switches); volume = $read.HostSide.Volume; cap = $read.HostSide.Cap; inbound = $read.HostSide.Inbound
            vms = @($read.HostSide.Rows) }; cluster = $read.Scan.Cluster; nodes = @($read.Scan.Nodes); volumes = @($read.Scan.Volumes)
            vms = @($read.Scan.Rows); path = $read.Path }
        $null = Save-ScanFile -Record $record
        $second = & $script:Json
        $keys = { param($Text) @([regex]::Matches($Text, '"([^"]+)"\s*:') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) }
        (& $keys $second) | Should -Be (& $keys $first)
        foreach ($bad in 'Count', 'value') {
            ($first -match "`"$bad`"\s*:") | Should -Be $false -Because "the first JSON has no $bad key"
            ($second -match "`"$bad`"\s*:") | Should -Be $false -Because "the second JSON has no $bad key"
        }
    }
    It 'the lists of the saved scan are JSON lists, also when they hold one item or none' {
        $global:HVWorld.Nodes['azl-n2.corp.example'].VMs = @()
        $global:HVWorld.Nodes['azl-n3.corp.example'].VMs = @()
        Invoke-HVTestScan | Should -Be 0
        $scan = (& $script:Json) | ConvertFrom-Json
        ($scan.vms -is [array]) | Should -BeTrue
        ($scan.nodes -is [array]) | Should -BeTrue
        ($scan.host.vms -is [array]) | Should -BeTrue
        ($scan.host.versions -is [array]) | Should -BeTrue
    }
}

Describe 'The code of the module' {
    BeforeAll {
        # The returns of a piece of code that hand back a one-item array literal: "return ,$x" (a comma in front of one value).
        function Find-UnaryCommaReturns {
            param($Ast)
            $isReturn = { param($n) $n -is [System.Management.Automation.Language.ReturnStatementAst] -and $n.Pipeline }
            foreach ($r in $Ast.FindAll($isReturn, $true)) {
                $expr = $r.Pipeline.PipelineElements | Select-Object -First 1
                $literal = $expr.PSObject.Properties['Expression'].Value
                if ($literal -is [System.Management.Automation.Language.ArrayLiteralAst] -and $literal.Elements.Count -eq 1) { $r }
            }
        }
    }
    AfterAll { Remove-Item 'function:Find-UnaryCommaReturns' -ErrorAction SilentlyContinue }

    It 'no function returns a list with the unary comma (return ,): Windows PowerShell 5.1 writes such a list as {"value":[...],"Count":n}' {
        $found = @()
        foreach ($file in Get-HVSourceFiles) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
            $found += @(Find-UnaryCommaReturns -Ast $ast | ForEach-Object { "$(Split-Path -Leaf $file):$($_.Extent.StartLineNumber)" })
        }
        $found | Should -Be @()
    }
    It 'the rule test sees a return with the unary comma, and leaves a return of a plain value or of several values alone' {
        $parse = { param($t) [System.Management.Automation.Language.Parser]::ParseInput($t, [ref]$null, [ref]$null) }
        @(Find-UnaryCommaReturns -Ast (& $parse 'function f { return ,@(1) }')).Count | Should -Be 1
        @(Find-UnaryCommaReturns -Ast (& $parse 'function f { return ,$x }')).Count | Should -Be 1
        @(Find-UnaryCommaReturns -Ast (& $parse 'function f { return @(1) }')).Count | Should -Be 0
        @(Find-UnaryCommaReturns -Ast (& $parse 'function f { return 1, 2 }')).Count | Should -Be 0
    }
}
