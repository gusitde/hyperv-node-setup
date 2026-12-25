# A VM that ran before its move by copy is started again until it runs (S-COPYUNDO-10 to -12, -14, -16 to -19; HyperVNode/Move/StartAgain.ps1), and it gets the
# time to shut down that the run says (S-COPYUNDO-13, -15). Hyper-V and the wait are
# stand-ins: the world says how many orders fail, and for how many looks the server does not answer. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    foreach ($name in 'HVAgain') { Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue }
    Restore-HVEnvironment
}

Describe 'A VM that ran is started again until it runs' {
    BeforeEach {
        Reset-HV; Install-HVMocks
        # At: the side whose VM is started; OtherState: the VM at the other end of the move, as it is by then
        function script:Set-Again {
            param([int]$Fails = 0, [int]$Dark = 0, [int]$StartedAt = 0, [string]$State = 'Off', [string]$At = 'from')
            $global:HVAgain = @{ State = $State; Fails = $Fails; Dark = $Dark; Orders = 0; Looks = 0; Sleeps = 0; StartedAt = $StartedAt; At = $At
                OtherState = 'Off' }
        }
        Set-Again
        Mock Start-Sleep { $global:HVAgain.Sleeps++ }
        Mock Get-MoveCopyVM {
            if ($Side -ne $global:HVAgain.At -and $global:HVAgain.NoOther) { return }
            if ($Side -ne $global:HVAgain.At) { return [pscustomobject]@{ Name = 'APP-VM-01'; State = $global:HVAgain.OtherState } }
            $global:HVAgain.Looks++
            if ($global:HVAgain.Looks -le $global:HVAgain.Dark) { throw 'The RPC server is unavailable.' }
            if ($global:HVAgain.StartedAt -and $global:HVAgain.Looks -ge $global:HVAgain.StartedAt) { $global:HVAgain.State = 'Running' }
            [pscustomobject]@{ Name = 'APP-VM-01'; State = $global:HVAgain.State; Heartbeat = 'OkApplicationsHealthy' }
        }
        Mock Start-VM {
            $global:HVAgain.Orders++
            if ($global:HVAgain.Orders -le $global:HVAgain.Fails) { throw 'The RPC server is unavailable.' }
            $global:HVAgain.State = 'Running'
        }
        $script:Plan = @{ Row = @{ name = 'APP-VM-01' } }
        $script:Stop = @{ Ran = $true; Beat = 'OkApplicationsHealthy'; Vm = [pscustomobject]@{ Name = 'APP-VM-01'; State = 'Off' } }
        $script:Back = { param($Cfg) Restore-MoveCopyVM -Plan $script:Plan -Stop $script:Stop -Said 'Nothing was moved' -Cfg $Cfg }
    }

    # Given a VM that ran, was shut down for its copy, and whose copy failed because the network broke; When the first three orders to start it fail, or
    # its server does not even answer; Then it is ordered again every minute until it runs, one line says so, and the end says that it was started; and
    # When somebody has started it meanwhile; Then no further order is given; So that a break of some minutes leaves no VM off; As measured by the
    # orders, the waits and the words.
    It 'S-COPYUNDO-10: a start that fails is ordered again until the VM runs where it was' {
        $global:HVAgain.Fails = 3
        & $script:Back @{} | Should -Be 'Nothing was moved, and APP-VM-01 was started again where it was.'
        "$($global:HVAgain.Orders) orders, $($global:HVAgain.Sleeps) waits, $($global:HVAgain.State)" | Should -Be '4 orders, 3 waits, Running'
        @(Get-HVLineMatch 'WARN APP-VM-01 is off and could not be started again yet: The RPC server is unavailable\. It is tried again every minute').Count |
            Should -Be 1
        Set-Again -Fails 9 -StartedAt 3
        & $script:Back @{} | Should -Be 'Nothing was moved, and APP-VM-01 was started again where it was.'
        $global:HVAgain.Orders | Should -Be 2 -Because 'the third look finds it running'
        Set-Again -Fails 9 -State 'Running'
        & $script:Back @{} | Should -Be 'Nothing was moved, and APP-VM-01 runs where it was.'
        $global:HVAgain.Orders | Should -Be 0
    }

    # Given a VM whose copy failed, on a server that does not say at this moment which VMs it has, but still takes an order; When the VM is started again;
    # Then the order names the VM as it was read before its shut-down, and no minute is lost; So that a list that cannot be read for a moment keeps no
    # VM off; As measured by the VM that the order names, the orders and the waits.
    It 'S-COPYUNDO-18: a VM that cannot be read now is started as the one that was shut down' {
        Set-Again -Dark 1
        Mock Start-VM {
            $global:HVAgain.Orders++
            if (-not $VM) { throw 'the order names no VM' }
            $global:HVAgain.State = 'Running'
        }
        & $script:Back @{} | Should -Be 'Nothing was moved, and APP-VM-01 was started again where it was.'
        "$($global:HVAgain.Orders) order, $($global:HVAgain.Sleeps) waits, $($global:HVAgain.State)" | Should -Be '1 order, 0 waits, Running'
    }

    # Given a VM whose copy failed, and that somebody has started where it was; When the wizard looks for it on all computers of the run before it starts
    # it; Then it is the VM itself that runs there and no second one: no order is given, and the line says that it runs; So that nobody is sent to look
    # for a second VM that is none; As measured by the orders and the words.
    It 'S-COPYUNDO-19: a VM that runs again at its own place is no second one' {
        $script:Plan.Row.id = '11111111-1111-4111-8111-111111111111'
        Mock Get-VM { [pscustomobject]@{ Name = 'APP-VM-01'; VMId = [guid]'11111111-1111-4111-8111-111111111111'; State = 'Running' } }
        Set-Again -State 'Running'
        & $script:Back @{ Places = @(@{ Name = 'this server'; Fqdn = '' }) } | Should -Be 'Nothing was moved, and APP-VM-01 runs where it was.'
        $global:HVAgain.Orders | Should -Be 0
    }

    # Given a start that goes on failing; When a person is at the window; Then after five orders the line names the VM and what Windows said, for the
    # person to start it; When the run says that nobody is there (StartTries); Then it goes on for as long as it was told, and a server that answers
    # again after hours gets its VM back; So that the wizard gives up only where somebody can take over; As measured by the orders and the words.
    It 'S-COPYUNDO-11: with a person at the window it ends after some minutes, without one it goes on for days' {
        $global:HVAgain.Fails = 100000
        & $script:Back @{} | Should -Be ('Nothing was moved. APP-VM-01 could NOT be started again where it was (The RPC server is unavailable): ' +
            'start it there.')
        $global:HVAgain.Orders | Should -Be 5
        Set-Again -Fails 300 -Dark 200
        & $script:Back @{ StartTries = 4320 } | Should -Be 'Nothing was moved, and APP-VM-01 was started again where it was.'
        "$($global:HVAgain.Orders) $($global:HVAgain.State)" | Should -Be '301 Running'
        @(Get-HVLineMatch 'WARN APP-VM-01 is still off after \d+ tries').Count | Should -Be 5
    }

    # Given a VM that was copied and registered at its new place; When the order to start it there fails twice; Then it is ordered again and runs, and
    # the move goes on; When it goes on failing; Then the move ends with what Windows said; So that the same holds for the new place; As measured by
    # the orders and the error.
    It 'S-COPYUNDO-12: the same holds for the start at the new place' {
        Set-Again -Fails 2 -At 'to'
        Start-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 10; PollSeconds = 1 } -Beat '' | Should -BeNullOrEmpty
        "$($global:HVAgain.Orders) $($global:HVAgain.State)" | Should -Be '3 Running'
        Set-Again -Fails 100000 -At 'to'
        { Start-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 10; PollSeconds = 1 } -Beat '' } | Should -Throw 'The RPC server is unavailable*'
        $global:HVAgain.Orders | Should -Be 5
    }

    # Given a VM that runs and is asked to shut down; When the run says how long that may take (StopMinutes); Then it is waited for that long; without it
    # for the minutes of the setting; and the error of a VM that is still not off names the time that it had; So that a server which installs its
    # updates on the way down is not given up in the middle; As measured by the minutes of the wait and the error.
    It 'S-COPYUNDO-13: a VM gets the time to shut down that the run says' {
        $global:HVAgain.State = 'Running'
        Mock Test-MoveCopyShutdown { $true }
        Mock Send-MoveCopyStop { '' }
        Mock Wait-MoveCopyState { $global:HVAgain.Minutes = $Cfg.GuestStopMinutes; $false }
        $cfg = @{ GuestStopMinutes = 10; PollSeconds = 1 }
        foreach ($want in 10, 360) {
            if ($want -ne 10) { $cfg.StopMinutes = $want }
            { Stop-MoveCopyVM -Plan $script:Plan -Cfg $cfg } | Should -Throw "APP-VM-01 is not off after $want minutes (it is Running)*"
            $global:HVAgain.Minutes | Should -Be $want
        }
    }

    # Given a start that fails for hours; When somebody brings the VM to work at the other end of its move meanwhile, or as a VM of its name on another
    # computer of the run, or When one with its id runs elsewhere before the first order; Then it is not ordered to start any more, and the line says
    # where one runs; and a VM of that name which ran there at its check does not count, nor does a computer that does not answer; So that two of one
    # VM never run; As measured by the orders and the words.
    It 'S-COPYUNDO-14: a VM that somebody brought to work elsewhere meanwhile is not started a second time' {
        $places = @(@{ Name = 'this server'; Fqdn = '' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' },
            @{ Name = 'AZN-01'; Fqdn = 'azn-01.corp.example' })
        $script:Plan.Row.id = '11111111-1111-4111-8111-111111111111'
        Mock Get-VM {
            if ("$ComputerName" -like 'azl-n2*') { throw 'The RPC server is unavailable.' }
            $name = @{ '' = 'OTHER'; 'azn-01.corp.example' = 'APP-VM-01' }["$ComputerName"]
            $on = "$ComputerName" -eq '' -or $global:HVAgain.Orders -ge $global:HVAgain.NewFrom
            $id = "$($global:HVAgain.SameId)"
            if (-not $id) { $id = "$([guid]::NewGuid())" }
            [pscustomobject]@{ Name = $name; VMId = [guid]$id; State = @('Off', 'Running')[[int]$on] }
        }
        Set-Again -Fails 100000
        $global:HVAgain.NewFrom = 4
        & $script:Back @{ StartTries = 4320; Places = $places } | Should -Be ('Nothing was moved. APP-VM-01 was NOT started again where it was: one ' +
            'runs on AZN-01 by now, and two must never run.')
        $global:HVAgain.Orders | Should -Be 4
        $script:Plan.Twins = @(Get-MoveNameTwins -Places $places -Id $script:Plan.Row.id -Name 'APP-VM-01')
        $script:Plan.Twins | Should -Be @('AZN-01') -Because 'another VM of that name runs there now'
        Set-Again -Fails 6
        $global:HVAgain.NewFrom = 0
        & $script:Back @{ StartTries = 4320; Places = $places } | Should -Be 'Nothing was moved, and APP-VM-01 was started again where it was.'
        Set-Again
        $global:HVAgain.NewFrom = 0; $global:HVAgain.SameId = $script:Plan.Row.id
        & $script:Back @{ StartTries = 4320; Places = @($places[2]) } | Should -Match 'was NOT started again where it was: one runs on AZN-01 by now'
        $global:HVAgain.Orders | Should -Be 0 -Because 'it is looked for before the first order too'
        Set-Again -Fails 100000 -At 'to'
        Mock Start-Sleep { if ($global:HVAgain.Orders -eq 2) { $global:HVAgain.OtherState = 'Running' } }
        { Start-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 1; PollSeconds = 1; StartTries = 4320 } -Beat '' } |
            Should -Throw 'one runs on the other server of its move by now, and two must never run*'
    }

    # Given a VM that was ordered to shut down; When some reads of its state fail while it goes down; Then it is waited for all the same; When none can be
    # read to the end; Then it is started again, for it can be off by then; and When the order itself came back with an error in a run without a person;
    # Then it is waited for too, and with a person at the window the move ends at once; So that one bad answer among thousands leaves no VM off; As
    # measured by the end of the wait, the orders and the errors.
    It 'S-COPYUNDO-15: a read that fails while a VM shuts down is no end, and an order that failed is waited for when nobody is there' {
        Mock Test-MoveCopyShutdown { $true }
        Mock Send-MoveCopyStop { $global:HVAgain.Sent++; "$($global:HVAgain.Says)" }
        Set-Again -State 'Running'
        $global:HVAgain.Sent = 0
        Mock Start-Sleep { $global:HVAgain.Sleeps++; if ($global:HVAgain.Sleeps -eq 3) { $global:HVAgain.State = 'Off' } }
        Mock Get-MoveCopyVM {
            $global:HVAgain.Looks++
            if ($global:HVAgain.Sent -and ($global:HVAgain.Sleeps -eq 1 -or $global:HVAgain.Blind)) { throw 'The RPC server is unavailable.' }
            [pscustomobject]@{ Name = 'APP-VM-01'; State = $global:HVAgain.State; Heartbeat = 'Ok' }
        }
        (Stop-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 1; PollSeconds = 1 }).Ran | Should -BeTrue
        Set-Again -State 'Running'
        $global:HVAgain.Sent = 0; $global:HVAgain.Says = ' Hyper-V said: a device did not answer.'
        { Stop-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 1; PollSeconds = 1 } } |
            Should -Throw 'APP-VM-01 could not be shut down. Hyper-V said:*'
        Set-Again -State 'Running'
        $global:HVAgain.Sent = 0; $global:HVAgain.Says = ' Hyper-V said: a device did not answer.'
        (Stop-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 1; PollSeconds = 1; NoQuestion = $true }).Ran | Should -BeTrue
        Set-Again -State 'Running'
        $global:HVAgain.Sent = 0; $global:HVAgain.Blind = $true
        { Stop-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 0; PollSeconds = 1 } } |
            Should -Throw 'whether APP-VM-01 went off could not be read for 0 minutes*APP-VM-01 was started again where it was.'
        $global:HVAgain.Orders | Should -Be 1
    }

    # Given a copy that failed; When the new server falls silent while its files are cleaned; Then the VM is started again all the same, first of all, and
    # the words name what could not be cleaned; So that no VM stays off because the other server is in trouble; As measured by the order and the words.
    It 'S-COPYUNDO-16: the VM is started again before the new place is cleaned, whatever the cleaning says' {
        $script:Did = @()
        $global:HVAgain.NoOther = $true
        Mock Get-VM { }
        Mock Clear-MoveCopyPlanned { $script:Did += "clean after $($global:HVAgain.Orders) start"; '' }
        Mock Remove-MoveCopies { throw 'The network path was not found.' }
        $list = @(@{ To = '\\azn-01\C$\x\APP-VM-01.vhdx'; Made = $true })
        $said = Undo-MoveCopy -Plan $script:Plan -Cfg @{} -Stop $script:Stop -List $list
        $script:Did | Should -Be @('clean after 1 start')
        $said | Should -Match 'these copies could not be removed: \S+APP-VM-01\.vhdx, and APP-VM-01 was started again where it was\.'
        $said | Should -Match 'The new place could not be cleaned to the end \(The network path was not found\)\.'
        Set-Again -Fails 3
        $global:HVAgain.NoOther = $true
        $script:Did = @()
        $null = Undo-MoveCopy -Plan $script:Plan -Cfg @{} -Stop $script:Stop -List $list
        $script:Did | Should -Be @('clean after 1 start') -Because 'the further orders can take days, and the files can be somebody''s by then'
        "$($global:HVAgain.Orders) $($global:HVAgain.State)" | Should -Be '4 Running'
        foreach ($case in @{ Vm = @(); Other = $true }, @{ Vm = @([pscustomobject]@{ Name = 'APP-VM-01'; State = 'Off' }); Other = $false }) {
            Set-Again
            $script:Did = @()
            $global:HVAgain.NoOther = (-not $case.Other)
            $global:HVAgain.Vms = $case.Vm
            Mock Get-VM { $global:HVAgain.Vms }
            $said = Undo-MoveCopy -Plan $script:Plan -Cfg @{} -Stop $script:Stop -List $list
            $script:Did.Count | Should -Be 0 -Because "a VM of its id or its name is there by now, and it can stand on these files: $said"
        }
    }

    # Given an import that was done although its answer was lost; When somebody has started that copy meanwhile; Then the old VM is not started, and the
    # words say that the one which runs is the VM now; and When it is off there; Then they say that it is never to be started there, as before; So
    # that nobody is told to take the running VM away; As measured by the words and the orders.
    It 'S-COPYUNDO-17: a copy that somebody brought to work is the VM, and nobody is told to take it away' {
        foreach ($state in 'Running', 'Off') {
            Set-Again
            $global:HVAgain.OtherState = $state
            $said = Undo-MoveCopy -Plan $script:Plan -Cfg @{} -Stop $script:Stop -List @() -Importing
            $runs = ($state -eq 'Running')
            ($said -match 'runs, and it is the VM now, with the newest data: .* Never start the one on .* Take that one off once') | Should -Be $runs
            ($said -match 'Never start it there\. Before the next try: ') | Should -Be (-not $runs)
            $global:HVAgain.Orders | Should -Be ([int](-not $runs)) -Because $said
        }
    }
}
