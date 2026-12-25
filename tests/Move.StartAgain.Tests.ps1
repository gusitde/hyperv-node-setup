# A VM that ran before its move by copy is started again until it runs (S-COPYUNDO-10 to -12; HyperVNode/Move/StartAgain.ps1), and it gets the time
# to shut down that the run says (S-COPYUNDO-13). Hyper-V and the wait are
# stand-ins: the world says how many orders fail, and for how many looks the server does not answer. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    foreach ($name in 'HVAgain') { Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue }
    Restore-HVEnvironment
}

Describe 'A VM that ran is started again until it runs' {
    BeforeEach {
        Reset-HV; Install-HVMocks
        $global:HVAgain = @{ State = 'Off'; Fails = 0; Dark = 0; Orders = 0; Looks = 0; Sleeps = 0; StartedAt = 0 }
        Mock Start-Sleep { $global:HVAgain.Sleeps++ }
        Mock Get-MoveCopyVM {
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
        $global:HVAgain = @{ State = 'Off'; Fails = 9; Dark = 0; Orders = 0; Looks = 0; Sleeps = 0; StartedAt = 3 }
        & $script:Back @{} | Should -Be 'Nothing was moved, and APP-VM-01 was started again where it was.'
        $global:HVAgain.Orders | Should -Be 2 -Because 'the third look finds it running'
        $global:HVAgain = @{ State = 'Running'; Fails = 9; Dark = 0; Orders = 0; Looks = 0; Sleeps = 0; StartedAt = 0 }
        & $script:Back @{} | Should -Be 'Nothing was moved, and APP-VM-01 runs where it was.'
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
        $global:HVAgain = @{ State = 'Off'; Fails = 300; Dark = 200; Orders = 0; Looks = 0; Sleeps = 0; StartedAt = 0 }
        & $script:Back @{ StartTries = 4320 } | Should -Be 'Nothing was moved, and APP-VM-01 was started again where it was.'
        "$($global:HVAgain.Orders) $($global:HVAgain.State)" | Should -Be '301 Running'
        @(Get-HVLineMatch 'WARN APP-VM-01 is still off after \d+ tries').Count | Should -Be 5
    }

    # Given a VM that was copied and registered at its new place; When the order to start it there fails twice; Then it is ordered again and runs, and
    # the move goes on; When it goes on failing; Then the move ends with what Windows said; So that the same holds for the new place; As measured by
    # the orders and the error.
    It 'S-COPYUNDO-12: the same holds for the start at the new place' {
        $global:HVAgain.Fails = 2
        Start-MoveCopyVM -Plan $script:Plan -Cfg @{ GuestStopMinutes = 10; PollSeconds = 1 } -Beat '' | Should -BeNullOrEmpty
        "$($global:HVAgain.Orders) $($global:HVAgain.State)" | Should -Be '3 Running'
        $global:HVAgain = @{ State = 'Off'; Fails = 100000; Dark = 0; Orders = 0; Looks = 0; Sleeps = 0; StartedAt = 0 }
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
}
