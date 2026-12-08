# Phase 5, the plan and Hyper-V's own check (Move/Plan.ps1): New-MovePlan, how Compare-VM's answer is sorted (a 33012 becomes
# a card to connect or to disconnect, anything else is refused with Hyper-V's own message, what the proof saw while a VM is under
# the cluster's care is deferred), a Compare-VM that throws, the sign-in hints and the commands as the step shows them.
# Compare-VM changes nothing: every test of Test-MovePlan proves that no changing command ran. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'New-MovePlan and the words of a side' {
    BeforeEach { Initialize-HVMoveTest }
    It 'a plan before Hyper-V was asked: the facts given, nothing found yet' {
        $p = New-MovePlan -Row ([pscustomobject]@{ name = 'A' }) -Vm $null -From 'azl-n1.corp.example' -FromLabel 'AZL-N1' -To 'hv.corp.example' `
            -ToLabel 'HV' -Folder 'V:\Hyper-V\A' -Switches @{ Old = 'ExtSwitch' }
        $p.From | Should -Be 'azl-n1.corp.example'
        $p.To | Should -Be 'hv.corp.example'
        $p.Folder | Should -Be 'V:\Hyper-V\A'
        $p.Switches['Old'] | Should -Be 'ExtSwitch'
        $p.Compared | Should -BeFalse
        $p.SourceChanged | Should -BeFalse
        foreach ($key in 'Connect', 'Disconnect', 'Refused', 'Deferred', 'Have') { @($p[$key]).Count | Should -Be 0 -Because $key }
    }
    It 'switches that are $null become an empty table' {
        $p = New-MovePlan -Row $null -Vm $null -From '' -FromLabel 'HV' -To 'azl-n1.corp.example' -ToLabel 'AZL-N1' -Folder 'C:\x' -Switches $null
        $p.Switches | Should -BeOfType [hashtable]
        $p.Switches.Count | Should -Be 0
    }
    It 'Get-MoveSideText: the side that is not this server is the label of the node, the other one says this server' {
        $in = @{ From = 'azl-n1.corp.example'; FromLabel = 'AZL-N1'; To = 'hv.corp.example'; ToLabel = 'HV-NODE-01' }
        Get-MoveSideText -Plan $in -Side 'from' | Should -Be 'AZL-N1'
        Get-MoveSideText -Plan $in -Side 'to' | Should -Be 'this server'
        $out = @{ From = ''; FromLabel = 'HV-NODE-01'; To = 'azl-n2.corp.example'; ToLabel = 'AZL-N2' }
        Get-MoveSideText -Plan $out -Side 'from' | Should -Be 'this server'
        Get-MoveSideText -Plan $out -Side 'to' | Should -Be 'AZL-N2'
    }
    It 'Get-MoveReportText: Hyper-V own first line without its closing dot, then the message id' {
        $e = New-HVEngEntry -Id 24004 -Message "The processors differ.`nSecond line is not shown."
        Get-MoveReportText -Entry $e | Should -Be 'The processors differ (message 24004)'
    }
}

