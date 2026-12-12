# A card that left this server on a switch and was left not connected at the node comes back on that switch, when the person
# does not say otherwise (Move/CardBack.ps1). The record of its way to the cluster knows the switch it was on here. Fictional
# names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = 'd4e5f6a7-b8c9-4d0e-9f1a-3b4c5d6e7f80'
    $script:Mac = '00155D0D0E0F'
    $script:Key = "$(ConvertTo-MoveId -Id $script:Id)|Private|$($script:Mac)"
    $script:Entry = [ordered]@{ at = '2026-12-09 10:00'; vm = 'APP-IN04'; id = $script:Id; way = 'to the cluster'; result = 'role made'
        cards = @([ordered]@{ name = 'Private'; mac = $script:Mac; was = 'Lab-Private'; now = '' }) }
    function script:New-BackRow {
        [pscustomobject]@{ name = 'APP-IN04'; id = $script:Id; computer = 'AZL-N1'
            cards = @(@{ Name = 'Private'; Switch = ''; Mac = $script:Mac; DynamicMac = $false; Vlan = '' }) }
    }
    function script:New-BackPlan { param([string]$Method, $Back)
        $plan = New-MovePlan -Row (New-BackRow) -Vm $null -From 'azl-n1.corp.example' -FromLabel 'AZL-N1' -To 'hv-node-01.corp.example' `
            -ToLabel 'HV-NODE-01' -Folder 'D:\Hyper-V\APP-IN04'
        $plan.Method = $Method; $plan.Back = $Back
        $plan
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A card that went out not connected comes back on its switch' {
    BeforeEach {
        Initialize-HVMoveTest
        Mock Get-VMSwitch { @([pscustomobject]@{ Name = 'Lab-Private' }, [pscustomobject]@{ Name = 'Lab-External' }) }
        Mock Get-VMNetworkAdapter { [pscustomobject]@{ Name = 'Private'; MacAddress = $script:Mac; SwitchName = '' } }
        Mock Connect-VMNetworkAdapter { }
        Mock Disconnect-VMNetworkAdapter { }
    }

    # S-CARDBACK-1 Flow I offers to put a card that went out not connected back on the switch it was on here, as the default.
    #   Given   APP-IN04 on AZL-N1 with the card 'Private' not connected there, and the record of its way to the cluster that shows
    #           the card on 'Lab-Private' here and left not connected there; this server has 'Lab-Private'; then a server without it,
    #   When    flow I asks after the marking and the person presses Enter, the move by copy repairs the cards of the copy, and the
    #           entry of the move is made; then the person answers 2; then a live move ends,
    #   Then    one INFO line and one question offer "put it back on 'Lab-Private' (it was there before it left)" first and Enter
    #           takes it; the plan line says the card goes back on 'Lab-Private'; the copy's card is connected to 'Lab-Private' and the
    #           entry records 'Lab-Private'; after 2 nothing is connected; without the switch nothing is asked; after the live move the
    #           card is connected with an OK line,
    #   So that a card that went out not connected by a choice comes back where it was, unless the person says otherwise,
    #   As measured by the line, the question, the choices, the plan line, the calls of Connect-VMNetworkAdapter, the entry and the prompts.
    It 'S-CARDBACK-1: flow I puts a card that went out not connected back on its switch here, unless the person says otherwise' {
        $run = @{ Record = @{ Moves = @($script:Entry) }; InBack = @{} }
        Set-HVAnswers @('')
        $back = Confirm-MoveInCardsBack -Run $run -Rows @(New-BackRow)
        $back.Code | Should -Be 0
        $back.Value[$script:Key] | Should -Be 'Lab-Private'
        @(Get-HVLineMatch ("^INFO Card 'Private' of APP-IN04 is not connected on AZL-N1: it left this server on the switch 'Lab-Private' and was " +
            'left not connected there\.$')).Count | Should -Be 1
        @(Get-HVConsoleMatch "What becomes of card 'Private' of APP-IN04 on this server\?").Count | Should -Be 1
        @(Get-HVConsoleMatch "1\) put it back on 'Lab-Private' \(it was there before it left\)").Count | Should -Be 1

        $run.InBack = $back.Value
        $plan = New-BackPlan -Method 'copy' -Back (Get-MoveInBack -Run $run -Id $script:Id)
        @(Get-MoveCardLines -Plan $plan)[0] |
            Should -BeLike "card 'Private' ($($script:Mac)): not connected now; it goes back on 'Lab-Private' here (it was there before it left);*"
        Connect-MoveCopyCards -Plan $plan -Report @{ VM = 'planned'; Incompatibilities = @() }
        Should -Invoke Connect-VMNetworkAdapter -Times 1 -Exactly -ParameterFilter { $SwitchName -eq 'Lab-Private' }
        (New-MoveEntryCard -Plan $plan -Card $plan.Row.cards[0]).now | Should -Be 'Lab-Private'

        Set-HVAnswers @('2')
        $run.InBack = (Confirm-MoveInCardsBack -Run $run -Rows @(New-BackRow)).Value
        $run.InBack[$script:Key] | Should -Be ''
        $back = Get-MoveInBack -Run $run -Id $script:Id
        Connect-MoveCopyCards -Plan (New-BackPlan -Method 'copy' -Back $back) -Report @{ VM = 'planned'; Incompatibilities = @() }
        Should -Invoke Connect-VMNetworkAdapter -Times 1 -Exactly -Because 'a card left not connected by the answer 2 is not connected'

        Mock Get-VMSwitch { @([pscustomobject]@{ Name = 'Lab-External' }) }
        $asked = $global:HVPrompts.Count
        (Confirm-MoveInCardsBack -Run $run -Rows @(New-BackRow)).Value.Count | Should -Be 0
        $global:HVPrompts.Count | Should -Be $asked -Because 'this server lacks the switch, so nothing is asked'

        Mock Get-MoveVM { [pscustomobject]@{ Name = 'APP-IN04' } }
        Connect-MoveBackCards -Plan (New-BackPlan -Method 'live' -Back @{ "Private|$($script:Mac)" = 'Lab-Private' })
        Should -Invoke Connect-VMNetworkAdapter -Times 2 -Exactly
        @(Get-HVLineMatch "^OK card 'Private' of APP-IN04 is on the switch 'Lab-Private' here again \(it was there before it left\)\.$").Count | Should -Be 1
    }
}
