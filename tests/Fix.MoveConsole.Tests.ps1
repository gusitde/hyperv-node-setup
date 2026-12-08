# The results table of a flow (Flow/Summary.ps1) prints its title and the name of each step cleaned: phase 5 puts a VM's name into
# both, and a VM's name is set by others than the operator. A control character (ESC, a carriage return) or a character that
# reorders text becomes a question mark there, as everywhere else on the console. ASCII only: the characters are built from numbers.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The results table of a flow shows names from outside cleaned' {
    BeforeEach {
        Initialize-HVMoveTest
        # The real Write-Line, Write-Section and Write-Table: the console holds what an operator would see.
        Install-HVMocksRealPrinting
        $script:W = $global:HVWorld
        $script:Esc = [string][char]27
        $script:Cr = [string][char]13
    }
    It 'flow I of a VM named with cursor moves and a carriage return: no console line holds ESC or CR, the title is shown cleaned' {
        $evil = 'A0' + $script:Esc + '[2A' + $script:Esc + '[2K' + $script:Cr + 'OK'
        $vm = New-HVMoveVm -Name $evil -Extra @{ MemGB = 4; DiskGB = 50; UsedGB = 10 }
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n1' -Vm $vm
        $null = Set-HVMoveProof -Cluster 'AZL-OLD' -Node 'azl-n1.corp.example' -Care 'proven'
        $global:HVCanReadKey = $true
        Set-HVKeys @('1', 'Enter')
        Set-HVAnswers @('2')
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-PhaseMove -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' })
        @($global:HVConsole | Where-Object { "$_".Contains($script:Esc) -or "$_".Contains($script:Cr) }).Count | Should -Be 0
        @($global:HVConsole | Where-Object { "$_" -eq '  Move A0?[2A?[2K?OK to this server' }).Count | Should -Be 1
    }
    It 'the name of step R.1 in its results row' {
        $ctx = @{ Name = ('VM' + $script:Esc + '[8m'); Run = @{}; Way = 'to this server' }
        $step = New-MoveCareOnStep -Id 'R.1' -Ctx $ctx
        $rows = @(Get-FlowRows -Steps @($step) -Rows @())
        Write-FlowSummary -Title 'Finish' -Rows $rows
        @($global:HVConsole | Where-Object { "$_".Contains($script:Esc) }).Count | Should -Be 0
        @($global:HVConsole | Where-Object { "$_" -like '*VM?`[8m*' }).Count | Should -Be 1
    }
    It 'a title and a step name with a character that reorders text and a line break: shown as question marks, cut after cleaning' {
        $rlo = [string][char]0x202E
        $name = 'Put ' + $rlo + 'X' + "`n" + ('y' * 60)
        $rows = @([pscustomobject]@{ Id = 'R.1'; Name = $name; Result = 'FAIL'; Seconds = 3; Detail = '' })
        Write-FlowSummary -Title ('Finish ' + $rlo + 'X') -Rows $rows
        @($global:HVConsole | Where-Object { "$_".Contains($rlo) -or "$_".Contains("`n") }).Count | Should -Be 0
        @($global:HVConsole | Where-Object { "$_" -eq '  Finish ?X' }).Count | Should -Be 1
        @($global:HVConsole | Where-Object { "$_" -like '  R.1   Put ?X?yyy*...*FAIL*' }).Count | Should -Be 1
    }
}
