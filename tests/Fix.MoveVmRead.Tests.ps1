# Get-MoveVM: Hyper-V gives the error category ObjectNotFound also when it cannot reach a computer at all (no permission, its
# management service stopped). An error of Get-VM -Id is therefore no answer: the list of all VMs of that computer decides, and a
# computer whose list cannot be read either is one that could not be asked, never one where the VM is not. The world mode of
# Set-HVFixNoAccess: a node that answers every Get-VM with that error. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A node whose Hyper-V cannot be reached answers ObjectNotFound to every Get-VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
        $script:Node = [pscustomobject]@{ Name = 'AZL-N1'; Fqdn = $script:N1 }
        Set-HVFixNoAccess -Fqdn @($script:N1)
    }
    It 'Get-MoveVM throws with the error of the list: the node could not be asked' {
        { Get-MoveVM -Id "$($script:Web.VMId)" -Fqdn $script:N1 } | Should -Throw '*Hyper-V encountered an error trying to access an object*'
    }
    It 'Find-MoveVM names the node among those that could not be asked, and finds the VM nowhere else' {
        $found = Find-MoveVM -Id "$($script:Web.VMId)" -Nodes @($script:Node)
        @($found.Unread) | Should -Be @('AZL-N1')
        @($found.Nodes).Count | Should -Be 0
    }
    It 'a twin left on that node: the check of the move does not pass, it names the node that could not be asked' {
        $twin = New-HVMoveTwin -Vm $script:Web
        $twin.State = 'Running'
        $null = Add-HVMoveVm -W $script:W -Where 'host' -Vm $twin
        $row = [pscustomobject]@{ id = "$($script:Web.VMId)"; name = 'APP-WEB01' }
        $plan = New-MovePlan -Row $row -Vm $null -From $script:N1 -FromLabel 'AZL-N1' -To 'hv-node-01.corp.example' -ToLabel 'HV-NODE-01' `
            -Folder 'V:\Hyper-V\APP-WEB01'
        $check = Test-VMMoved -Plan $plan -Nodes @($script:Node) -State 'Running'
        $check.Ok | Should -BeFalse
        $check.Text | Should -Be 'AZL-N1 could not be asked where APP-WEB01 is now'
    }
    It 'the twin blocker before a move: the node that could not be asked means a twin cannot be ruled out' {
        $row = [pscustomobject]@{ id = "$($script:Web.VMId)"; name = 'APP-WEB01'; cards = @() }
        $where = Find-MoveVM -Id "$($script:Web.VMId)" -Nodes @($script:Node)
        $target = New-MoveTarget -Side 'host' -Label 'HV-NODE-01' -Fqdn '' -Versions @() -FreeGB 100 -FreeMemoryGB 100 -Rows @()
        @(Get-MoveTwinBlockers -Row $row -Target $target -Where $where) |
            Should -Be @('AZL-N1 could not be asked whether a VM with this id is there: a twin cannot be ruled out')
    }
}

Describe 'A node that can be asked: an id it does not hold is not there, whatever error Get-VM -Id gives' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-WEB01'
    }
    It 'ObjectNotFound for the id, the list read: $null for an id that is not there, the VM for one that is' {
        Mock Get-VM -ParameterFilter { $null -ne $Id } { Write-HVMoveNotFound -Text "no VM with ID '$Id'" -Target "$Id" }
        Get-MoveVM -Id ([guid]::NewGuid().ToString()) -Fqdn $script:N1 | Should -BeNullOrEmpty
        (Get-MoveVM -Id "$($script:Web.VMId)" -Fqdn $script:N1).Name | Should -Be 'APP-WEB01'
    }
    It 'InvalidArgument for the id (the error of a name or id Hyper-V does not find), the list read: $null' {
        Mock Get-VM -ParameterFilter { $null -ne $Id } {
            Write-Error -Message "Hyper-V was unable to find a virtual machine with ID '$Id'." -Category InvalidArgument -ErrorId 'InvalidParameter'
        }
        Get-MoveVM -Id ([guid]::NewGuid().ToString()) -Fqdn $script:N1 | Should -BeNullOrEmpty
    }
}
