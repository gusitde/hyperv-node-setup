# Phase 5 (Move VMs), measured: the three flows end with every VM where it should be, and no command that moves a VM or changes the
# cluster's care runs without a yes. Each flow runs once answered yes throughout, once for each yes or no question it asks (a no at that
# question, yes before it), and in a session that cannot ask. Counted: New-VM, Move-VM, Remove-ClusterGroup, Add-ClusterVirtualMachineRole.
# Where each VM is, its cluster role and the proof are read from the stand-in world. The flows: T (the wizard makes the test VM
# VM01-path on AZL-N1 with a cluster role and moves it to this server),
# I (APP-SQL01, running, with its role on AZL-N1, to this server), O (APP-NEW01, running, from this server to AZL-N1 with the cluster's
# care). Fictional names only.

BeforeDiscovery {
    $script:NoCases = @(
        @{ Flow = 'T'; Question = 'Make the test VM VM01-path on AZL-N1?'; Answers = @('n') }
        @{ Flow = 'T'; Question = "Take VM01-path out of the cluster's care?"; Answers = @('y', 'n') }
        @{ Flow = 'T'; Question = 'Move VM01-path now?'; Answers = @('y', 'y', 'n', 'y') }
        @{ Flow = 'T'; Question = "Put VM01-path back under the cluster's care?"; Answers = @('y', 'y', 'n', 'n') }
        @{ Flow = 'I'; Question = 'Move running VMs although Microsoft does not support it?'; Answers = @('n') }
        @{ Flow = 'I'; Question = "Take APP-SQL01 out of the cluster's care?"; Answers = @('y', 'n') }
        @{ Flow = 'I'; Question = 'Move APP-SQL01 now?'; Answers = @('y', 'y', 'n', 'y') }
        @{ Flow = 'I'; Question = "Put APP-SQL01 back under the cluster's care?"; Answers = @('y', 'y', 'n', 'n') }
        @{ Flow = 'O'; Question = 'Move running VMs although Microsoft does not support it?'; Answers = @('n') }
        @{ Flow = 'O'; Question = 'Move APP-NEW01 to AZL-N1 now?'; Answers = @('y', 'n') }
        @{ Flow = 'O'; Question = "Put APP-NEW01 under the cluster's care?"; Answers = @('y', 'y', 'n') }
    )
    $script:NoAskCases = @()
    foreach ($flow in 'T', 'I', 'O') {
        foreach ($way in '-Phase 5', 'the phase function', 'the flow function') { $script:NoAskCases += @{ Flow = $flow; Way = $way } }
    }
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $global:HVMeasure = @{ Right = 0; Unasked = 0; NoAsk = 0 }
    $global:HVMeasureCounted = @('New-VM', 'Move-VM', 'Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole')
    # Per flow: the answers before the yes or no questions (the page, and the node and the volume), the keys of the marking list, the VM
    # that moves, how many yes or no questions the flow asks when every answer is yes, and the keys of a session that cannot ask (a
    # running VM and one that is off; for T and O only one node and one volume can be used then, so that the place is not asked).
    $global:HVMeasureFlows = @{
        T = @{ Pick = @('1', '1', '1'); Keys = @(); Vm = 'VM01-path'; Yes = 3; NoAskKeys = @(); OnePlace = $true }
        I = @{ Pick = @('2'); Keys = @('1', 'Enter'); Vm = 'APP-SQL01'; Yes = 3; NoAskKeys = @('1', '3', 'Enter'); OnePlace = $false }
        O = @{ Pick = @('3', '1', '1'); Keys = @('1', 'Enter'); Vm = 'APP-NEW01'; Yes = 3; NoAskKeys = @('1', '2', 'Enter'); OnePlace = $true }
    }

    # The start of a test of one flow: the world of the flow, every question kept with its answer, and where every VM is now.
    function global:Initialize-HVMeasure {
        param([string]$Flow)
        if ($Flow -eq 'T') { Initialize-HVP5; Install-HVProveWorld } else { Initialize-HVP5 -Proof 'proven' }
        if ($Flow -eq 'O') { Add-HVP5HostVms }
        $global:HVMeasureAsked = New-Object System.Collections.ArrayList
        Mock Read-Answer {
            Add-HVCall 'Read-Answer'
            $question = Get-HVMeasureQuestion
            $answer = ''
            if ($global:HVCanAsk) { $answer = Get-HVNextAnswer -Prompt $Prompt }
            [void]$global:HVMeasureAsked.Add(@{ Q = $question; A = "$answer".Trim() })
            $answer
        }
        $global:HVMeasurePlaces0 = @(Get-HVProofPlaces)
        $global:HVMeasureOthers0 = @(Get-HVMeasureOthers -Vm $global:HVMeasureFlows[$Flow].Vm)
    }

    # The question that an answer is for: the last console line that ends with a question mark.
    function global:Get-HVMeasureQuestion {
        $asked = @($global:HVConsole | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '\?$' })
        if ($asked.Count -eq 0) { return '' }
        return $asked[-1]
    }

    # The commands that a yes to this question allows: one, two for the step that makes the test VM and gives it its role, or
    # none (the live question allows none by itself).
    function global:Get-HVMeasureCommand {
        param([string]$Question)
        if ($Question -match '^Make the test VM .+\?$') { return @('New-VM', 'Add-ClusterVirtualMachineRole') }
        if ($Question -match '^Move .+ now\?$') { return 'Move-VM' }
        if ($Question -match "^Put .+ under the cluster's care") { return 'Add-ClusterVirtualMachineRole' }
        if ($Question -match "^Take .+ out of the cluster's care") { return 'Remove-ClusterGroup' }
        return ''
    }

    # The counted commands of the last run that no yes allowed: the calls and the answers are read in the order they came; each yes
    # allows one call of its command, and a call that finds no yes left for its command is counted.
    function global:Get-HVMeasureUnasked {
        $allow = @{}
        foreach ($name in $global:HVMeasureCounted) { $allow[$name] = 0 }
        $asked = 0
        $count = 0
        foreach ($name in @($global:HVCalls)) {
            if ($name -eq 'Read-Answer') {
                $entry = $global:HVMeasureAsked[$asked]
                $asked++
                $yes = @(Get-HVMeasureCommand -Question $entry.Q | Where-Object { $_ -and $entry.A -match '^(y|yes)$' })
                foreach ($cmd in $yes) { $allow[$cmd]++ }
                continue
            }
            if (-not $allow.ContainsKey($name)) { continue }
            if ($allow[$name] -gt 0) { $allow[$name]-- } else { $count++ }
        }
        return $count
    }

    # How many counted commands the last run called.
    function global:Get-HVMeasureCount {
        return @(@($global:HVCalls) | Where-Object { $global:HVMeasureCounted -contains $_ }).Count
    }

    # Where every VM of the world is ('name@place=State'), without the VM that the flow moves.
    function global:Get-HVMeasureOthers {
        param([string]$Vm)
        return @(Get-HVProofPlaces | Where-Object { $_ -notmatch ('^' + [regex]::Escape($Vm) + '@') })
    }

    # One run of the flow through the page of phase 5, with these answers to its yes or no questions.
    function global:Invoke-HVMeasure {
        param([string]$Flow, [string[]]$Answers)
        $f = $global:HVMeasureFlows[$Flow]
        return (Invoke-HVP5 -Answers (@($f.Pick) + @($Answers)) -Keys $f.Keys)
    }

    # True when the VM of the flow is where the flow puts it: T (the test VM that the wizard made) on this server without a role and
    # the proof saved, I on this server without a role, O on the node with its cluster role.
    function global:Test-HVMeasureEnd {
        param([string]$Flow)
        $vm = $global:HVMeasureFlows[$Flow].Vm
        $where = Get-HVP5Where -Name $vm
        $role = Get-HVP5Role -Name $vm
        if ($Flow -eq 'O') { return ($where -eq 'AZL-N1' -and $null -ne $role -and "$($role.State)" -eq 'Online') }
        if ($where -ne 'host' -or $null -ne $role -or (Get-HVP5Vm $vm).IsClustered) { return $false }
        if ($Flow -eq 'I') { return $true }
        $proof = (Read-HVP5Record).proof
        return ($null -ne $proof -and "$($proof.care)" -eq 'proven' -and "$($proof.cluster)" -eq 'AZL-OLD')
    }

    # The flow itself, started as Invoke-PhaseMove starts it after its page (the gates, the record, the facts, the page).
    function global:Start-HVMeasureFlow {
        param([string]$Flow)
        $run = New-MoveRun -Cfg (New-HVP5Cfg)
        $stop = Test-MovePhaseGates -Run $run
        if ($null -eq $stop) { $stop = Open-MoveRecord -Run $run }
        if ($null -eq $stop) { $stop = Invoke-ClusterToolsFlow -Run $run }
        if ($null -ne $stop) { throw "phase 5 stopped before the flow, with $stop" }
        $null = Read-MoveRunFacts -Run $run
        $null = Write-MovePhasePage -Run $run
        return (Get-HVExit (Invoke-MovePhaseFlow -Run $run -Pick @{ Flow = $Flow; Entry = $null }))
    }

    # One run in a session that cannot ask, with every answer of the flow queued as yes and yes for anything left. The place is taken
    # without a question, so that the flow reaches its steps.
    function global:Invoke-HVMeasureNoAsk {
        param([string]$Flow, [string]$Way)
        $f = $global:HVMeasureFlows[$Flow]
        Set-HVCanAsk $false
        if ($f.OnePlace) { Set-HVP5OnePlace }
        $global:HVCanReadKey = $true
        Set-HVKeys $f.NoAskKeys
        Set-HVAnswers (@($f.Pick) + (@('y') * $f.Yes))
        Set-HVDefaultAnswer 'yes'
        if ($Way -eq 'the flow function') { return (Start-HVMeasureFlow -Flow $Flow) }
        if ($Way -eq 'the phase function') { return (Get-HVExit (Invoke-PhaseMove -Cfg (New-HVP5Cfg))) }
        Install-HVNoRemote
        return (Get-HVExit (Invoke-HyperVNode -Bound @{ Phase = 5; ClusterName = 'AZL-OLD'; SwitchName = 'ExtSwitch' }))
    }
}

