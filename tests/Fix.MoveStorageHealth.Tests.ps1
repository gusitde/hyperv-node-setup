# The health of the cluster's storage that cannot be read: Get-ClusterStorageHealth keeps the first line of the error in its answer
# (key error), and phase 5 says it in the sentence that stops the move, instead of a reason of its own. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-ClusterStorageHealth keeps the first line of the error' {
    BeforeEach { Initialize-HVMoveTest }
    It 'a read that fails: known is false, error is the first line of the error' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].VDiskCimThrow = "The storage service does not answer`nsecond line"
        $h = Get-ClusterStorageHealth -Fqdn 'azl-n1.corp.example'
        $h.known | Should -BeFalse
        $h.error | Should -BeExactly 'The storage service does not answer'
    }
    It 'a read that works: known is true and error is empty' {
        $h = Get-ClusterStorageHealth -Fqdn 'azl-n1.corp.example'
        $h.known | Should -BeTrue
        $h.error | Should -BeExactly ''
    }
}

Describe 'Flow O: the health of the cluster''s storage that cannot be read' {
    BeforeEach { Initialize-HVOut; $script:Before = Get-HVOutRecordText }
    It 'the FAIL line names the first line of the error, and nothing is moved' {
        foreach ($n in @($global:HVWorld.Nodes.Keys)) { $global:HVWorld.Nodes[$n].VDiskCimThrow = "no storage answer`nmore" }
        Invoke-HVOutRun -Answers @('1', '1', 'y') | Should -Be 1
        Get-HVOutSaid "^FAIL the health of the cluster's storage could not be read on AZL-N1: no storage answer$" | Should -Be 1
        Get-HVOutSaid 'its storage gave no answer' | Should -Be 0
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
    }
}