Describe 'Set-MovePlanFindings: what Compare-VM found, sorted' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Plan = @{ Have = @('ExtSwitch', 'Other'); Wishes = @{}; Switches = @{}; ToLabel = 'AZL-N1'; From = ''; To = 'azl-n1.corp.example'
            Connect = @('old'); Disconnect = @('old'); Refused = @('old'); Deferred = @('old') }
    }
    It 'a 33012 for a card whose switch is missing goes to Connect with the switch chosen for it (place, index, MAC, was, source)' {
        $src = New-HVEngSource -Name 'NIC A' -Switch 'Lost' -Mac '00-15-5d-0a-0b-0c'
        $script:Plan.Switches = @{ Lost = 'Other' }
        Set-MovePlanFindings -Plan $script:Plan -Found @(New-HVEngEntry -Id 24004 -Message 'x.'; New-HVEngEntry -Source $src)
        @($script:Plan.Connect).Count | Should -Be 1
        $c = $script:Plan.Connect[0]
        $c.Index | Should -Be 1
        $c.Card | Should -Be 'NIC A'
        $c.Mac | Should -Be '00155D0A0B0C'
        $c.Was | Should -Be 'Lost'
        $c.To | Should -Be 'Other'
        $c.Source | Should -Be $src
        @($script:Plan.Disconnect).Count | Should -Be 0
    }
    It 'the switch a card was on there before (the record) is taken when the destination has it, before the one chosen' {
        $src = New-HVEngSource -Switch 'Lost' -Mac '00155D0A0B0C'
        $script:Plan.Wishes = @{ '00155D0A0B0C' = 'Other' }
        $script:Plan.Switches = @{ Lost = 'ExtSwitch' }
        Set-MovePlanFindings -Plan $script:Plan -Found @(New-HVEngEntry -Source $src)
        $script:Plan.Connect[0].To | Should -Be 'Other'
    }
    It 'a 33012 for a card on a switch of Azure Local itself goes to Disconnect, never to Connect, and no switch is asked for it' {
        $src = New-HVEngSource -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        $script:Plan.Switches = @{ AZSHCI_HOST_IMDS = 'Other' }
        $entry = New-HVEngEntry -Message "Could not find Ethernet switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'." -Source $src
        Set-MovePlanFindings -Plan $script:Plan -Found @($entry)
        @($script:Plan.Connect).Count | Should -Be 0
        @($script:Plan.Disconnect).Count | Should -Be 1
        $script:Plan.Disconnect[0].Was | Should -Be 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        $script:Plan.Disconnect[0].To | Should -Be ''
        @($script:Plan.Refused).Count | Should -Be 0
    }
    It 'a card that needs a switch and none is chosen is a refusal that names the card, the side and the missing switch' {
        $src = New-HVEngSource -Name 'NIC B' -Switch 'Lost'
        Set-MovePlanFindings -Plan $script:Plan -Found @(New-HVEngEntry -Source $src)
        @($script:Plan.Connect).Count | Should -Be 0
        $script:Plan.Refused | Should -Be @("the card 'NIC B' needs a switch on AZL-N1 and none is chosen (there is no switch 'Lost' there)")
        $script:Plan.From = 'azl-n2.corp.example'; $script:Plan.FromLabel = 'AZL-N2'; $script:Plan.To = 'hv.corp.example'; $script:Plan.ToLabel = 'HV'
        Set-MovePlanFindings -Plan $script:Plan -Found @(New-HVEngEntry -Source $src)
        $script:Plan.Refused[0] | Should -BeLike "*needs a switch on this server and none is chosen*"
    }
    It 'any other answer is a refusal with Hyper-V own message and its id; the old findings are gone' {
        $found = @((New-HVEngEntry -Id 24004 -Message 'The processor features differ.'), (New-HVEngEntry -Id 21026 -Message 'No storage there'))
        Set-MovePlanFindings -Plan $script:Plan -Found $found
        $script:Plan.Refused | Should -Be @('Hyper-V says: The processor features differ (message 24004)', 'Hyper-V says: No storage there (message 21026)')
        @($script:Plan.Connect).Count + @($script:Plan.Disconnect).Count + @($script:Plan.Deferred).Count | Should -Be 0
    }
    It 'with the answer the proof saw for the clustered test VM, a matching id is deferred (text, number or text id alike), another is refused' {
        $proof = @{ ids = @(24004, '21026'); error = '' }
        $found = @((New-HVEngEntry -Id 24004 -Message 'The processor features differ.'), (New-HVEngEntry -Id 21026 -Message 'Cluster'),
            (New-HVEngEntry -Id 31337 -Message 'New'))
        Set-MovePlanFindings -Plan $script:Plan -Found $found -Clustered $proof
        @($script:Plan.Deferred).Count | Should -Be 2
        $script:Plan.Deferred[0] | Should -Be ('Hyper-V says The processor features differ (message 24004) while the cluster cares for it, as it did for the ' +
            'test VM: checked again at step I.3 once the role is gone')
        $script:Plan.Refused | Should -Be @('Hyper-V says: New (message 31337)')
    }
    It 'without that answer the same ids are refused: nothing is deferred' {
        Set-MovePlanFindings -Plan $script:Plan -Found @(New-HVEngEntry -Id 24004 -Message 'Differ.')
        @($script:Plan.Deferred).Count | Should -Be 0
        @($script:Plan.Refused).Count | Should -Be 1
    }
    It 'a 33012 is never deferred, even when the proof saw the id: it is a card to repair' {
        $src = New-HVEngSource -Switch 'Lost'
        $script:Plan.Switches = @{ Lost = 'Other' }
        Set-MovePlanFindings -Plan $script:Plan -Found @(New-HVEngEntry -Source $src) -Clustered @{ ids = @(33012); error = '' }
        @($script:Plan.Connect).Count | Should -Be 1
        @($script:Plan.Deferred).Count | Should -Be 0
    }
}

