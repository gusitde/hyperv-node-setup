# The automatic start action after a move (Phases/MoveStart.ps1): the proof of the path puts back what step T.1 read, and
# says what it is now; in flow I only a VM that had a cluster role at I.1 is told that the cluster started it, and it is asked
# whether it shall start by itself (default no); a VM without a role keeps what it has, and the line says what that is.
# Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The start action of a VM after a move' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Clear-HVRun
        Mock Set-VM { }
        $script:Id = '0f1e2d3c-4b5a-4968-8776-655443322110'
    }

    # S-START-1 What a move did to the start action is put back or asked, never left in silence or blamed on the cluster.
    #   Given   the test VM back from the node with the start action Nothing and no delay, while step T.1 read StartIfRunning with
    #           30 s; a VM that came from the cluster with a role and the start action Nothing; and one that had no role,
    #   When    step T.7 puts the start action back, and step I.5 and the end of each VM's run in flow I write their lines,
    #   Then    Set-VM puts back StartIfRunning with 30 s and one line says what it is now; the VM with a role gets the WARN that
    #           the cluster started it and the question with its default no (Enter changes nothing, y sets StartIfRunning and
    #           reads it back); the VM without a role gets one INFO line with what it keeps, and no question,
    #   So that a VM starts after a restart of its server as it did before, or the person decided otherwise,
    #   As measured by the calls of Set-VM, the lines written and the questions asked.
    It 'S-START-1: the proof puts the start action back; flow I asks only for a VM the cluster cared for' {
        $vm = [pscustomobject]@{ Name = 'VM01'; AutomaticStartAction = 'Nothing'; AutomaticStartDelay = 0 }
        Mock Get-MoveVM { [pscustomobject]@{ Name = 'VM01'; AutomaticStartAction = 'StartIfRunning'; AutomaticStartDelay = 30 } }
        Restore-MoveTestStart -Ctx @{ Id = $script:Id; Trip = @{ startAction = 'StartIfRunning'; startDelay = '30' } } -Vm $vm
        Should -Invoke Set-VM -Times 1 -Exactly -ParameterFilter { "$AutomaticStartAction" -eq 'StartIfRunning' -and $AutomaticStartDelay -eq 30 }
        $line = '^INFO The test VM has the automatic start action StartIfRunning with a start delay of 30 s again, as step T\.1 read it ' +
            '\(after its way to the node and back it had the automatic start action Nothing with a start delay of 0 s\)\.$'
        @(Get-HVLineMatch $line).Count | Should -Be 1

        $role = @{ Id = $script:Id; Name = 'APP-ROLE01'; Group = @{ Name = 'APP-ROLE01' }; Row = @{ startAction = 'Nothing' }; StateBefore = 'Running' }
        Write-MoveStartLine -Ctx $role
        $warn = '^WARN APP-ROLE01 does not start by itself when this server restarts\. The cluster started it before\. You are asked after this step\.$'
        @(Get-HVLineMatch $warn).Count | Should -Be 1
        Set-HVAnswers @('')
        Request-MoveStartAction -Ctx $role
        @(Get-HVConsoleMatch 'Shall APP-ROLE01 start by itself when this server restarts\?').Count | Should -Be 1
        Should -Invoke Set-VM -Times 1 -Exactly -Because 'Enter keeps the start action: only the put back of the proof called Set-VM'
        Set-HVAnswers @('y')
        Request-MoveStartAction -Ctx $role
        Should -Invoke Set-VM -Times 2 -Exactly
        @(Get-HVLineMatch '^OK checked: APP-ROLE01 has the automatic start action StartIfRunning \(it starts by itself when this server').Count |
            Should -Be 1

        $plain = @{ Id = $script:Id; Name = 'APP-PLAIN01'; Group = $null; Row = @{ startAction = 'Nothing' } }
        Write-MoveStartLine -Ctx $plain
        $keeps = '^INFO APP-PLAIN01 keeps the automatic start action Nothing \(it does not start by itself when this server restarts\)\.$'
        @(Get-HVLineMatch $keeps).Count | Should -Be 1
        @(Get-HVLineMatch 'APP-PLAIN01 .*The cluster started it').Count | Should -Be 0
        $plain.StartAsk | Should -Not -BeTrue
    }
}
