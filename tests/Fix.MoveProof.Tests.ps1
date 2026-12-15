# Phase 5, flow T (the path proof), the way back waits until Hyper-V shows the test VM as not
# clustered, as step I.3 does; the record says 'moved' only after a check has seen the test VM where the move was to take it; the
# verify (T.7) runs, and writes a proof, only for a trip that really went to the node and back in this run. Each test starts from the
# case that went wrong once and shows the fault gone. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the way back of the test VM waits until Hyper-V shows it as not clustered' {
    BeforeEach {
        Initialize-HVMoveTest
        Install-HVOldProof
        $global:HVWorld.UnclusterPolls = 10
        Install-HVFixCompareSeen
    }
    It 'the Compare-VM of T.6 sees the test VM as not clustered, and the waits of 5 seconds came before it' {
        $null = Start-HVMovePhase -Choice 1 -Answers @('1', '1')
        $back = @($global:HVFixSeen | Where-Object { $_.To -eq 'host' -and -not $_.Role })
        $back.Count | Should -BeGreaterThan 0
        $back[0].Clustered | Should -BeFalse
        $back[0].Sleeps | Should -BeGreaterThan 0
        $said = '^INFO Hyper-V on AZL-N1 still shows the test VM as clustered: the way back waits until it does not \(at most 120 seconds\)\.$'
        (Get-HVLineMatch $said).Count | Should -Be 1
    }
    It 'a Hyper-V that refuses a VM it still shows as clustered does not fail the proof: the test VM is back and the proof is written' {
        $global:HVFixRefuseClustered = $true
        Start-HVMovePhase -Choice 1 -Answers @('1', '1') | Should -Be 0
        Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01' | Should -Not -BeNullOrEmpty
        Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1.corp.example' -Name 'VM01' | Should -BeNullOrEmpty
        (Read-HVMoveRecord).proof.node | Should -Be 'AZL-N1'
        @(Get-HVLineMatch 'still on AZL-N1').Count | Should -Be 0
    }
}

Describe 'a Move-VM of the way back that ends without an error but does not move the test VM' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVFixMoves = 0
        # The first Move-VM (T.2) and the third (the way back of the next run) are the world's; the second (T.6) moves nothing.
        Mock Move-VM { } -ParameterFilter { $global:HVFixMoves = [int]$global:HVFixMoves + 1; $global:HVFixMoves -eq 2 }
        $script:One = Invoke-HVProof
        $script:Rec1 = Get-HVProofRecord
        $script:Carried1 = @(Get-MoveCarriedNodes -Record (Read-MoveRecord))
        $script:Two = Invoke-HVProof -Answers @('1', 'y', 'y')
    }
    It 'run 1 fails at T.6 with 3, the test VM is on the node, and the run says to choose Prove the path again' {
        $script:One.Exit | Should -Be 3
        ($script:One.Text -join "`n") | Should -Match "choose 'Prove the path' again to bring it back"
    }
    It 'run 1 writes the way back as not moved, with what the check read, never as moved' {
        $back = @($script:Rec1.moves | Where-Object { $_.way -eq 'test back' })
        $back.Count | Should -Be 1
        $back[0].result | Should -BeLike 'not moved: VM01 is not on this server*on AZL-N1*'
        $script:Carried1 | Should -Not -Contain 'AZL-N1'
    }
    It 'run 2 finds the open trip, brings the test VM back from the node and writes the proof' {
        ($script:Two.Text -join "`n") | Should -Match 'Prove the path: bring the test VM back'
        ($script:Two.Text -join "`n") | Should -Not -Match 'There is no VM named VM01 on this server'
        $script:Two.Exit | Should -Be 0
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N1'
    }
}

Describe 'a Move-VM of T.2 that ends without an error but does not move the test VM' {
    It 'T.2 fails and its trip says not moved with what the check read; the next proof starts fresh and ends with the proof' {
        Initialize-HVProofTest
        $global:HVFixMoves = 0
        Mock Move-VM { } -ParameterFilter { $global:HVFixMoves = [int]$global:HVFixMoves + 1; $global:HVFixMoves -eq 1 }
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $trip = @((Get-HVProofRecord).moves)[0]
        $trip.way | Should -Be 'test to the cluster'
        $trip.result | Should -BeLike 'not moved: VM01 is not on AZL-N1*on this server*'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        (Invoke-HVProof).Exit | Should -Be 0
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N1'
    }
}