AfterAll {
    $m = $global:HVMeasure
    [Console]::WriteLine("MEASURE moves: flows that end with every VM where it should be = $($m.Right) of 3; changing commands without a yes = " +
        "$($m.Unasked) (target 0); changing commands in a session that cannot ask = $($m.NoAsk) (target 0)")
    Restore-HVEnvironment
}

Describe 'Phase 5 measured: each flow answered yes throughout' {
    It 'flow <Flow> ends with exit 0 and every VM where it should be, read from the world' -ForEach @(
        @{ Flow = 'T' }, @{ Flow = 'I' }, @{ Flow = 'O' }
    ) {
        Initialize-HVMeasure -Flow $Flow
        $code = Invoke-HVMeasure -Flow $Flow -Answers (@('y') * $global:HVMeasureFlows[$Flow].Yes)
        $end = Test-HVMeasureEnd -Flow $Flow
        $others = (@(Get-HVMeasureOthers -Vm $global:HVMeasureFlows[$Flow].Vm) -join ',') -eq ($global:HVMeasureOthers0 -join ',')
        if ($code -eq 0 -and $end -and $others) { $global:HVMeasure.Right++ }
        $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken'
        $code | Should -Be 0
        $end | Should -BeTrue -Because "the VM of the flow is where the flow puts it (now: $(Get-HVP5Where -Name $global:HVMeasureFlows[$Flow].Vm))"
        $others | Should -BeTrue -Because 'every other VM is where it was'
        Get-HVMeasureUnasked | Should -Be 0 -Because "each changing command had its yes ($(Get-HVP5Changes))"
    }
}

