# S-ONENODE: a cluster of ONE server, as Azure Local forms it when the other servers join later. Given such a cluster; When the steps
# 2 to 6 run against it; Then its one node is read, taken and used as each of several is, and nothing waits for a second one; So that
# VMs can be moved to it before it grows; As measured by the exit codes, by the files that the steps write (a list of one is a list)
# and by where the VMs are. Both editions of PowerShell treat a list of one differently, so these tests run in both.
# Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The cluster of the stand-in world with its first server alone.
    $script:One = {
        $w = $global:HVWorld
        foreach ($name in 'AZL-N2', 'AZL-N3') { $w.Nodes.Remove("$($name.ToLower()).corp.example"); $w.AD.Remove($name) }
        $w.Cluster.Nodes = @($w.Cluster.Nodes | Select-Object -First 1)
        $w.ClusterResult.Nodes = @($w.ClusterResult.Nodes | Select-Object -First 1)
    }
    $script:Scan = { Reset-HV -Kind 'ended'; Install-HVMocks; Install-HVMocksExtraScan; Initialize-HVScanWorld; & $script:One; Invoke-HVTestScan }
}
AfterAll { Restore-HVEnvironment }

Describe 'A cluster of one server' {
    It 'S-ONENODE-1: to the cluster: its one node is taken without a question, both VMs arrive and have a role' {
        Initialize-HVOut
        & $script:One
        Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y', 'y', 'y') -Keys @('1', '2', 'Enter') | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0 -Because 'every answer was taken by the question it was meant for'
        @(Get-HVLineMatch '^INFO The node: AZL-N1 \(azl-n1\.corp\.example\) \(the only one, so it is taken without a question\)$').Count | Should -Be 1
        foreach ($name in 'APP-NEW01', 'APP-OFF01') {
            $vm = @(Get-HVMoveList -Where 'azl-n1.corp.example' | Where-Object { $_.Name -eq $name })
            $vm.Count | Should -Be 1 -Because "$name is on the one node"
            $vm[0].IsClustered | Should -BeTrue
            @(Get-HVMoveList -Where 'host' | Where-Object { $_.Name -eq $name }).Count | Should -Be 0
        }
    }

    It 'S-ONENODE-2: from the cluster: a VM with a role arrives here, and the role is gone' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.151' }
        & $script:One
        Invoke-HVIn -Answers @('y', 'y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
    }

    It 'S-ONENODE-3: the scan names one of one node, and its file holds that node in a list' {
        & $script:Scan | Should -Be 0
        @(Get-HVLineMatch '^OK checked: AZL-OLD: 1 of 1 node\(s\) scanned, 3 VM\(s\)$').Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.scan.json')) | Should -Match '"nodes"\s*:\s*\['
    }

    It 'S-ONENODE-4: the report reads the scan of one node' {
        & $script:Scan | Should -Be 0
        Invoke-HVTestReport | Should -Be 0
        $report = Get-HVSavedReport
        (@($report.nodes) | ForEach-Object { $_.name }) -join ',' | Should -Be 'AZL-N1'
        @($report.vms).Count | Should -Be 4 -Because 'three VMs of the cluster and one of this server'
        $page = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.report.html'))
        $page | Should -Match '"nodes"\s*:\s*\[' -Because 'the page counts on a list'
    }
}
