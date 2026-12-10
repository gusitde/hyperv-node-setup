# Phase 5 between two editions of Windows (S-COPYLINK-1 to S-COPYLINK-4): this server runs Windows Server, every node runs Azure Local, and
# the constrained delegation of phase 2 is not there in either direction. VMs then move by copy, with the rights of the signed-in
# account on each side, so phase 5 needs no domain administrator. The edition is told by its number (OperatingSystemSKU 406 is Azure
# Local), never by its name. One case per scenario, named after its id: Given is the set-up, When the action, Then and As measured by the
# assertions. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The real check of a plan, kept before any mock: the spy below runs it and notes what it left in the plan.
    $global:HVPairRealPlan = ${function:Test-MovePlan}
    # What Compare-VM -DestinationHost throws without the delegation: a sign-in error, not 0x80070032.
    $script:SignIn = 'The credentials supplied to the package were not recognized (0x8009030D).'
    $script:LinkLine = '^INFO This server and the cluster run two editions of Windows \(Windows Server and Azure Local\): VMs move between ' +
        'them by copy, with the rights of your own account on each side\. Phase 2 is not needed for that\.$'
    $script:CopyLine = '^INFO This server and the cluster run two editions of Windows \(Windows Server and Azure Local\), and Windows does ' +
        'not move a VM directly between them\. VMs are moved by copy here: shut down, copied, registered with the same identity\.$'
    $script:Missing = 'constrained delegation from this host to {0} is missing (phase 2)*'
    # The pair: no delegation in either direction, this server Windows Server (79), every node Azure Local (406).
    function script:Set-Pair {
        param([switch]$SameEdition)
        foreach ($account in @($global:HVWorld.AD.Values)) { $account.Targets = @(); $account.Uac = [int64]4096 }
        if (-not $SameEdition) { Set-HVTwoEditions -W $global:HVWorld }
    }
    # Notes every plan as Test-MovePlan leaves it: the VM, the way, the refusals, and what the checks of a copy find in it.
    function script:Install-PlanSpy {
        $global:HVPairPlans = New-Object System.Collections.ArrayList
        Mock Test-MovePlan {
            & $global:HVPairRealPlan @PesterBoundParameters
            $seen = @{ Name = "$($Plan.Row.name)"; Method = "$($Plan.Method)"; Refused = @($Plan.Refused); Copy = @(Get-MoveCopyBlockers -Plan $Plan) }
            [void]$global:HVPairPlans.Add($seen)
        }
    }
    # The plans noted for one VM: each a copy plan whose refusals are exactly what the checks of a copy find. Returns their number.
    function script:Assert-CopyPlans {
        param([string]$Name)
        $mine = @($global:HVPairPlans | Where-Object { $_.Name -eq $Name })
        foreach ($p in $mine) {
            $p.Method | Should -Be 'copy'
            @($p.Refused) | Should -Be @($p.Copy)
        }
        return $mine.Count
    }
    # A fresh path proof up to its live question (node 1, volume 1, then the answer given): the run, and what Get-MoveTestFresh gave.
    function script:Invoke-FreshProof {
        param([string]$Live)
        $run = New-MoveRun -Cfg (New-HVP5Cfg)
        Test-MovePhaseGates -Run $run | Should -BeNullOrEmpty
        Clear-HVRun
        $global:HVWorld.MoveCalls.Clear()
        Set-HVAnswers @('1', '1', $Live)
        return @{ Run = $run; Got = (Get-MoveTestFresh -Run $run) }
    }
}
AfterAll { $global:HVPairPlans = $null; $global:HVPairRealPlan = $null; Restore-HVEnvironment }

