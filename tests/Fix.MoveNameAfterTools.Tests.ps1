# On the first run of phase 5 the cluster commands are not on the server yet. The gates pick the name that the cluster commands are
# sent to while none of them is here: nothing can answer, so the cluster's own name is kept. Seen on a real Azure Local cluster:
# after step C.1 had installed the commands, every command of that run failed with "the name used to access the cluster is not
# currently available", until phase 5 was chosen again. After the install the name is picked again. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Refusal = 'The name used to access to the cluster is not currently available. To connect now try using a cluster node name ' +
        'or any other name published by the cluster.'
}
AfterAll {
    Restore-HVEnvironment
    # The stand-in of Get-Cluster must not stay for the test files that run after this one.
    Remove-Item -Path function:\Get-Cluster -ErrorAction SilentlyContinue
    $global:HVAnswersUnder = $null
    $global:HVRefusal = $null
}

Describe 'The name for the cluster commands after step C.1 installed them' {
    BeforeEach {
        Initialize-HVP5 -Proof 'proven'
        $global:HVWorld.ClusterTools = $false
        $global:HVAnswersUnder = 'azl-n*'
        $global:HVRefusal = $script:Refusal
        # Get-Cluster as that cluster answered: no such command before the install, then only under the names in HVAnswersUnder.
        function global:Get-Cluster {
            param([string]$Name)
            if ($global:HVWorld.ClusterTools -eq $false) { throw "The term 'Get-Cluster' is not recognized as the name of a cmdlet." }
            if ($Name -like $global:HVAnswersUnder) { return [pscustomobject]@{ Name = 'AZL-OLD' } }
            throw $global:HVRefusal
        }
        $script:Run = New-MoveRun -Cfg (New-HVP5Cfg)
        $script:Said = '^INFO The cluster''s management does not answer under azl-old\.corp\.example; its commands go to its node ' +
            'azl-n1\.corp\.example\.$'
    }

    It 'the gates keep the cluster''s own name while no cluster command is on this server' {
        Test-MovePhaseGates -Run $script:Run | Should -BeNullOrEmpty
        $script:Run.ClusterAddress | Should -Be 'azl-old.corp.example'
        (Get-HVLineMatch $script:Said).Count | Should -Be 0
    }
    It 'after the install the commands go to the first node that answers, and one INFO line says so' {
        $null = Test-MovePhaseGates -Run $script:Run
        Set-HVAnswers @('y')
        Invoke-ClusterToolsFlow -Run $script:Run | Should -BeNullOrEmpty
        $global:HVWorld.ClusterTools | Should -BeTrue
        $script:Run.ClusterAddress | Should -Be 'azl-n1.corp.example'
        (Get-HVLineMatch $script:Said).Count | Should -Be 1
    }
    It 'a cluster that answers under its own name keeps that name after the install, with no INFO line' {
        $global:HVAnswersUnder = 'azl-old.corp.example'
        $null = Test-MovePhaseGates -Run $script:Run
        Set-HVAnswers @('y')
        Invoke-ClusterToolsFlow -Run $script:Run | Should -BeNullOrEmpty
        $script:Run.ClusterAddress | Should -Be 'azl-old.corp.example'
        (Get-HVLineMatch '^INFO The cluster''s management does not answer').Count | Should -Be 0
    }
    It 'a no installs nothing and leaves the name as the gates picked it' {
        $null = Test-MovePhaseGates -Run $script:Run
        Set-HVAnswers @('n')
        Invoke-ClusterToolsFlow -Run $script:Run | Should -Be 2
        $global:HVWorld.ClusterTools | Should -BeFalse
        $script:Run.ClusterAddress | Should -Be 'azl-old.corp.example'
    }
    It 'with the commands on the server from the start, the gates pick the node and the flow of C.1 changes nothing' {
        $global:HVWorld.ClusterTools = $true
        Test-MovePhaseGates -Run $script:Run | Should -BeNullOrEmpty
        $script:Run.ClusterAddress | Should -Be 'azl-n1.corp.example'
        Invoke-ClusterToolsFlow -Run $script:Run | Should -BeNullOrEmpty
        $script:Run.ClusterAddress | Should -Be 'azl-n1.corp.example'
        (Get-HVLineMatch $script:Said).Count | Should -Be 1
    }
}
