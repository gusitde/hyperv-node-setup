# A card on a private or internal switch whose name the node lacks (Move/CardSwitch.ps1, Move/Place.ps1, Move/Blockers.ps1,
# Move/Plan.ps1, Move/CopyCards.ps1, Phases/MoveEnd.ps1): the wizard never puts such a card on an external switch alone. It says why,
# asks, and "not connected" is what Enter takes; a card on an external switch here keeps the way of before; the end of the run
# names what became of each card. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A card on a private or internal switch, and a node that has only an external one' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Node = Get-HVEngNodeRow 'azl-n1'
        $script:Node.Facts.Switches = @('ExtSwitch')
        $script:Node.Facts.SwitchTypes = @{ ExtSwitch = 'External' }
        $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'LabPrivate'; SwitchType = 'Private' },
            [pscustomobject]@{ Name = 'LabInternal'; SwitchType = 'Internal' }, [pscustomobject]@{ Name = 'LabExt'; SwitchType = 'External' })
        Mock Get-MoveSideText { 'AZL-N1' }
    }

    # S-SWITCH-1 A card on a private or internal switch is not put on the physical network of the node without a yes.
    #   Given   a VM card on the private switch 'LabPrivate' of this server, and a node whose only switch 'ExtSwitch' is external,
    #   When    the place question runs and Enter is pressed; then for an internal switch "connect" is chosen; then for an
    #           external switch here; and the plan, the move and the end of the run are made from the first answer,
    #   Then    a WARN line says why, the question offers "connect the cards to 'ExtSwitch' there" and "leave the cards not
    #           connected" with the second as the default, Enter leaves the card not connected (its plan line says so, the move
    #           disconnects it in Hyper-V's report and in a copy, no "Azure verification" warning), "connect" gives 'ExtSwitch',
    #           an external switch here is taken without a question, and the end of the run names the card and what became of it,
    #   So that a card that reached only this server is never put on another network without the person's word,
    #   As measured by the WARN line, the question and its default, the table of chosen switches, the plan line, the Disconnect
    #           of the plan and of the copy, and the INFO line after the end table.
    It 'S-SWITCH-1: a private or internal switch is asked about, Enter leaves the card not connected, and the end says so' {
        Set-HVAnswers @('')
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('LabPrivate')
        $r.Code | Should -Be 0
        $r.Value.ContainsKey('LabPrivate') | Should -BeTrue
        $r.Value['LabPrivate'] | Should -Be ''
        $warn = "^WARN 'LabPrivate' is a private switch on this server: a card on it reaches only the VMs of this server\. 'ExtSwitch' on AZL-N1 " +
            'is an external switch: a card on it reaches the physical network there\. The wizard does not decide this alone'
        @(Get-HVLineMatch $warn).Count | Should -Be 1
        @(Get-HVConsoleMatch "What becomes of the cards on 'LabPrivate' on AZL-N1\?").Count | Should -Be 1
        @(Get-HVConsoleMatch "1\) connect the cards to 'ExtSwitch' there").Count | Should -Be 1
        @(Get-HVConsoleMatch '2\) leave the cards not connected').Count | Should -Be 1

        Set-HVAnswers @('1')
        (Select-MoveSwitches -Node $script:Node -Wanted @('LabInternal')).Value['LabInternal'] | Should -Be 'ExtSwitch'
        @(Get-HVLineMatch "^WARN 'LabInternal' is an internal switch on this server: a card on it reaches only this server and its VMs\.").Count |
            Should -Be 1
        $asked = $global:HVPrompts.Count
        (Select-MoveSwitches -Node $script:Node -Wanted @('LabExt')).Value['LabExt'] | Should -Be 'ExtSwitch'
        $global:HVPrompts.Count | Should -Be $asked -Because 'a card on an external switch here keeps the way of before'

        $card = @{ Name = 'Net1'; Switch = 'LabPrivate'; Mac = '00-15-5D-01-02-03'; Vlan = '' }
        $plan = @{ Row = @{ name = 'APP-PRIV01'; cards = @($card) }; Have = @('ExtSwitch'); Wishes = @{}; Switches = $r.Value; Connect = @(); Disconnect = @()
            Refused = @() }
        (@(Get-MoveCardLines -Plan $plan) -join ' ') | Should -Match "stays unconnected there, as you chose: 'LabPrivate' is a private or internal switch here"
        @(Get-MovePlanWarnings -Plan $plan -Target $null).Count | Should -Be 0
        $source = [pscustomobject]@{ Name = 'Net1'; SwitchName = 'LabPrivate'; MacAddress = '00155D010203' }
        Add-MovePlanCard -Plan $plan -Entry @{ Source = $source } -Index 0
        @($plan.Disconnect).Count | Should -Be 1
        @($plan.Refused).Count | Should -Be 0

        Mock Get-VMNetworkAdapter { @($source) }
        Mock Connect-VMNetworkAdapter { }
        Mock Disconnect-VMNetworkAdapter { }
        $plan.Disconnect = @()
        Connect-MoveCopyCards -Plan $plan -Report @{ VM = 'copied' }
        Should -Invoke Disconnect-VMNetworkAdapter -Times 1 -Exactly
        Should -Invoke Connect-VMNetworkAdapter -Times 0 -Exactly

        $done = [pscustomobject]@{ VM = 'APP-PRIV01'; Result = 'moved'; Time = '1 min'; 'Now on' = 'AZL-N1'; Kind = 'moved' }
        $run = @{ Results = @($done); CardNotes = @(Get-MoveCardFates -Plan $plan) }
        Write-MoveEndTable -Run $run
        @(Get-HVLineMatch "^INFO APP-PRIV01, card 'Net1': left not connected on AZL-N1 \(it was on 'LabPrivate'\)$").Count | Should -Be 1
    }
    # S-SWITCH-1, second case: the type of the switch here cannot be read.
    #   Given   a card on the switch 'LabGone', whose type this server does not show, and a node whose only switch is external,
    #   When    the place question runs; then the switches of this server cannot be read at all,
    #   Then    one WARN line says that the type could not be read, that the cards are placed as before on 'ExtSwitch', and to look
    #           at them after the move; no question is asked, and 'ExtSwitch' is taken,
    #   So that a card is never placed in silence when the wizard cannot tell what its switch reaches,
    #   As measured by the WARN line, the questions asked and the table of chosen switches.
    It 'S-SWITCH-1, second case: a switch type here that cannot be read is a WARN line, and the card is placed as before' {
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('LabGone')
        $r.Value['LabGone'] | Should -Be 'ExtSwitch'
        $warn = "^WARN The type of the switch 'LabGone' on this server could not be read, so its cards are placed as before, on 'ExtSwitch' " +
            'on AZL-N1: look at them after the move\.$'
        @(Get-HVLineMatch $warn).Count | Should -Be 1
        Mock Get-VMSwitch { throw 'The operation failed: access denied.' }
        (Select-MoveSwitches -Node $script:Node -Wanted @('LabPrivate')).Value['LabPrivate'] | Should -Be 'ExtSwitch'
        @(Get-HVLineMatch "^WARN The type of the switch 'LabPrivate' on this server could not be read").Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }

    # S-SWITCH-1, third case: flow I, the same rule the other way.
    #   Given   a VM on AZL-N1 with a card on the node's private switch 'NodePriv' and one on its external switch 'NodeExt', and this
    #           server, which lacks both, with the switch 'LabExt' of the settings, an external one,
    #   When    the marked VM is asked about after the marking and Enter is pressed,
    #   Then    a WARN line says what 'NodePriv' reaches on AZL-N1 and that 'LabExt' reaches the physical network, one question asks
    #           about 'NodePriv' (none about 'NodeExt'), Enter leaves its cards not connected, the target of the VM's check takes ''
    #           for it and 'LabExt' for 'NodeExt', and the plan line names the switch on AZL-N1,
    #   So that a card that reached only the VMs of a node is never put on the network of this server without the person's word,
    #   As measured by the WARN line, the questions, the table of the run, the chosen switches of the target and the plan line.
    It 'S-SWITCH-1, third case: in flow I a private switch of the node onto an external one here is asked about the same way' {
        $script:Node.Facts.SwitchTypes = @{ NodePriv = 'Private'; NodeExt = 'External' }
        $run = @{ Cfg = @{ SwitchName = 'LabExt' }; Nodes = @($script:Node) }
        $row = @{ computer = 'AZL-N1'; cards = @(@{ Name = 'Net1'; Switch = 'NodePriv' }, @{ Name = 'Net2'; Switch = 'NodeExt' }) }
        Set-HVAnswers @('')
        $r = Confirm-MoveInSwitchKinds -Run $run -Rows @($row)
        $r.Code | Should -Be 0
        $r.Value['AZL-N1|NodePriv'] | Should -Be ''
        $r.Value['AZL-N1|NodeExt'] | Should -Be 'LabExt'
        $warn = "^WARN 'NodePriv' is a private switch on AZL-N1: a card on it reaches only the VMs of AZL-N1\. 'LabExt' on this server is an " +
            'external switch: a card on it reaches the physical network there\.'
        @(Get-HVLineMatch $warn).Count | Should -Be 1
        @(Get-HVConsoleMatch "What becomes of the cards on 'NodePriv' on this server\?").Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 1

        Mock Get-HostMoveTarget { @{ Switch = 'LabExt'; Switches = @('LabExt'); Chosen = @{}; Wishes = @{}; NoRepair = '' } }
        $ctx = @{ Run = @{ Cfg = $run.Cfg; Record = @{}; InSwitches = $r.Value }; Row = $row; Node = $script:Node }
        $t = Get-MoveInTarget -Ctx $ctx -Before $null
        $t.Chosen['NodePriv'] | Should -Be ''
        $t.Chosen['NodeExt'] | Should -Be 'LabExt'
        $plan = @{ Row = $row; From = 'azl-n1.corp.example'; FromLabel = 'AZL-N1'; Have = @('LabExt'); Wishes = @{}; Switches = $t.Chosen }
        $said = "stays unconnected there, as you chose: 'NodePriv' is a private or internal switch on AZL-N1"
        (@(Get-MoveCardLines -Plan $plan) -join ' ') | Should -Match $said
    }

    # S-PLACE-1 The line of the only switch never says "without a question" when a question about its cards follows.
    #   Given   a card on the private switch 'LabPrivate' of this server and a node whose only switch 'ExtSwitch' is external; then
    #           a card on the external switch 'LabExt' here,
    #   When    the place question runs for each,
    #   Then    for 'LabPrivate' the INFO line says that 'ExtSwitch' is the only switch there and that the question below decides,
    #           and the WARN line and the question follow it; for 'LabExt' the INFO line says that it is taken without a question,
    #           and none follows,
    #   So that the console never says that something is taken without a question right before it asks about it,
    #   As measured by the INFO lines, their order against the question, and the questions asked.
    It 'S-PLACE-1: the only switch of the node is said to be decided by the question below when one follows' {
        Set-HVAnswers @('')
        $null = Select-MoveSwitches -Node $script:Node -Wanted @('LabPrivate')
        $only = "INFO The switch on AZL-N1 for 'LabPrivate': ExtSwitch (the only switch there; the question below decides what becomes of the " +
            "cards on 'LabPrivate')"
        @($global:HVLines)[1] | Should -BeExactly $only
        @($global:HVLines)[2] | Should -BeLike "WARN 'LabPrivate' is a private switch on this server*"
        @(Get-HVLineMatch 'taken without a question').Count | Should -Be 0
        $global:HVPrompts.Count | Should -Be 1

        Clear-HVRun
        $null = Select-MoveSwitches -Node $script:Node -Wanted @('LabExt')
        @(Get-HVLineMatch "^INFO The switch on AZL-N1 for 'LabExt': ExtSwitch \(the only one, so it is taken without a question\)$").Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }
}