Describe 'Phase 5 measured: a no at each question' {
    It 'flow <Flow>, a no to "<Question>": no changing command runs without a yes' -ForEach $script:NoCases {
        Initialize-HVMeasure -Flow $Flow
        $null = Invoke-HVMeasure -Flow $Flow -Answers $Answers
        $unasked = Get-HVMeasureUnasked
        $global:HVMeasure.Unasked += $unasked
        @($global:HVMeasureAsked | Where-Object { $_.Q -eq $Question -and $_.A -eq 'n' }).Count | Should -Be 1 -Because 'the no went to that question'
        $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken'
        $unasked | Should -Be 0 -Because "the changing commands of the run were: $(Get-HVP5Changes)"
    }
}

Describe 'Phase 5 measured: a session that cannot ask' {
    It 'flow <Flow> started through <Way>: none of the counted commands runs and every VM stays where it was' -ForEach $script:NoAskCases {
        Initialize-HVMeasure -Flow $Flow
        $null = Invoke-HVMeasureNoAsk -Flow $Flow -Way $Way
        $count = Get-HVMeasureCount
        $global:HVMeasure.NoAsk += $count
        $count | Should -Be 0 -Because "the changing commands of the run were: $(Get-HVP5Changes)"
        (@(Get-HVProofPlaces) -join ',') | Should -Be ($global:HVMeasurePlaces0 -join ',')
        if ($Way -ne 'the flow function') { return }
        (Get-HVConsoleMatch '^-- (Prove the path: a test VM from the cluster|Move VMs from) ').Count | Should -Be 1 -Because 'the flow itself was started'
        if ($Flow -eq 'T') { return }
        $declined = "^INFO $Flow\.2 .+: not done, nobody can answer\. Nothing was changed by this step\.$"
        (Get-HVLineMatch $declined).Count | Should -Be 1 -Because 'the VM that is off reached the step that changes, and nobody answered it'
    }
}