Describe 'Get-MoveSignInHint: what a failed sign-in between the two servers means' {
    It '<Label>' -ForEach @(
        @{ Label = '0x8009030E: the node could not act for the account'; Text = 'The server rejected: 0x8009030E (SEC_E_NO_CREDENTIALS)'
            Want = '*could not act for your account*Protected Users*sensitive and cannot be delegated*some minutes*' }
        @{ Label = 'credentials'; Text = 'The credentials supplied are not valid'; Want = '*The sign-in between the two servers failed: phase 2 sets it*' }
        @{ Label = 'a logon failure'; Text = 'A logon failure occurred'; Want = '*sign-in between the two servers failed*' }
        @{ Label = '0x80090322'; Text = 'Failed with 0x80090322'; Want = '*sign-in between the two servers failed*' }
    ) {
        Get-MoveSignInHint -Problem (New-HVEngError -Text $Text) | Should -BeLike $Want
    }
    It 'the account sentence wins when the text names both 0x8009030E and credentials' {
        Get-MoveSignInHint -Problem (New-HVEngError -Text 'credentials: 0x8009030E') | Should -BeLike '*could not act for your account*'
    }
    It 'another error has no hint' {
        Get-MoveSignInHint -Problem (New-HVEngError -Text 'The disk is full') | Should -Be ''
    }
}

