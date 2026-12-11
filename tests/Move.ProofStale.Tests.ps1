# The proof of the path names the test VM that made the trip (its id), and phase 5's STATE says when the test VM on this
# server now is another one (Move/RecordUse.ps1, Move/Record.ps1, Phases/MoveState.ps1). Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A proof of the path and a test VM made again' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVProofOld = '3c1d2e4f-0a1b-4c2d-8e3f-405162738495'
        $global:HVProofNew = '9f8e7d6c-5b4a-4392-8170-6f5e4d3c2b1a'
        Mock Get-MoveTestTrip { $null }
        Mock Get-MoveNames { @([pscustomobject]@{ id = $global:HVProofNew; name = 'VM01'; state = 'Off'; macs = @() }) }
    }

    # S-PROOF-1 A proof made with a test VM that was made again since is named as an earlier one.
    #   Given   the record proves the path for cluster clu01 with node1, made by the test VM with one id, and the test VM VM01
    #           on this server now has another id (it was made again in phase 1),
    #   When    phase 5 shows its STATE,
    #   Then    one WARN says that the proof is of an earlier test VM, names both ids, and says to run "Prove the path" again;
    #           the run goes on (no stop); the same id, or a proof from an older record without an id, gives no WARN,
    #   So that nobody relies on a proof of a test VM that no longer exists,
    #   As measured by the WARN line, the id kept by Set-MoveProof and read back by ConvertTo-MoveProof, and no WARN in the
    #           two other cases.
    It 'S-PROOF-1: a proof of an earlier test VM gives a WARN that says to prove the path again' {
        $record = @{ Proof = $null }
        Set-MoveProof -Record $record -Cluster 'clu01' -Node 'node1' -Method 'copy' -VmId $global:HVProofOld
        (ConvertTo-MoveProof -Proof $record.Proof).vmId | Should -Be $global:HVProofOld
        $run = @{ Record = $record; Cluster = 'clu01'; Cfg = @{ VMName = 'VM01' }; Nodes = @() }
        Write-MoveVMsState -Run $run
        $warn = '^WARN The proof of the path \(with node1 on .+\) is of an earlier test VM \(id {0}\): the test VM VM01 on this server ' +
            'has the id {1} now, it was made again\. Run ''Prove the path'' again before you rely on the proof\.$'
        (Get-HVLineMatch ($warn -f $global:HVProofOld, $global:HVProofNew)).Count | Should -Be 1
        (Get-HVLineMatch '^INFO The test VM VM01 is on this server\.$').Count | Should -Be 1

        Clear-HVRun
        $record.Proof.vmId = $global:HVProofNew
        Write-MoveVMsState -Run $run
        (Get-HVLineMatch '^WARN ').Count | Should -Be 0 -Because 'the proof is of this test VM'
        $record.Proof.vmId = (ConvertTo-MoveProof -Proof @{ cluster = 'clu01'; node = 'node1'; at = '' }).vmId
        $record.Proof.vmId | Should -Be ''
        Write-MoveVMsState -Run $run
        (Get-HVLineMatch '^WARN ').Count | Should -Be 0 -Because 'an older record names no test VM'
    }
}
