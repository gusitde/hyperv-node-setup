# Step 16 of chapter 2 for real, part 3 (S-ACROSS-15 to S-ACROSS-18): what the first real run of the step showed on
# two Azure Local systems. A cluster whose own name refuses Kerberos is read through one of its nodes; task 16.4 is
# left out when no VM can move; a domain controller is said in the list. The stand-ins: Helpers/Extra.Across.ps1.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    function script:Get-AcrossWhere { param([string]$Name) return "$(@($global:HVAcross.Rows | Where-Object { $_.name -eq $Name })[0].computer)" }
    function script:Get-AcrossPage { return [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html')) }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: what the first real run showed' {
    BeforeEach { Reset-Across }

    # Given AZL-OLD is chosen from the clusters of the directory and its own name refuses Kerberos (0x80090322), and
    # where its name lies in the directory lie PRINTER-01 (no cluster node) and AZL-N2 (a node of AZL-OLD); When the
    # scan runs; Then AZL-OLD is read through AZL-N2 with no question, and the VM moves as it does when the name
    # answers; So that a cluster whose network name refuses Kerberos is read with no typed node; As measured by the
    # lines of the read, the questions asked, where the VM is, and the names that the cluster was asked under.
    It 'S-ACROSS-15: a cluster of the list whose name refuses Kerberos is read through a node found in the directory' {
        $global:HVAcross.Refuse = @('AZL-OLD')
        $global:HVAcross.Place = 'OU=Clusters,DC=corp,DC=example'
        $global:HVAcross.Guesses = @('PRINTER-01', 'AZL-N2')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-AcrossText
        $run.Exit | Should -Be 0 -Because $text
        $text | Should -Match "INFO AZL-OLD does not answer under its own name \('AZL-OLD' could not be asked with Kerberos \(0x80090322\)\.\)"
        $text | Should -Match 'INFO AZL-OLD is read through its node AZL-N2\.'
        Get-AcrossAsked | Should -Not -Match 'The name of one node of AZL-OLD'
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
        Should -Invoke Find-Cluster -Times 1 -Exactly -ParameterFilter { $Name -eq 'AZL-N2' }
        Should -Invoke Find-Cluster -Times 1 -Exactly -ParameterFilter { $Name -eq 'PRINTER-01' }
    }

    # Given a typed name AZL-OLD that refuses Kerberos (no place in the directory); When the node question is answered
    # with azl-n1; Then AZL-OLD is read through azl-n1 and the VM moves; and when it is answered with AZN-01, a node
    # of AZL-NEW, the scan fails with that sentence and nothing is moved; and the way out for whoever chose the wrong
    # cluster stands over the question; So that a node is never taken for a cluster it does not belong to, and nobody
    # is held at a question; As measured by the question, the lines, the row of task 16.2, and the changes.
    It 'S-ACROSS-16: a typed cluster whose name refuses is read through a typed node, and only a node of that cluster counts' {
        $global:HVAcross.Refuse = @('AZL-OLD')
        $run = Invoke-AcrossRun -Answers 'azl-n1', 'y', 'y', 'y', 'y', 'y'
        $run.Exit | Should -Be 0 -Because (Get-AcrossText)
        Get-AcrossAsked | Should -Match ('Was AZL-OLD chosen by mistake\? Then press Enter until the scan ends: r starts it again, with the question ' +
            'for the cluster\..*The name of one node of AZL-OLD')
        Get-AcrossText | Should -Match 'INFO AZL-OLD is read through its node azl-n1\.'
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
        Reset-Across
        $global:HVAcross.Refuse = @('AZL-OLD')
        $run = Invoke-AcrossRun -Answers 'AZN-01'
        (Get-AcrossRow $run '16.2').Result | Should -BeExactly 'FAIL'
        (Get-AcrossRow $run '16.2').Detail | Should -Match 'AZN-01 is a node of the cluster AZL-NEW, not of AZL-OLD: nothing more was read'
        @($global:HVAcross.Calls).Count | Should -Be 0
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZL-N1'
    }

    # Given no VM of AZL-OLD can move to the place as it is (each runs a configuration version that AZL-NEW does not);
    # When the step runs; Then task 16.4 is left out with that reason, and the question to mark VMs is never asked;
    # So that nobody is asked to mark from an empty list; As measured by the row of task 16.4, the questions asked,
    # and the changes (none).
    It 'S-ACROSS-17: when no VM can move, task 16.4 is left out and asks nothing' {
        foreach ($row in $global:HVAcross.Rows) { $row.version = '13.0' }
        $run = Invoke-AcrossRun -Answers 'y'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'SKIP'
        (Get-AcrossRow $run '16.4').Detail | Should -Match '^no VM can move to the place that task 16\.2 read as it is'
        Get-AcrossAsked | Should -Not -Match 'Mark the VMs that move to the other cluster'
        @($global:HVAcross.Calls).Count | Should -Be 0
    }

    # Given the directory names APP-VM-01 a domain controller; When the scan runs; Then its list warning and its line on
    # the report carry that sentence, the report asks that it move alone and last, and it still moves with the same answers; and when
    # the directory cannot be read, a WARN line says that no VM is told as a domain controller; So that a domain
    # controller is never moved in a crowd unawares; As measured by the line, the report, where the VM is, and the WARN.
    It 'S-ACROSS-18: a VM that the directory names a domain controller is marked with a warning; an unread directory is said' {
        $global:HVAcross.Controllers = @('dc-01.corp.example', 'app-vm-01.corp.example')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-AcrossText
        $run.Exit | Should -Be 0 -Because $text
        $text | Should -Match 'INFO APP-VM-01 on AZL-N1: the directory names it a domain controller: move it alone, after the other VMs'
        $text | Should -Not -Match 'APP-VM-02 on AZL-N2: the directory names it'
        $page = Get-AcrossPage
        $page | Should -Match 'the directory names it a domain controller'
        $page | Should -Match 'move a domain controller alone, after the other VMs, while another one runs'
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
        Reset-Across
        $global:HVAcross.DcFails = $true
        $null = Invoke-AcrossRun -Answers 'n'
        Get-AcrossText | Should -Match 'WARN The domain controllers of the domain are not known \(.+\): no VM of the list is told as one\.'
    }
}
