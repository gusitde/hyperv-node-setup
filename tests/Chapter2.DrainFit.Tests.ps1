# The sum that places the VMs of a node on the other nodes (line D-4 of step 11, gate A of step 10): the room of
# a node is its free memory less the 2 GB that stay free, as it is, not rounded (S-DFIT-1). A unit test of the
# sum on made-up figures. No test reaches a server. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # A cluster of two nodes: one VM runs on RUN-N1 and holds $Vm GB; RUN-N2 has $Free GB free.
    function script:New-FitDrain {
        param([double]$Free, [double]$Vm)
        $nodes = @(@{ Name = 'RUN-N1'; State = 'Up' }, @{ Name = 'RUN-N2'; State = 'Up' })
        return @{ Node = 'RUN-N1'; Problems = @{}; Cluster = @{ Name = 'AZL-RUN'; Nodes = $nodes }
            Nodes = @{ 'RUN-N1' = @{ FreeGB = 50.0; Vms = @(@{ Name = 'vm-a'; State = 'Running'; MemoryGB = $Vm }) }
                'RUN-N2' = @{ FreeGB = $Free; Vms = @() } } }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The room of a node for the VMs of another node' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given a node with 80.6 GB free and a VM that holds 79 GB, and a node with 9.4 GB free and a VM that holds 7.3
    # GB; When the VMs are placed with 2 GB kept free; Then the first does not fit (78.6 GB of room) and the second
    # fits (7.4 GB of room); So that a pause is never started on half a GB that is not there, and never refused for
    # half a GB that is; As measured by the result of the line and the room of the node.
    It 'S-DFIT-1: the room is the free memory less 2 GB, to the tenth of a GB, never rounded to whole GB' {
        (Get-DrainTargets -Drain (New-FitDrain -Free 80.6 -Vm 79)).Room['RUN-N2'] | Should -Be 78.6
        (Get-DrainFitLine -Drain (New-FitDrain -Free 80.6 -Vm 79)).Result | Should -Be 'MISSING'
        (Get-DrainTargets -Drain (New-FitDrain -Free 9.4 -Vm 7.3)).Room['RUN-N2'] | Should -Be 7.4
        (Get-DrainFitLine -Drain (New-FitDrain -Free 9.4 -Vm 7.3)).Result | Should -Be 'OK'
        (Get-DrainTargets -Drain (New-FitDrain -Free 1.5 -Vm 1)).Room['RUN-N2'] | Should -Be 0
    }
}