Describe 'Test-MovePlan: Hyper-V is asked, nothing is changed' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Lost = New-HVMoveCard -Switch 'ClusterOnly' -Mac '00155D112233'
        $null = Add-HVEngVm -Name 'MULTI' -Cards @($script:Lost)
    }
    It 'a VM that fits: asked once with the destination and the folder, answered, no objection, no changing command' {
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p
        $p.Compared | Should -BeTrue
        @($p.Refused).Count + @($p.Connect).Count + @($p.Disconnect).Count + @($p.Deferred).Count | Should -Be 0
        $asked = @(Get-HVMoveCalls 'Compare-VM')
        $asked.Count | Should -Be 1
        $asked[0].Args.VM | Should -Be 'APP-WEB01'
        $asked[0].Args.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $asked[0].Args.IncludeStorage | Should -BeTrue
        $asked[0].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\APP-WEB01'
        $asked[0].Args.FromReport | Should -BeFalse
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'a card on a switch the destination lacks becomes a card to connect to the switch chosen; the live VM keeps its switch' {
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        $p.Compared | Should -BeTrue
        @($p.Connect).Count | Should -Be 1
        $p.Connect[0].To | Should -Be 'ExtSwitch'
        $p.Connect[0].Mac | Should -Be '00155D112233'
        $p.Connect[0].Index | Should -Be 0
        @($p.Refused).Count | Should -Be 0
        Get-HVChangeCalls | Should -HaveCount 0
        $script:Lost.SwitchName | Should -Be 'ClusterOnly'
    }
    It 'the same card with no switch chosen refuses the plan, in the words of the card and the side' {
        $p = New-HVEngPlan -Name 'MULTI'
        Test-MovePlan -Plan $p
        $p.Refused | Should -Be @("the card 'Network Adapter' needs a switch on this server and none is chosen (there is no switch 'ClusterOnly' there)")
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'a card on a switch of Azure Local itself is disconnected in the report, not connected, not refused' {
        $imds = New-HVMoveCard -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' -Mac '00155D445566'
        $null = Add-HVEngVm -Name 'LEGACY' -Cards @($imds)
        $p = New-HVEngPlan -Name 'LEGACY'
        Test-MovePlan -Plan $p
        @($p.Disconnect).Count | Should -Be 1
        $p.Disconnect[0].Mac | Should -Be '00155D445566'
        @($p.Connect).Count + @($p.Refused).Count | Should -Be 0
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'two cards on two missing switches each get the switch of their own' {
        $a = New-HVMoveCard -Name 'A' -Switch 'SwA'; $b = New-HVMoveCard -Name 'B' -Switch 'SwB'
        $null = Add-HVEngVm -Name 'TWOCARDS' -Cards @($a, $b)
        $p = New-HVEngPlan -Name 'TWOCARDS' -Have @('ExtSwitch', 'Other', 'Third') -Switches @{ SwA = 'Other'; SwB = 'Third' }
        $p.To = 'hv-node-01.corp.example'
        Test-MovePlan -Plan $p
        $p.Connect.Count | Should -Be 2
        ($p.Connect | Where-Object { $_.Card -eq 'A' }).To | Should -Be 'Other'
        ($p.Connect | Where-Object { $_.Card -eq 'B' }).To | Should -Be 'Third'
    }
    It 'another message of Hyper-V stops the plan with its own message and id' {
        $script:W.MoveIncompat['APP-WEB01'] = @(@{ Message = 'The processor features of the two servers differ.'; MessageId = 24004 })
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p
        $p.Refused | Should -Be @('Hyper-V says: The processor features of the two servers differ (message 24004)')
        $p.Compared | Should -BeTrue
    }
    It 'a Compare-VM that throws: the plan is refused with the first line, it is not compared, and Test-MovePlan does not throw' {
        $script:W.MoveCompareFails = "The server is not there.`nMore detail."
        $p = New-HVEngPlan -Name 'APP-WEB01'
        { Test-MovePlan -Plan $p } | Should -Not -Throw
        $p.Compared | Should -BeFalse
        $p.Refused | Should -Be @("Hyper-V's own check of the move (Compare-VM) could not run: The server is not there.")
    }
    It 'a sign-in error adds the sentence of 0x8009030E, or the sentence of the failed sign-in' {
        $script:W.MoveCompareFails = 'Failed: 0x8009030E'
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p
        $p.Refused[0] | Should -BeLike "*(Compare-VM) could not run: Failed: 0x8009030E. The node could not act for your account*"
        $script:W.MoveCompareFails = 'The credentials are not valid'
        Test-MovePlan -Plan $p
        $p.Refused[0] | Should -BeLike '*could not run: The credentials are not valid. The sign-in between the two servers failed*'
    }
    It 'a folder that cannot be named is refused before Hyper-V is asked' {
        $p = New-HVEngPlan -Name 'APP-WEB01' -Folder ''
        $p.Folder = ''
        Test-MovePlan -Plan $p
        $p.Refused | Should -Be @('no folder at the destination could be named for it')
        $p.Compared | Should -BeFalse
        Get-HVMoveCalls 'Compare-VM' | Should -HaveCount 0
        $p.Folder = 'C:\..\Windows'
        Test-MovePlan -Plan $p
        @($p.Refused).Count | Should -Be 1
        Get-HVMoveCalls 'Compare-VM' | Should -HaveCount 0
    }
    It 'a second question forgets the first answer' {
        $script:W.MoveIncompat['APP-WEB01'] = @(@{ Message = 'Nope.'; MessageId = 11111 })
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p
        @($p.Refused).Count | Should -Be 1
        $script:W.MoveIncompat.Clear()
        Test-MovePlan -Plan $p
        @($p.Refused).Count | Should -Be 0
        $p.Compared | Should -BeTrue
    }
}

Describe 'Set-MovePlanFindings: an entry whose card is not named' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Plan = @{ Have = @('ExtSwitch'); Wishes = @{}; Switches = @{ Lost = 'ExtSwitch' }; ToLabel = 'AZL-N1'; From = ''; To = 'azl-n1.corp.example'
            Connect = @(); Disconnect = @(); Refused = @(); Deferred = @() }
    }
    It 'a 33012 without a card (Source is empty) is never repaired by guessing: nothing is connected or disconnected, the plan is refused' {
        Set-MovePlanFindings -Plan $script:Plan -Found @(New-HVEngEntry -Source $null)
        @($script:Plan.Connect).Count + @($script:Plan.Disconnect).Count | Should -Be 0
        @($script:Plan.Refused).Count | Should -Be 1
    }
    It 'an empty answer of Compare-VM leaves the plan as it is, with the old findings gone' {
        $script:Plan.Refused = @('old')
        Set-MovePlanFindings -Plan $script:Plan -Found @()
        @($script:Plan.Connect).Count + @($script:Plan.Disconnect).Count + @($script:Plan.Refused).Count + @($script:Plan.Deferred).Count | Should -Be 0
    }
}
