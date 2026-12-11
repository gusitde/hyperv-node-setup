# The cards of a VM in a move by copy (Move/CopyRun.ps1, Connect-MoveCopyCards): Hyper-V registers the copied configuration as a
# planned VM (Compare-VM -Path -Register), and its report is repaired before the import. A card whose switch the node lacks reads no
# switch name on the planned VM, while the report holds an entry 33012 for it. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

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
}