Describe 'the verify of the proof runs only for a trip that went to the node and back' {
    BeforeEach {
        Initialize-HVProofTest
        # The node is paused once T.1 has asked Hyper-V: T.2 to T.6 are left out by their Ready.
        Mock Get-ClusterNode {
            Add-HVMoveCall 'Get-ClusterNode' @{ Cluster = $Cluster; Name = "$Name" }
            if (@(Get-HVMoveCalls 'Compare-VM').Count -ge 1) { $global:HVWorld.NodeNow['AZL-N1'] = @{ State = 'Paused' } }
            Get-HVMoveClusterNodes -Name $Name
        }
    }
    It 'with a card: T.7 is left out with the reason and no MAC sentence, no proof, nothing changed, exit 1' {
        $r = Invoke-HVProof
        $r.Calls | Should -BeNullOrEmpty
        $text = $r.Text -join "`n"
        $text | Should -Match 'T\.2 To the node: not done, AZL-N1 is Paused now'
        $text | Should -Match 'T\.7 Verify: not done, AZL-N1 is Paused now; the test VM did not go to the node and back in this run, and no proof'
        $text | Should -Not -Match 'the MAC addresses of the test VM are'
        $text | Should -Not -Match 'Step T\.7 Verify failed'
        @(@(Get-HVProofRecord) | Where-Object { $_ -and $_.proof }).Count | Should -Be 0
        $r.Exit | Should -Be 1
    }
    It 'without a card: still no proof is written, and the exit is 1, not 0' {
        $vm = @($global:HVWorld.HostVMs | Where-Object { "$($_.Name)" -eq 'VM01' })[0]
        $vm.TestNics = @()
        $r = Invoke-HVProof
        ($r.Text -join "`n") | Should -Not -Match 'the path is proven both ways'
        @(@(Get-HVProofRecord) | Where-Object { $_ -and $_.proof }).Count | Should -Be 0
        $r.Exit | Should -Be 1
    }
}

Describe 'the verify of a proof that did not end, when the way back is left out' {
    It 'T.7 is left out, not failed with a sentence about where the test VM is; exit 1; no proof' {
        Initialize-HVProofTest
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'n')
        $global:HVWorld.NodeNow = @{ 'azl-n1.corp.example' = @{ State = 'Up'; Drain = 'InProgress' } }
        $r = Invoke-HVProof -Answers @('1', 'y', 'y', 'y')
        $r.Calls.Count | Should -Be 0
        (Get-HVLineMatch '^INFO T\.6 Back to this server: not done, AZL-N1 is being drained now\.').Count | Should -Be 1
        $r.Exit | Should -Be 1
        (Get-HVLineMatch '^INFO T\.7 Verify: not done, ').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL Step T\.7 ').Count | Should -Be 0
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
    }
}

Describe 'T.7 as one step, with the reads mocked' {
    BeforeEach {
        $script:Lines = New-Object System.Collections.ArrayList
        Mock Write-Line { $null = $script:Lines.Add("$Status $Text") }
        Mock Test-CanAsk { $true }
        Mock Save-MoveRecord { $true }
        Mock Write-StepHead { }
        Mock Write-FlowSummary { }
        Mock Invoke-MoveCheck { $Ctx.Row = [pscustomobject]@{ state = 'Running'; cards = @() }; $Ctx.StateBefore = 'Running' }
        Mock Get-ClusterNodeNow { 'AZL-N1 is being drained now' }
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @() } }
        Mock Get-MoveVM { [pscustomobject]@{ VMId = $global:HVFixId; Name = 'VM01'; State = 'Running' } }
    }
    It 'a test VM <Case>: T.2 and T.7 are left out, no proof, no failed step' -ForEach @(
        @{ Case = 'without a card'; Cards = @() }, @{ Case = 'with a card'; Cards = @(@{ Name = 'nic'; Mac = '00155D000001'; Switch = 'S1' }) }) {
        Mock Get-MoveCards { $Cards }
        $run = New-HVFixRun
        $ctx = New-MoveTestCtx -Run $run -Vm ([pscustomobject]@{ VMId = $global:HVFixId; Name = 'VM01'; State = 'Running' }) -Node $global:HVFixN1
        $flow = Invoke-FlowSteps -Title 't' -Steps (Get-MoveTestSteps -Ctx $ctx -Resume $false) -Ctx $ctx
        ($flow.Rows | Where-Object Id -eq 'T.2').Result | Should -Be 'SKIP'
        ($flow.Rows | Where-Object Id -eq 'T.7').Result | Should -Be 'SKIP'
        $run.Record.Proof | Should -BeNullOrEmpty
        @($flow.Rows | Where-Object Result -eq 'FAIL').Count | Should -Be 0
    }
}
