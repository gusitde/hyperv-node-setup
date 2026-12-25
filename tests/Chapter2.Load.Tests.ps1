# How chapter 2 is loaded (S-LOAD-1): Windows PowerShell 5.1 takes 4096 functions in one scope, and Setup-AzureLocalCluster.ps1 loads the
# parts of both chapters into one. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The functions that the parts of a chapter define.
    function script:Get-FunctionCount {
        param([string]$Folder)
        $files = @(& $global:RealGetChildItem -LiteralPath (Join-Path $global:HVRoot $Folder) -Recurse -Filter '*.ps1')
        $count = 0
        foreach ($file in $files) { $count += [regex]::Matches([System.IO.File]::ReadAllText($file.FullName), '(?m)^function ').Count }
        return $count
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Chapter 2 is loaded with chapter 1 in one module' {
    # Given Windows PowerShell 5.1, which takes 4096 functions in one scope; When the module of chapter 2 loads the parts of both chapters; Then
    # it has raised that limit for itself, and there is room; So that a version with more tasks starts on every server; As measured
    # by the limit in the module, by the functions of both chapters, and by each chapter alone: the first page loads chapter 2 into
    # a scope of its own, where the limit is the one of Windows.
    It 'S-LOAD-1: the functions of both chapters fit into the scope that takes them' {
        $module = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot 'AzureLocalCluster/AzureLocalCluster.psm1'))
        $module | Should -Match '(?m)^\$MaximumFunctionCount = (\d+)\r?$'
        $null = $module -match '(?m)^\$MaximumFunctionCount = (\d+)\r?$'
        $limit = [int]$Matches[1]
        $module.IndexOf('$MaximumFunctionCount =') | Should -BeLessThan $module.IndexOf('Import-PowerShellDataFile')
        $one = Get-FunctionCount -Folder 'HyperVNode'
        $two = Get-FunctionCount -Folder 'AzureLocalCluster'
        $one | Should -BeGreaterThan 1000
        $two | Should -BeGreaterThan 1000
        ($one + $two) | Should -BeLessThan ($limit - 1000)
        $one | Should -BeLessThan 4000
        $two | Should -BeLessThan 4000
    }
}