Describe 'Phase 5 between Windows Server and Azure Local without the delegation' {
    It 'S-COPYLINK-1: every node is usable, also one with live migration off and CredSSP; one INFO line says phase 2 is not needed' {
        Initialize-HVP5
        Set-Pair
        $node = $global:HVWorld.Nodes['azl-n2.corp.example']
        $node.Host.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        $node.Host.VirtualMachineMigrationEnabled = $false
        $cfg = New-HVP5Cfg
        $usable = Get-UsableNodes -Cfg $cfg -Link (Get-ClusterLink -Cfg $cfg -Running $true)
        @($usable.Usable | ForEach-Object { "$($_.Name)" }) | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3')
        @($usable.Others).Count | Should -Be 0
        Clear-HVRun
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        (Get-HVLineMatch $script:LinkLine).Count | Should -Be 1
        (Get-HVLineMatch 'is missing \(phase 2\)').Count | Should -Be 0
        (Get-HVLineMatch 'signs in to live migration').Count | Should -Be 0
        (Get-HVLineMatch '^INFO \S+ is not used by phase 5').Count | Should -Be 0
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 0
    }

    It 'S-COPYLINK-2: the path proof takes the way from the editions: no Compare-VM -DestinationHost, Run.Method copy, the editions named' {
        Initialize-HVP5
        Set-Pair
        $global:HVWorld.MoveCompareFails = $script:SignIn
        $proof = Invoke-FreshProof -Live 'y'
        $proof.Got.Code | Should -Be 0
        $proof.Run.Method | Should -Be 'copy'
        @(Get-HVMoveCalls -Name 'Compare-VM' | Where-Object { "$($_.Args.DestinationHost)" }).Count | Should -Be 0
        (Get-HVLineMatch $script:CopyLine).Count | Should -Be 1
        (Get-HVLineMatch 'Hyper-V was asked').Count | Should -Be 0
        (Get-HVConsoleMatch 'Shut running VMs down for their move\?').Count | Should -Be 1
    }

    It 'S-COPYLINK-3: flows I (with and without a role, and the check again at I.3) and O plan a copy; only the checks of a copy refuse' {
        $could = "Hyper-V's own check of the move \(Compare-VM\) could not run"
        $null = Initialize-HVIn
        Set-Pair
        $global:HVWorld.MoveCompareFails = $script:SignIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'APP-ROLE01' -Vm @{ State = 'Off' }
        Install-PlanSpy
        Invoke-HVIn -Marks @('1') -Answers @('y', 'n') | Out-Null
        Assert-CopyPlans -Name 'APP-ROLE01' | Should -Be 2 -Because 'I.1 with the role, and I.3 after it'
        Get-HVInCount 'Remove-ClusterGroup' | Should -Be 1
        (Get-HVConsoleMatch 'then checks its move by copy again').Count | Should -Be 1
        (Get-HVConsoleMatch $could).Count | Should -Be 0
        $null = Initialize-HVIn
        Set-Pair
        Clear-HVInVms
        $null = Add-HVInVm -Name 'APP-BARE01' -Vm @{ State = 'Off' } -NoRole
        Install-PlanSpy
        Invoke-HVIn -Marks @('1') -Answers @('n') | Out-Null
        Assert-CopyPlans -Name 'APP-BARE01' | Should -Be 1
        (Get-HVConsoleMatch $could).Count | Should -Be 0
        Initialize-HVOut -NoVms
        Set-Pair
        $null = Add-HVOutVm -Name 'APP-OFF01' -State 'Off'
        Install-PlanSpy
        Invoke-HVOutRun -Answers @('1', '1', 'n') | Out-Null
        Assert-CopyPlans -Name 'APP-OFF01' | Should -Be 1
        (Get-HVConsoleMatch $could).Count | Should -Be 0
        @(Get-HVMoveCalls -Name 'Compare-VM').Count | Should -Be 0
    }

    It 'S-COPYLINK-4: one edition on both sides, or a node that could not be read: the delegation is needed and Hyper-V is asked, as before' {
        Initialize-HVP5
        Set-Pair -SameEdition
        $cfg = New-HVP5Cfg
        $usable = Get-UsableNodes -Cfg $cfg -Link (Get-ClusterLink -Cfg $cfg -Running $true)
        @($usable.Usable).Count | Should -Be 0
        @($usable.Others | Where-Object { $_.Why -like ($script:Missing -f $_.Name) }).Count | Should -Be 3
        Set-HVTwoEditions -W $global:HVWorld -HostSku 406 -NodeSku 406
        @((Get-UsableNodes -Cfg $cfg -Link (Get-ClusterLink -Cfg $cfg -Running $true)).Usable).Count | Should -Be 0
        Set-HVTwoEditions -W $global:HVWorld
        $global:HVWorld.Nodes['azl-n2.corp.example'].CimThrow = 'RPC server unavailable'
        $usable = Get-UsableNodes -Cfg $cfg -Link (Get-ClusterLink -Cfg $cfg -Running $true)
        @($usable.Usable | ForEach-Object { "$($_.Name)" }) | Should -Be @('AZL-N1', 'AZL-N3')
        $usable.Others[0].Why | Should -BeLike ($script:Missing -f 'AZL-N2')
        Initialize-HVP5
        $proof = Invoke-FreshProof -Live 'y'
        $proof.Got.Code | Should -Be 0
        $proof.Run.Method | Should -Be 'live'
        @(Get-HVMoveCalls -Name 'Compare-VM' | Where-Object { "$($_.Args.DestinationHost)" }).Count | Should -Be 1
        (Get-HVLineMatch 'two editions of Windows \(Windows Server and Azure Local\)').Count | Should -Be 0
    }
}
