# A direct plan (S-DIRECT-1 to S-DIRECT-4): a move by copy whose two sides are both other computers, a node of one
# cluster and a node of another (step 18 of chapter 2 makes such plans). The move by copy of chapter 1 always had one
# side on this server; a direct plan names both nodes, and every part that asked "which side is this server" reads
# the plan instead (Move/Plan.ps1, Move/CopyRun.ps1, Move/CopyFiles.ps1, Move/Run.ps1, Move/CopyPlan.ps1). A plan that
# is not direct works as before. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '11111111-1111-4111-8111-111111111111'
    $script:Old = 'C:\ClusterStorage\Volume1\APP-VM-01'
    $script:New = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    # A plan from AZL-N1 to AZN-01: direct, or as chapter 1 makes it (-From '' starts on this server).
    function script:New-TestPlan {
        param([switch]$Direct, [string]$From = 'azl-n1.corp.example')
        $row = [pscustomobject]@{ name = 'APP-VM-01'; id = $script:Id; usedGB = 20; running = $false; cards = @()
            files = @(@{ Path = "$($script:Old)\Virtual Hard Disks\APP-VM-01.vhdx"; Parents = @() }) }
        $ends = @{ From = $From; FromLabel = 'AZL-N1'; To = 'azn-01.corp.example'; ToLabel = 'AZN-01' }
        $plan = New-MovePlan -Row $row -Vm ([pscustomobject]@{ State = 'Off' }) @ends -Folder $script:New
        $plan.Direct = [bool]$Direct
        return $plan
    }
    function script:Install-DirectMocks {
        $global:HVDirect = New-Object System.Collections.ArrayList
        Mock Get-MoveCopyConfigFiles { @("$ConfigFolder\Virtual Machines\$Id.vmcx") }
        Mock Compare-VM {
            if ($CompatibilityReport) { return $CompatibilityReport }
            [void]$global:HVDirect.Add("register on '$ComputerName': $Path")
            [pscustomobject]@{ VM = 'planned'; Incompatibilities = @() }
        }
        Mock Set-MoveCopyDisks { }
        Mock Connect-MoveCopyCards { }
        Mock Import-VM { 'imported' }
        Mock Get-NodeFolderFiles { [void]$global:HVDirect.Add("folder on '$Fqdn': $Path"); @{ State = 'none'; Files = @() } }
        Mock Get-MoveFolderTrust { @() }
    }
}
AfterAll {
    Remove-Variable -Name HVDirect -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'A direct plan: a move by copy between two other computers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-DirectMocks
    }

    # Given a direct plan from AZL-N1 to AZN-01, and the two plans of chapter 1 (to this server, from this server);
    # When each side of each plan is asked for its computer and for its name in a sentence; Then the direct plan
    # names both nodes, and the plans of chapter 1 name this server on their one side as before; So that no command of
    # a direct move goes to this server, and no move of chapter 1 changes; As measured by the six answers of each.
    It 'S-DIRECT-1: a direct plan names both nodes; a plan of chapter 1 keeps this server on its side' {
        $direct = New-TestPlan -Direct
        Get-MoveCopyFqdn -Plan $direct -Side 'from' | Should -BeExactly 'azl-n1.corp.example'
        Get-MoveCopyFqdn -Plan $direct -Side 'to' | Should -BeExactly 'azn-01.corp.example'
        Get-MoveSideText -Plan $direct -Side 'from' | Should -BeExactly 'AZL-N1'
        Get-MoveSideText -Plan $direct -Side 'to' | Should -BeExactly 'AZN-01'
        $toHere = New-TestPlan
        Get-MoveCopyFqdn -Plan $toHere -Side 'from' | Should -BeExactly 'azl-n1.corp.example'
        Get-MoveCopyFqdn -Plan $toHere -Side 'to' | Should -BeExactly ''
        Get-MoveSideText -Plan $toHere -Side 'from' | Should -BeExactly 'AZL-N1'
        Get-MoveSideText -Plan $toHere -Side 'to' | Should -BeExactly 'this server'
        $fromHere = New-TestPlan -From ''
        Get-MoveCopyFqdn -Plan $fromHere -Side 'from' | Should -BeExactly ''
        Get-MoveCopyFqdn -Plan $fromHere -Side 'to' | Should -BeExactly 'azn-01.corp.example'
        Get-MoveSideText -Plan $fromHere -Side 'from' | Should -BeExactly 'this server'
        Get-MoveSideText -Plan $fromHere -Side 'to' | Should -BeExactly 'AZN-01'
    }

    # Given the same plans; When the files of the move are listed; Then a direct plan reads every file through the
    # administrative share of AZL-N1 and writes it through that of AZN-01, and a plan to this server writes into the
    # folder on this server; So that the files of a direct move never land on this server; As measured by the paths.
    It 'S-DIRECT-2: the files of a direct plan go from the share of one node to the share of the other' {
        $list = @(Get-MoveCopyList -Plan (New-TestPlan -Direct) -ConfigFolder $script:Old)
        $disk = @($list | Where-Object { $_.Kind -eq 'disk' })[0]
        $disk.From | Should -BeExactly '\\azl-n1.corp.example\C$\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
        $disk.To | Should -BeExactly '\\azn-01.corp.example\C$\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
        $config = @($list | Where-Object { $_.Kind -eq 'configuration' })[0]
        $config.From | Should -BeExactly "\\azl-n1.corp.example\C`$\ClusterStorage\Volume1\APP-VM-01\Virtual Machines\$($script:Id).vmcx"
        $config.To | Should -BeExactly "\\azn-01.corp.example\C`$\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Machines\$($script:Id).vmcx"
        $here = @(Get-MoveCopyList -Plan (New-TestPlan) -ConfigFolder $script:Old | Where-Object { $_.Kind -eq 'disk' })[0]
        $here.From | Should -BeExactly '\\azl-n1.corp.example\C$\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
        $here.To | Should -BeExactly 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
    }

    # Given the same plans; When the copy is registered and when the folder at the destination is looked at again;
    # Then a direct plan asks Hyper-V on AZN-01 and looks at the folder on AZN-01, and a plan to this server asks this
    # server for both; So that the copy of a direct move is registered where it lies; As measured by the computer
    # that each call names.
    It 'S-DIRECT-3: the copy of a direct plan is registered, and its folder looked at, on the node that takes it' {
        $list = @(@{ Kind = 'configuration'; Leaf = 'x.vmcx' })
        Import-MoveCopy -Plan (New-TestPlan -Direct) -List $list | Should -BeExactly 'imported'
        Assert-MoveFolderNow -Plan (New-TestPlan -Direct)
        @($global:HVDirect) | Should -Be @("register on 'azn-01.corp.example': $($script:New)\Virtual Machines\x.vmcx",
            "folder on 'azn-01.corp.example': $($script:New)")
        $global:HVDirect.Clear()
        Import-MoveCopy -Plan (New-TestPlan) -List $list | Should -BeExactly 'imported'
        Assert-MoveFolderNow -Plan (New-TestPlan)
        @($global:HVDirect) | Should -Be @("register on '': $($script:New)\Virtual Machines\x.vmcx", "folder on '': $($script:New)")
    }

    # Given the same plans; When a task says what the move means for the VM; Then a direct plan says that it goes by
    # copy, shut down, the way that Microsoft names onto Azure Local, and names no two editions; a plan to this server
    # says its sentence about the two editions as before; So that no sentence of a direct move gives a reason that
    # does not hold between two Azure Local systems; As measured by the first line of each.
    It 'S-DIRECT-4: a direct plan gives its own reason for the copy, not the two editions of Windows' {
        @(Get-MoveCopyWords -Plan (New-TestPlan -Direct))[0] | Should -BeExactly ('it goes from AZL-N1 to AZN-01 by copy, shut down: the way that ' +
            'Microsoft names for a move onto Azure Local.')
        @(Get-MoveCopyWords -Plan (New-TestPlan))[0] | Should -BeExactly ('Windows does not move a VM directly between AZL-N1 and this server ' +
            '(two editions of Windows): it is moved by copy, shut down.')
    }
}
