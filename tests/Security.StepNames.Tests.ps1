# Security (C7 of 2.0.1): what a step of phase 2 shows. Every name that an account step writes is on the screen (with 3 nodes and with
# 16 nodes: no name only in the log, no "and n more" line), and the Why text says what the delegation allows in effect: full control. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-SecChange {
        param([int]$Nodes)
        $add = @()
        foreach ($i in 1..$Nodes) { $add += @(Get-MoveSpns -Short "AZL-N$i" -Fqdn "azl-n$i.corp.example") }
        return [pscustomobject]@{ Account = 'HV-NODE-01'; Add = $add; Flag = $true; Widens = $false; What = '' }
    }
    function script:Get-SecLink {
        $nodes = @(1..3 | ForEach-Object { [pscustomobject]@{ Name = "AZL-N$_" } })
        return [pscustomobject]@{ HostName = 'HV-NODE-01'; Nodes = $nodes; Server = 'dc01.corp.example' }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-LinkNameLines shows every name' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'with <Nodes> nodes: every name of every service is in a line, grouped by service' -ForEach @(@{ Nodes = 3 }, @{ Nodes = 16 }) {
        $change = Get-SecChange -Nodes $Nodes
        $lines = @(Get-LinkNameLines -Change $change)
        $lines[0] | Should -Be 'The names, each written as service/computer:'
        $text = $lines -join "`n"
        $migration = (($text -split '  cifs: ')[0])
        $cifs = (($text -split '  cifs: ')[1])
        foreach ($i in 1..$Nodes) {
            foreach ($name in "AZL-N$i", "azl-n$i.corp.example") {
                $cifs | Should -Match ([regex]::Escape($name)) -Because "cifs/$name"
                $migration | Should -Match ([regex]::Escape($name)) -Because "migration service/$name"
            }
        }
        $text | Should -Not -Match 'and \d+ more'
        $text | Should -Not -Match '\.\.\.'
    }
    It 'with 16 nodes the names are wrapped into lines of about 110 characters, none of them cut' {
        $lines = @(Get-LinkNameLines -Change (Get-SecChange -Nodes 16))
        $lines.Count | Should -BeGreaterThan 6
        ($lines | Measure-Object -Property Length -Maximum).Maximum | Should -BeLessThan 140
        @($lines | ForEach-Object { ($_ -split ', ').Count }) | Measure-Object -Sum | ForEach-Object Sum | Should -BeGreaterThan 60
    }
    It 'a change that adds nothing has no name lines' {
        $change = [pscustomobject]@{ Account = 'AZL-N1'; Add = @(); Flag = $true }
        @(Get-LinkNameLines -Change $change).Count | Should -Be 0
    }
    It 'Get-LinkWhat carries the name lines after its own sentences' {
        $what = @(Get-LinkWhat -Link (Get-SecLink) -Change (Get-SecChange -Nodes 3))
        $what[0] | Should -Match '^adds 12 name\(s\) to the list'
        ($what -join "`n") | Should -Match 'The names, each written as service/computer:'
        ($what -join "`n") | Should -Match 'azl-n3\.corp\.example'
    }
}

Describe 'Get-LinkWhy says what the delegation allows in effect' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'for this host: <Part>' -ForEach @(@{ Part = 'What it allows in effect' }, @{ Part = 'full control of each of those nodes' },
        @{ Part = 'an administrator too' }, @{ Part = 'Protected Users' }) {
        $why = (@(Get-LinkWhy -Link (Get-SecLink) -Change (Get-SecChange -Nodes 3)) -join ' ')
        $why | Should -Match ([regex]::Escape($Part))
    }
    It 'for a node: it says full control of this host' {
        $change = [pscustomobject]@{ Account = 'AZL-N2'; Add = @('cifs/HV-NODE-01'); Flag = $true }
        $why = (@(Get-LinkWhy -Link (Get-SecLink) -Change $change) -join ' ')
        $why | Should -Match 'What it allows in effect'
        $why | Should -Match 'full control of this host'
    }
}

Describe 'Phase 2 puts every name and the Why text on the screen' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksRealPrinting
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'with <Nodes> nodes every name that was written is on the screen' -ForEach @(@{ Nodes = 3 }, @{ Nodes = 16 }) {
        Add-SecNodes -W $global:HVWorld -Count $Nodes
        Invoke-HVLinkRun | Should -Be 0
        $screen = ($global:HVConsole -join "`n")
        $written = @($global:HVWorld.AD['HV-NODE-01'].Targets)
        $written.Count | Should -Be (4 * $Nodes)
        foreach ($spn in $written) { $screen | Should -Match ([regex]::Escape(($spn -split '/', 2)[1])) -Because $spn }
        $screen | Should -Not -Match 'and \d+ more'
    }
    It 'with 16 nodes, a name of the last node is in the step of this host, in a line that holds the service' {
        Add-SecNodes -W $global:HVWorld -Count 16
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVConsole | Where-Object { $_ -match 'azl-n16\.corp\.example' -and $_ -match '^            ' }).Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch '^      What: adds 64 name\(s\)').Count | Should -Be 1
    }
    It 'the Why text of every account step says full control, and the introduction says that they trust each other fully' {
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVConsoleMatch 'full control of each of those nodes').Count | Should -Be 1
        (Get-HVConsoleMatch 'full control of this host').Count | Should -Be 3
        (Get-HVConsoleMatch 'After it, this host and the nodes trust each other fully').Count | Should -Be 1
    }
}
