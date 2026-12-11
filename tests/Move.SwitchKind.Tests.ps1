# A card on a private or internal switch whose name the node lacks (Move/CardSwitch.ps1, Move/Place.ps1, Move/Blockers.ps1,
# Move/Plan.ps1, Move/CopyRun.ps1, Phases/MoveEnd.ps1): the wizard never puts such a card on an external switch alone. It says why,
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
}
