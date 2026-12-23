# Step 5, task Verify (I.5, O.4) after a move by copy: what it says of the network of a VM that was started anew on
# another server (S-NETNEW-1 to S-NETNEW-5). A run on real servers on 23 December 2026 showed each case: the DHCP
# service had no free address for the new MAC address of a VM, the wizard waited ten minutes without a word and named
# the switch ports, its command to keep the MAC address found no card, and its own advice made the check fail.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # A card as Get-MoveCards gives it.
    function script:New-NetCard {
        param([string]$Mac, [bool]$Dynamic = $true, [string[]]$Ips = @(), [string]$Id = 'Microsoft:VM-1\CARD-1')
        return @{ Id = $Id; Name = 'Network Adapter'; Switch = 'ExtSwitch'; Mac = $Mac; DynamicMac = $Dynamic; Ips = $Ips
            Vlan = ''; Profile = ''; ProfileWhy = '' }
    }
    # The context of a VM that ran, answered at 10.20.30.44, and was moved by copy to the node AZL-N1.
    function script:New-NetCtx {
        param([object[]]$Before = @(New-NetCard -Mac '00155D000001' -Ips '10.20.30.44'), [string]$Method = 'copy')
        $row = [pscustomobject]@{ id = 'VM-1'; name = 'APP-DB1'; running = $true; cards = $Before }
        $plan = @{ Method = $Method; Row = $row; To = 'azl-n1.corp.example'; ToLabel = 'AZL-N1'; Wishes = @{} }
        return @{ Id = 'VM-1'; Name = 'APP-DB1'; Answer = '10.20.30.44'; Net = ''; Row = $row; Plan = $plan
            Node = @{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }; Run = @{ Cfg = @{ GuestStopMinutes = 1; PollSeconds = 1 } } }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Task Verify after a move by copy: the network of the VM' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Now = @(New-NetCard -Mac '00155D000099' -Ips '169.254.4.141')
        Mock Get-MoveVM { @{ Name = 'APP-DB1' } }
        Mock Get-MoveCards { $script:Now }
        Mock Get-PathLatency { $null }
        Mock Start-Sleep { }
    }

    # Given a VM that answered a ping before its move by copy, got no address from a DHCP service on the node that took
    # it, and gave itself one (169.254...); When task Verify looks for it until the minutes of the settings are over;
    # Then a line says before the wait that another address is waited for and how long at most, and the task fails with
    # both causes that fit, the range of the DHCP service first; So that nobody watches a silent window or looks for
    # the fault at the switch alone; As measured by the line, and by the text of the error.
    It 'S-NETNEW-1: a VM that no DHCP service gave an address is told as that, after a wait that is said' {
        Mock Wait-ForValue { '' }
        $why = 'APP-DB1 answered a ping at 10.20.30.44 before the move and does not now. No DHCP service gave it an address (it gave itself ' +
            '169.254.4.141). Either the range of the service has no free address, as a VM that is started anew takes a new one with its new MAC ' +
            'address, or the switch ports of AZL-N1 do not carry its VLAN (untagged). To move it back: *'
        { Assert-MoveGuestNow -Ctx (New-NetCtx) -Id 'O.4' } | Should -Throw -ExpectedMessage $why
        $said = 'APP-DB1 does not answer at 10.20.30.44 now. Started anew, it may get another address: waiting for it, for at most 1 minutes ...'
        @($global:HVLines | Where-Object { $_ -eq "INFO $said" }).Count | Should -Be 1
        Should -Invoke Wait-ForValue -Times 1 -Exactly
    }

    # Given the same VM with an address of its network that does not answer, and then one whose new address answers at
    # once; When task Verify looks for each; Then the first fails with the VLAN as the likely cause, as before, and the
    # second is named with its new address, with no line about a wait; So that the texts fit what the VM shows; As
    # measured by the error, the lines, and the note of the network that the record gets.
    It 'S-NETNEW-2: a VM with an address that does not answer keeps the VLAN as its cause, and one that answers at once waits for nothing' {
        Mock Wait-ForValue { '' }
        $script:Now = @(New-NetCard -Mac '00155D000099' -Ips '10.20.30.45')
        $why = '*Most likely the switch ports of AZL-N1 do not carry its VLAN (untagged)*'
        { Assert-MoveGuestNow -Ctx (New-NetCtx) -Id 'O.4' } | Should -Throw -ExpectedMessage $why
        Mock Get-PathLatency { if ($ComputerName -eq '10.20.30.45') { 0.5 } }
        $global:HVLines.Clear()
        $ctx = New-NetCtx
        Assert-MoveGuestNow -Ctx $ctx -Id 'O.4'
        $ctx.Net | Should -BeExactly 'answered'
        $ctx.Answer | Should -BeExactly '10.20.30.45'
        @($global:HVLines | Where-Object { $_ -like '*waiting for it*' }).Count | Should -Be 0
        @($global:HVLines | Where-Object { $_ -like 'INFO APP-DB1 answers a ping at 10.20.30.45 now (before the move: 10.20.30.44)*' }).Count | Should -Be 1
    }

    # Given a VM whose card had a dynamic MAC address and has another one since its move by copy started it anew; When
    # the command of the WARN line, which gives the card its old address back, looks for that card; Then it finds it, by
    # the id that a card keeps on every server; and a card that is known without an id is looked for by its address, as
    # before; So that the command does what the line says; As measured by the cards that the command itself finds.
    It 'S-NETNEW-3: the command that gives a card its old MAC address back finds the card after the move' {
        $ctx = New-NetCtx
        $line = @(Get-MoveVerifyWarnings -Row $ctx.Row -Plan $ctx.Plan -Way 'to the cluster')[0]
        $line | Should -Match "\| Set-VMNetworkAdapter -StaticMacAddress '00155D000001'$"
        $find = [regex]::Match($line, 'Where-Object (\{.+?\}) \|').Groups[1].Value
        $cards = @([pscustomobject]@{ Id = 'Microsoft:VM-1\CARD-1'; MacAddress = '00155D000099' }
            [pscustomobject]@{ Id = 'Microsoft:VM-1\CARD-2'; MacAddress = '00155D000098' })
        @($cards | Where-Object (& ([scriptblock]::Create($find)))).MacAddress | Should -Be '00155D000099'
        $bare = New-NetCtx -Before @(New-NetCard -Mac '00155D000001' -Id '')
        @(Get-MoveVerifyWarnings -Row $bare.Row -Plan $bare.Plan -Way 'to the cluster')[0] | Should -Match "\`$_\.MacAddress -eq '00155D000001' \}"
    }

    # Given a VM moved by copy whose card had a dynamic MAC address, and a person who gave it that address back as a
    # fixed one, as the WARN line says; When task Verify is chosen again; Then the comparison of the addresses passes;
    # and an address that was fixed before the move and is gone fails it, as before; and after a live move every address
    # must be the same; So that the advice of the wizard never makes its own check fail; As measured by the errors.
    It 'S-NETNEW-4: a card that got its old MAC address back as a fixed one passes the comparison, and a fixed one that is gone does not' {
        $script:Now = @(New-NetCard -Mac '00155D000001' -Dynamic $false)
        $ctx = New-NetCtx
        { Assert-MoveMacs -Ctx $ctx -Fqdn 'azl-n1.corp.example' -Before @($ctx.Row.cards) } | Should -Not -Throw
        $fixed = @((New-NetCard -Mac '00155D000001'), (New-NetCard -Mac '00155D000002' -Dynamic $false -Id 'Microsoft:VM-1\CARD-2'))
        $ctx = New-NetCtx -Before $fixed
        $why = 'the MAC addresses of APP-DB1 are 00155D000001 now; they were 00155D000002 before the move'
        { Assert-MoveMacs -Ctx $ctx -Fqdn 'azl-n1.corp.example' -Before $fixed } | Should -Throw $why
        $live = New-NetCtx -Method 'live' -Before @(New-NetCard -Mac '00155D000003')
        $why = 'the MAC addresses of APP-DB1 are 00155D000001 now; they were 00155D000003 before the move'
        { Assert-MoveMacs -Ctx $live -Fqdn 'azl-n1.corp.example' -Before @($live.Row.cards) } | Should -Throw $why
    }

    # Given a VM that was off at its move, with a dynamic MAC address; When task Verify prints its WARN lines; Then the
    # line says that the card gets another address when the VM is turned on, and nothing of a VM that runs; So that the
    # line fits the VM it speaks of; As measured by the text of the line.
    It 'S-NETNEW-5: the line about the MAC address of a VM that is off speaks of the time when it is turned on' {
        $ctx = New-NetCtx
        $ctx.Row.running = $false
        $said = "card 'Network Adapter' has the MAC 00155D000001, and gets another one from the range of AZL-N1 when APP-DB1 is turned on " +
            '(DHCP reservations and licences tied to the MAC break). To keep 00155D000001, with the VM off: Get-VM *'
        @(Get-MoveVerifyWarnings -Row $ctx.Row -Plan $ctx.Plan -Way 'to the cluster')[0] | Should -BeLike $said
    }
}
