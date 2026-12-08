# The parameters of Setup-HyperVNode.ps1: a phase is named with -Phase; there is no -Apply, -Report, -SpeedTest or -PrepareMove,
# alone or in any combination.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Launcher = Get-Command -Name (Join-Path $global:HVRoot 'Setup-HyperVNode.ps1')
}
AfterAll { Restore-HVEnvironment }

Describe 'The launcher parameters' {
    It 'the switch <Name> does not exist' -ForEach @(
        @{ Name = 'Apply' }, @{ Name = 'Report' }, @{ Name = 'SpeedTest' }, @{ Name = 'PrepareMove' }
    ) {
        $script:Launcher.Parameters.ContainsKey($Name) | Should -BeFalse
    }
    It 'a phase is named with -Phase 1 to 5 and the readiness list with -CheckReady' {
        $script:Launcher.Parameters.ContainsKey('Phase') | Should -BeTrue
        $script:Launcher.Parameters.ContainsKey('CheckReady') | Should -BeTrue
        $range = $script:Launcher.Parameters['Phase'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateRangeAttribute] }
        @($range.MinRange, $range.MaxRange) | Should -Be @(1, 5)
    }
    It '-Phase and -CheckReady cannot be given together: no parameter set holds both' {
        $withBoth = @($script:Launcher.ParameterSets | Where-Object { $_.Parameters.Name -contains 'Phase' -and $_.Parameters.Name -contains 'CheckReady' })
        $withBoth.Count | Should -Be 0
    }
    It 'the wizard (no parameter) is the default parameter set; -Phase and -CheckReady are mandatory in their own sets' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:Launcher.Path, [ref]$null, [ref]$null)
        $binding = $ast.ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq 'CmdletBinding' }
        $binding.NamedArguments | Where-Object ArgumentName -eq 'DefaultParameterSetName' | ForEach-Object { $_.Argument.Value } | Should -Be 'Wizard'
        $phase = @($script:Launcher.ParameterSets | Where-Object Name -eq 'Phase')[0]
        ($phase.Parameters | Where-Object Name -eq 'Phase').IsMandatory | Should -BeTrue
        $check = @($script:Launcher.ParameterSets | Where-Object Name -eq 'Check')[0]
        ($check.Parameters | Where-Object Name -eq 'CheckReady').IsMandatory | Should -BeTrue
    }
    It 'the settings of the wizard are parameters of every set' {
        foreach ($n in 'ConfigFile', 'SwitchName', 'NetAdapterName', 'IsoPath', 'ClusterName', 'DestinationHost', 'RestartIfNeeded') {
            $script:Launcher.Parameters.ContainsKey($n) | Should -BeTrue -Because $n
            @($script:Launcher.Parameters[$n].ParameterSets.Keys) | Should -Contain '__AllParameterSets' -Because "$n is a parameter of every set"
        }
    }
    It 'a Phase value outside 1 to 5 is refused: <Value>' -ForEach @(@{ Value = 0 }, @{ Value = 6 }, @{ Value = -1 }) {
        { & $script:Launcher.Path -Phase $Value } | Should -Throw
    }
}
