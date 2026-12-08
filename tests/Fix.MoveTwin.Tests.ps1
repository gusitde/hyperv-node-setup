# Phase 5, twins: a TWIN (one VM found on two servers) after the flow of a VM
# is always a failure of that VM's row and ends the list, whether or not this run changed anything for it. A VM that was only stopped
# at its check and is found nowhere, or cannot be asked about, keeps its kind. Fictional names only.
# ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow I: a VM whose id is on two nodes, stopped at its check' {
    BeforeAll {
        $null = Initialize-HVIn
        Clear-HVInVms
        $x = Add-HVInVm -Name 'X'
        $twin = New-HVMoveVm -Name 'X'
        $twin.VMId = $x.VMId
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'azl-n2' -Vm $twin -NoRole
        $null = Add-HVInVm -Name 'Y'
        $script:Exit = Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y', 'y')
    }
    It 'its row is a failure that says where it is, the list ends, and the run ends with 3' {
        $script:Exit | Should -Be 3
        (Get-HVInEnd 'X').Result | Should -BeLike 'not moved: its id is found on AZL-N1 and AZL-N2*; X is on AZL-N1 and on AZL-N2'
        (Get-HVInEnd 'Y').Result | Should -Be 'not started: X failed first'
    }
    It 'nothing was changed: the VM after it is not started, no role is removed and nothing moves' {
        Assert-HVInNoChange
        (Get-HVInWhere 'X') | Should -Be 'azl-n1 azl-n2'
        (Get-HVInWhere 'Y') | Should -Be 'azl-n1'
        Test-HVInAsked "Take Y out of the cluster's care?" | Should -BeFalse
    }
}

Describe 'Close-MoveInUnclear: the kind of the row after a flow whose VM cannot be placed for sure' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Write-MoveUnclearCare { '' }
        Mock Save-MoveRecord { $true }
        $script:Run = @{ Results = @(); Ended = ''; Record = @{ Moves = @() } }
        $script:Ctx = @{ Name = 'X'; Way = 'to this server'; Touched = $false; Started = $false; Entry = $null }
        $script:Out = @{ Kind = 'blocked'; Text = 'not moved: a reason' }
    }
    It 'a twin, nothing changed in this run: failed, and the list ends' {
        Close-MoveInUnclear -Run $script:Run -Ctx $script:Ctx -Out $script:Out -Where @{ Here = $true; Nodes = @('AZL-N1'); Unread = @() }
        @($script:Run.Results)[0].Kind | Should -Be 'failed'
        $script:Run.Ended | Should -Be 'X failed first'
    }
    It 'a twin on two nodes with a node that could not be asked: failed too' {
        Close-MoveInUnclear -Run $script:Run -Ctx $script:Ctx -Out $script:Out -Where @{ Here = $false; Nodes = @('AZL-N1', 'AZL-N2'); Unread = @('AZL-N3') }
        @($script:Run.Results)[0].Kind | Should -Be 'failed'
    }
    It 'found nowhere, nothing changed in this run: it keeps its kind, and the list goes on' {
        Close-MoveInUnclear -Run $script:Run -Ctx $script:Ctx -Out $script:Out -Where @{ Here = $false; Nodes = @(); Unread = @() }
        @($script:Run.Results)[0].Kind | Should -Be 'blocked'
        @($script:Run.Results)[0].Result | Should -Be 'not moved: a reason; X is found neither on this server nor on a usable node'
        $script:Run.Ended | Should -Be ''
    }
    It 'a node could not be asked, nothing changed in this run: it keeps its kind' {
        Close-MoveInUnclear -Run $script:Run -Ctx $script:Ctx -Out $script:Out -Where @{ Here = $false; Nodes = @('AZL-N1'); Unread = @('AZL-N2') }
        @($script:Run.Results)[0].Kind | Should -Be 'blocked'
    }
}
