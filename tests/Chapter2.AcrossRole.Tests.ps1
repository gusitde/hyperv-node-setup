# Step 16 of chapter 2 for real, part 6 (S-ACROSS-29 to S-ACROSS-31): what two runs from one end to the other showed on
# 23 December 2026. A cluster role is removed with all that it carries, and the role that is made later has none of it:
# the wizard notes it before, and names it after; and a command that is printed names the cluster as the wizard asks
# it. The stand-ins: Helpers/Extra.Across.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: what a cluster role carries, and the names in the commands' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVAcrossMocks
    }

    # Given the cluster role of APP-VM-01 in AZL-OLD has the priority High, the preferred owner AZL-N2 and the
    # anti-affinity class web; When APP-VM-01 moves; Then task V.1 names all that the role carries, the entry of the
    # record holds it when the role is removed, task V.4 names each fact that the new role lacks and says that the old
    # owners are nodes of AZL-OLD, and the line of the VM at the end of the run names them again; So that the
    # administrator can set them, though the role that held them is gone; As measured by the lines, the entry of the
    # record as it stood when the role was removed, and the line of the VM.
    It 'S-ACROSS-29: what the old cluster role carried is noted before it is removed, and named once the new role lacks it' {
        $global:HVAcross.Carries["AZL-OLD $($script:One)"] = @{ Priority = 3000; Preferred = @('AZL-N2'); AntiAffinity = @('web') }
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-AcrossText
        $run.Exit | Should -Be 0 -Because $text
        $text | Should -Match ('INFO That role carries: priority High \(3000\), preferred owners: AZL-N2, anti-affinity classes: web, ' +
            "failover threshold and period: the cluster's default in 6 hours, failback: 0\.")
        $noted = @($global:HVAcross.NotedAtRemoval)[0].group
        "$($noted.name)/$($noted.priority)/$($noted.preferred -join ',')/$($noted.antiAffinity -join ',')" | Should -BeExactly 'APP-VM-01/3000/AZL-N2/web'
        $text | Should -Match ('INFO The wizard does not set again: priority High \(3000\), preferred owners AZL-N2, anti-affinity classes web\. ' +
            "The cluster's administrator sets them in Failover Cluster Manager\. The old owners are nodes of AZL-OLD: choose nodes of AZL-NEW in their place\.")
        $text | Should -Match ('INFO APP-VM-01 \(now on AZN-01\): moved by copy \(it was away for 01:35\); to be set again on its role by hand: ' +
            'priority High \(3000\), preferred owners AZL-N2, anti-affinity classes web ')
        "$(@(Get-HVAcrossRecord)[0].group.priority)" | Should -BeExactly '3000'
    }

    # Given the same role, and a copy that fails; When task R.1 puts APP-VM-01 back under the care of AZL-OLD; Then it
    # names what the role that it made lacks of the old one, and so does the line of the VM; and When a role had only
    # the defaults of its cluster; Then the wizard says that the new role carries over every fact, and the line of the
    # VM names nothing; So that a move that did not happen leaves no role poorer in silence, and a role that lost
    # nothing makes no work; As measured by the lines and the entries of the record.
    It 'S-ACROSS-30: a role that is put back after a failed copy says what it lacks, and one that lost nothing says so' {
        $global:HVAcross.Carries["AZL-OLD $($script:One)"] = @{ Priority = 3000 }
        $global:HVAcross.CopyFails = 'the copy of APP-VM-01.vhdx is not the file that was read (its SHA-256 differs)'
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-AcrossText
        $text | Should -Match ("INFO The wizard does not set again: priority High \(3000\)\. The cluster's administrator sets them in Failover " +
            'Cluster Manager\. (?!The old owners)')
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -Match ('; it is back under the care of AZL-OLD; to be set again on its role by hand: ' +
            'priority High \(3000\)$')
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match 'INFO The new role carries over every fact of the old one\.'
        "$(@(Get-HVAcrossRecord)[-1].result)" | Should -BeExactly 'moved by copy (it was away for 01:35)'
    }

    # Given AZL-OLD does not answer under its own name, and the wizard asks it through azl-n2.corp.example; When
    # APP-VM-01 is taken out of its care; Then the command that task V.2 prints names azl-n2.corp.example, the name
    # that the wizard used; So that whoever runs the printed command by hand reaches the cluster; As measured by the
    # printed command and the name that the role was removed under.
    It 'S-ACROSS-31: a printed command names the cluster as the wizard asks it' {
        $global:HVAcross.Address['AZL-OLD'] = 'azl-n2.corp.example'
        $global:HVAcross.Address['AZL-NEW'] = 'azn-01.corp.example'
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $run.Exit | Should -Be 0 -Because (Get-AcrossText)
        $asked = Get-AcrossAsked
        $asked | Should -Match "Command: Remove-ClusterGroup -Cluster 'azl-n2\.corp\.example' -VMId '$($script:One)' -RemoveResources -Force"
        $asked | Should -Match "Command: Add-ClusterVirtualMachineRole -Cluster 'azn-01\.corp\.example' -VMId '$($script:One)'"
        @($global:HVAcross.Calls)[0] | Should -BeExactly "role-off azl-n2.corp.example $($script:One)"
        @($global:HVAcross.Calls | Where-Object { "$_" -like 'role-on *' }) | Should -Be @('role-on azn-01.corp.example APP-VM-01')
    }
}
