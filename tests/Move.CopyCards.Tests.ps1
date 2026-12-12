# The cards of a VM in a move by copy (Move/CopyCards.ps1, Connect-MoveCopyCards): Hyper-V registers the copied configuration as a
# planned VM (Compare-VM -Path -Register), and its report is repaired before the import. A card whose switch the node lacks reads no
# switch name on the planned VM, while the report holds an entry 33012 for it. Two cards of one name and the MAC address 000000000000
# (a VM that never started) are taken in their order. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    Remove-Variable -Name HVPlanned, HVNo -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'A move by copy: the cards of the planned VM' {
    BeforeEach {
        Initialize-HVMoveTest
        Mock Connect-VMNetworkAdapter { }
        Mock Disconnect-VMNetworkAdapter { }
    }

    # S-COPYCARD-1 A card that the plan leaves not connected is disconnected on the report's own card object, whatever its switch reads.
    #   Given   a VM off with the card 'Net1' on the private switch 'LabPrivate' that the node lacks, left not connected by the
    #           person's answer, and the card 'Net2' that goes to 'ExtSwitch'; the planned VM of the copy reads no switch name for
    #           'Net1', and Hyper-V's report holds an entry 33012 for it whose Source is the report's own card object; then a report
    #           whose card the check did not see,
    #   When    the cards of the copy are repaired before the import,
    #   Then    'Net1' is disconnected once, on the Source of its entry 33012; 'Net2' is connected to 'ExtSwitch' once; and the card
    #           that the check did not see stops the import with its name,
    #   So that Hyper-V takes the copy of a VM whose card was on a switch the node lacks, and the copy is never thrown away for it,
    #   As measured by the card objects that Disconnect-VMNetworkAdapter and Connect-VMNetworkAdapter were given, and the error.
    It 'S-COPYCARD-1: a card left not connected is disconnected on the Source of its entry 33012, though the planned VM reads no switch' {
        $cards = @(@{ Name = 'Net1'; Switch = 'LabPrivate'; Mac = '00-15-5D-01-02-03'; Vlan = '' },
            @{ Name = 'Net2'; Switch = 'LabExt'; Mac = '00-15-5D-01-02-04'; Vlan = '' })
        $plan = @{ Row = @{ name = 'APP-PRIV01'; cards = $cards }; Have = @('ExtSwitch'); Wishes = @{}
            Switches = @{ LabPrivate = ''; LabExt = 'ExtSwitch' }; Connect = @(); Disconnect = @(); Refused = @() }
        $global:HVPlanned = @([pscustomobject]@{ Name = 'Net1'; SwitchName = ''; MacAddress = '00155D010203'; Of = 'planned VM' },
            [pscustomobject]@{ Name = 'Net2'; SwitchName = ''; MacAddress = '00155D010204'; Of = 'planned VM' })
        $source = [pscustomobject]@{ Name = 'Net1'; SwitchName = ''; MacAddress = '00155D010203'; Of = 'report' }
        $entry = @{ MessageId = 33012; Message = "Could not find Ethernet switch 'LabPrivate'."; Source = $source }
        $report = @{ VM = 'planned'; Incompatibilities = @($entry) }
        Mock Get-VMNetworkAdapter { $global:HVPlanned }
        Connect-MoveCopyCards -Plan $plan -Report $report
        Should -Invoke Disconnect-VMNetworkAdapter -Times 1 -Exactly
        Should -Invoke Disconnect-VMNetworkAdapter -Times 1 -Exactly -ParameterFilter {
            $VMNetworkAdapter.Of -eq 'report' -and $VMNetworkAdapter.Name -eq 'Net1' }
        Should -Invoke Connect-VMNetworkAdapter -Times 1 -Exactly
        Should -Invoke Connect-VMNetworkAdapter -Times 1 -Exactly -ParameterFilter { $VMNetworkAdapter.Name -eq 'Net2' -and $SwitchName -eq 'ExtSwitch' }

        $global:HVPlanned = @([pscustomobject]@{ Name = 'Net9'; SwitchName = ''; MacAddress = '00155D010209' })
        { Connect-MoveCopyCards -Plan $plan -Report @{ VM = 'planned'; Incompatibilities = @() } } |
            Should -Throw "*the card 'Net9' of the copied VM is not a card the check saw*"
    }
    # S-COPYCARD-2 Two cards of one name and the MAC address 000000000000 (a VM that never started) are each repaired once, in order.
    #   Given   a VM off that never started, with two cards of the default name 'Network Adapter', both with the dynamic MAC address
    #           000000000000 and both on the switch 'LabSw' that the node lacks, which the plan replaces by 'ExtSwitch'; the planned VM
    #           of the copy lists both cards with no switch name, and Hyper-V's report holds two entries 33012, one per card, whose
    #           Sources are the report's own card objects; then the same report, whose second card the planned VM does not list,
    #   When    the cards of the copy are repaired before the import,
    #   Then    each of the two Sources is connected to 'ExtSwitch' exactly once, and no card of the planned VM itself; the same
    #           holds when the planned VM lists one card only,
    #   So that a VM with two cards of the default name moves by copy like any other, and Hyper-V's check after the repair finds no
    #           card left without its switch,
    #   As measured by the card objects that Connect-VMNetworkAdapter was given, and the count of its calls.
    It 'S-COPYCARD-2: two cards of one name and MAC 000000000000 are taken in their order, each Source repaired once' {
        $cards = @(@{ Name = 'Network Adapter'; Switch = 'LabSw'; Mac = '00-00-00-00-00-00'; Vlan = '' },
            @{ Name = 'Network Adapter'; Switch = 'LabSw'; Mac = '00-00-00-00-00-00'; Vlan = '' })
        $plan = @{ Row = @{ name = 'APP-NEW01'; cards = $cards }; Have = @('ExtSwitch'); Wishes = @{}
            Switches = @{ LabSw = 'ExtSwitch' }; Connect = @(); Disconnect = @(); Refused = @() }
        $global:HVPlanned = @([pscustomobject]@{ Name = 'Network Adapter'; SwitchName = ''; MacAddress = '000000000000'; Of = 'planned VM'; No = 1 },
            [pscustomobject]@{ Name = 'Network Adapter'; SwitchName = ''; MacAddress = '000000000000'; Of = 'planned VM'; No = 2 })
        $entries = @(foreach ($no in 1, 2) {
                $source = [pscustomobject]@{ Name = 'Network Adapter'; SwitchName = ''; MacAddress = '000000000000'; Of = 'report'; No = $no }
                @{ MessageId = 33012; Message = "Could not find Ethernet switch 'LabSw'."; Source = $source }
            })
        Mock Get-VMNetworkAdapter { $global:HVPlanned }
        Connect-MoveCopyCards -Plan $plan -Report @{ VM = 'planned'; Incompatibilities = $entries }
        Should -Invoke Connect-VMNetworkAdapter -Times 2 -Exactly
        foreach ($no in 1, 2) {
            $global:HVNo = $no
            Should -Invoke Connect-VMNetworkAdapter -Times 1 -Exactly -ParameterFilter {
                $VMNetworkAdapter.Of -eq 'report' -and $VMNetworkAdapter.No -eq $global:HVNo -and $SwitchName -eq 'ExtSwitch' }
        }
        Should -Invoke Disconnect-VMNetworkAdapter -Times 0 -Exactly

        $global:HVPlanned = @($global:HVPlanned[0])
        Connect-MoveCopyCards -Plan $plan -Report @{ VM = 'planned'; Incompatibilities = $entries }
        Should -Invoke Connect-VMNetworkAdapter -Times 4 -Exactly
        foreach ($no in 1, 2) {
            $global:HVNo = $no
            Should -Invoke Connect-VMNetworkAdapter -Times 2 -Exactly -ParameterFilter {
                $VMNetworkAdapter.Of -eq 'report' -and $VMNetworkAdapter.No -eq $global:HVNo -and $SwitchName -eq 'ExtSwitch' }
        }
    }
}
