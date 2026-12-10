# Entry 12, "Fix issues" (S-FIX-01 to S-FIX-09): helpers for what the report finds on the VMs of the cluster. The page
# reads the VMs now and lists each helper with its count. A helper goes through one step per chosen VM: what, why, the
# risk, the command, the question (the typed word yes when a running VM restarts or something is deleted), the change on
# the node that holds the VM, and the read-back. The node is a stand-in here. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:New-FixVm {
        param([string]$Name, [string]$Tail, [string]$State = 'Running', [string]$Compat = 'True', [string]$Mode = 'MinimumFeatureSet',
            [int]$Iso = 0, [int]$Own = 0, [int]$Other = 0, [string]$Version = '10.0')
        return @{ Name = $Name; Id = "11111111-2222-3333-4444-0000000000$Tail"; State = $State; Version = $Version; Compat = $Compat; Mode = $Mode
            Iso = $Iso; Own = $Own; Other = $Other }
    }
    # The VMs of the stand-in nodes: one with each issue, one of Azure Local itself, and one of a version the server does not run.
    function script:New-FixWorld {
        $n1 = @((New-FixVm 'APP-VM-01' '01' -Compat 'False' -Mode 'CommonClusterFeatureSet'),
            (New-FixVm 'APP-VM-02' '02' -State 'Off' -Compat 'False' -Mode 'CommonClusterFeatureSet' -Iso 1),
            (New-FixVm 'APP-VM-03' '03' -Mode 'CommonClusterFeatureSet' -Own 2 -Other 1))
        $n2 = @((New-FixVm 'APP-VM-04' '04' -Iso 2 -Version '12.0'), (New-FixVm 'AZL-OLD-arcbridge-control-plane' '05' -Compat 'False'))
        $vms = @{ 'azl-n1.corp.example' = $n1; 'azl-n2.corp.example' = $n2; 'azl-n3.corp.example' = @() }
        return @{ Calls = @(); Throw = @(); Vms = $vms; Slow = 0 }
    }
    # The stand-in for the nodes: HVFix.Vms holds the VMs of each node, HVFix.Calls every call ("kind@node:id"), and
    # HVFix.Throw the kinds that fail. A change is made to the stand-in VM, and the answer is what the node reads back.
    function script:Install-FixMocks {
        $global:HVFix = New-FixWorld
        Mock Invoke-FixOnNode {
            $text = "$Do"
            $kind = 'read'
            if ($text -like '*Set-VMProcessor*') { $kind = 'compat' }
            if ($text -like '*Set-VMDvdDrive*') { $kind = 'iso' }
            if ($text -like '*Remove-VMSnapshot*') { $kind = 'checkpoint' }
            if ($kind -eq 'read' -and $Arguments) { $kind = 'isoleft' }
            $tail = ''
            if ($Arguments) { $tail = ':' + "$($Arguments[0])".Substring(34) }
            $global:HVFix.Calls += "$kind@$Fqdn$tail"
            if ($global:HVFix.Throw -contains $kind) { throw "the stand-in node failed the $kind" }
            $tab = [string][char]9
            if ($kind -eq 'read') {
                $line = { @($_.Name, $_.Id, $_.State, $_.Version, $_.Compat, $_.Mode, $_.Iso, $_.Own, $_.Other) -join $tab }
                return @($global:HVFix.Vms[$Fqdn] | ForEach-Object $line)
            }
            $vm = @($global:HVFix.Vms[$Fqdn] | Where-Object { $_.Id -eq "$($Arguments[0])" })[0]
            if ($kind -eq 'isoleft') { $global:HVFix.Slow--; if ($global:HVFix.Slow -le 0) { $vm.Iso = 0 }; return "$($vm.Iso)" }
            if ($kind -eq 'compat') { $vm.Compat = 'True'; $vm.Mode = 'MinimumFeatureSet'; return "True|MinimumFeatureSet|$($vm.State)" }
            if ($text -like '*Set-VMDvdDrive*' -and $global:HVFix.Slow -gt 0) { return "$($vm.Iso)" }
            if ($kind -eq 'iso') { $vm.Iso = 0; return '0' }
            $vm.Own = 0
            return "0|$($vm.Other)"
        }
    }
    function script:Invoke-Fix {
        param([string[]]$Answers = @())
        Clear-HVRun
        if ($Answers.Count -gt 0) { Set-HVAnswers $Answers }
        return (Get-HVExit (Invoke-FixIssues -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' })))
    }
    function script:Get-Changes { return @($global:HVFix.Calls | Where-Object { $_ -notlike 'read@*' }) }
}
AfterAll { $global:HVFix = $null; Restore-HVEnvironment }

Describe 'Entry 12: the page and the helpers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-FixMocks
        Add-HVCluster -W $global:HVWorld
    }

    It 'S-FIX-01: the page reads the VMs now and lists every helper with the number of VMs that have its issue' {
        Invoke-Fix | Should -Be 0
        (Get-HVConsoleMatch '^    12\.1  Processor compatibility is off +2 VM\(s\)$').Count | Should -Be 1
        (Get-HVConsoleMatch "^    12\.2  Processor compatibility is in the cluster's own mode +1 VM\(s\)$").Count | Should -Be 1
        (Get-HVConsoleMatch '^    12\.3  An ISO is attached +2 VM\(s\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^    12\.4  Checkpoints that a person made +1 VM\(s\)$').Count | Should -Be 1
        @($global:HVFix.Calls) | Should -Be @('read@azl-n1.corp.example', 'read@azl-n2.corp.example', 'read@azl-n3.corp.example')
    }
    It 'S-FIX-01: a VM of Azure Local itself is not listed, what has no helper is said, and a version this server does not run is named' {
        $null = Invoke-Fix
        @($global:HVConsole | Where-Object { "$_" -like '*arcbridge*' }).Count | Should -Be 0
        (Get-HVLineMatch '^WARN 1 VM\(s\) have a configuration version this server does not run \(12\.0\)\. No helper can change that: ').Count | Should -Be 1
        (Get-HVLineMatch '^INFO No helper: a shared virtual disk \(a guest cluster\), a virtual TPM, ').Count | Should -Be 1
    }
    It 'S-FIX-02: 12.1 on a running VM says the risk, restarts the VM only after the typed word yes, and reads the setting back' {
        Invoke-Fix -Answers '12.1', '1', 'yes' | Should -Be 0
        $head = '^  STEP 1/1  12\.1  Processor compatibility: APP-VM-01  \[CHANGES A VM OF THE CLUSTER\]  \[THE VM RESTARTS\]$'
        (Get-HVConsoleMatch $head).Count | Should -Be 1
        (Get-HVConsoleMatch '^      Risk: The setting cannot change while the VM runs\.$').Count | Should -Be 1
        (Get-HVConsoleMatch '^ +THIS VM IS RUNNING: it is shut down by its own shut-down, changed, and started again\. ').Count | Should -Be 1
        Get-Changes | Should -Be @('compat@azl-n1.corp.example:01')
        (Get-HVLineMatch '^OK checked: APP-VM-01: processor compatibility on \(MinimumFeatureSet\), the VM is Running$').Count | Should -Be 1
    }
    It 'S-FIX-02: without the typed word yes a running VM is not touched' {
        Invoke-Fix -Answers '12.1', '1', 'y' | Should -Be 0
        @(Get-Changes).Count | Should -Be 0
        (Get-HVLineMatch '^INFO 12\.1 Processor compatibility: APP-VM-01: not done, by your answer\. Nothing was changed by this step\.$').Count | Should -Be 1
    }
    It 'S-FIX-02: a VM that is off is asked with y, is not started, and the step says so' {
        Invoke-Fix -Answers '1', '2', 'y' | Should -Be 0
        (Get-HVConsoleMatch '^ +This VM is Off: it is not started and not stopped\.$').Count | Should -Be 1
        Get-Changes | Should -Be @('compat@azl-n1.corp.example:02')
        (Get-HVLineMatch '^OK checked: APP-VM-02: processor compatibility on \(MinimumFeatureSet\), the VM is Off$').Count | Should -Be 1
    }
    It 'S-FIX-02: a VM that is saved or paused is counted apart, named, and not offered: the setting changes only on a VM that is running or off' {
        $global:HVFix.Vms['azl-n3.corp.example'] = @((New-FixVm 'APP-VM-06' '06' -State 'Saved' -Compat 'False' -Mode 'CommonClusterFeatureSet'),
            (New-FixVm 'APP-VM-07' '07' -State 'Paused' -Compat 'False' -Mode 'CommonClusterFeatureSet'))
        Invoke-Fix -Answers '12.1', 'a', 'yes', 'y' | Should -Be 0
        (Get-HVConsoleMatch '^    12\.1  Processor compatibility is off +2 VM\(s\), and 2 more that are saved or paused$').Count | Should -BeGreaterThan 0
        $warn = '^WARN Not listed: APP-VM-06 \(Saved\), APP-VM-07 \(Paused\)\. The setting can change only on a VM that is running or off: '
        (Get-HVLineMatch $warn).Count | Should -Be 1
        Get-Changes | Should -Be @('compat@azl-n1.corp.example:01', 'compat@azl-n1.corp.example:02')
    }
    It 'S-FIX-03: 12.2 takes a VM out of the cluster''s own mode' {
        Invoke-Fix -Answers '12.2', 'a', 'yes' | Should -Be 0
        Get-Changes | Should -Be @('compat@azl-n1.corp.example:03')
        @($global:HVFix.Vms['azl-n1.corp.example'] | Where-Object { $_.Name -eq 'APP-VM-03' })[0].Mode | Should -Be 'MinimumFeatureSet'
    }
    It 'S-FIX-04: 12.3 takes the ISO out of every chosen VM, with y, and says that no VM restarts' {
        Invoke-Fix -Answers '12.3', 'a', 'y', 'y' | Should -Be 0
        Get-Changes | Should -Be @('iso@azl-n1.corp.example:02', 'iso@azl-n2.corp.example:04')
        (Get-HVConsoleMatch '^      Risk: No restart: the VM keeps running\.$').Count | Should -Be 2
        (Get-HVLineMatch '^OK checked: APP-VM-04: no ISO is attached$').Count | Should -Be 1
    }
    It 'S-FIX-04: Hyper-V lets go of the ISO a moment later: the read-back waits and reads again before it says that it failed' {
        $global:HVFix.Slow = 2
        Invoke-Fix -Answers '12.3', '1', 'y' | Should -Be 0
        @($global:HVFix.Calls | Where-Object { $_ -like 'isoleft@*' }).Count | Should -Be 2
        (Get-HVLineMatch '^OK checked: APP-VM-02: no ISO is attached$').Count | Should -Be 1
    }
    It 'S-FIX-05: 12.4 deletes only the checkpoints a person made, after the typed word yes, and says that it cannot be taken back' {
        Invoke-Fix -Answers '12.4', '1', 'yes' | Should -Be 0
        (Get-HVConsoleMatch '^      Risk: IT CANNOT BE TAKEN BACK: the states that the checkpoints hold are gone\. ').Count | Should -Be 1
        (Get-HVConsoleMatch '^ +1 checkpoint\(s\) of a backup or of Hyper-V Replica are left alone: what made them removes them\.$').Count | Should -Be 1
        Get-Changes | Should -Be @('checkpoint@azl-n1.corp.example:03')
        $checked = '^OK checked: APP-VM-03: 0 checkpoint\(s\) of a person left, 1 other\(s\) left alone; Hyper-V merges the files now$'
        (Get-HVLineMatch $checked).Count | Should -Be 1
    }
    It 'S-FIX-06: a helper that fails on one VM says so, goes on with the next VM, and ends with exit code 3' {
        $global:HVFix.Throw = @('iso')
        Invoke-Fix -Answers '12.3', 'a', 'y', '', 'y', '' | Should -Be 3
        $fail = '^FAIL Step 12\.3 Eject the ISO: APP-VM-02 failed: the stand-in node failed the iso\. The phase goes on without it\.$'
        (Get-HVLineMatch $fail).Count | Should -Be 1
        @(Get-Changes).Count | Should -Be 2
    }
    It 'S-FIX-06: a failed helper step can be tried again in place with r' {
        $global:HVFix.Throw = @('iso')
        Mock Read-Answer -ParameterFilter { $Prompt -like '*r = try this step again*' } { $global:HVFix.Throw = @(); 'r' }
        Invoke-Fix -Answers '12.3', '1', 'y' | Should -Be 0
        Get-Changes | Should -Be @('iso@azl-n1.corp.example:02', 'iso@azl-n1.corp.example:02')
    }
    It 'S-FIX-07: no VM is chosen, or the helper has no VM: nothing is changed' {
        Invoke-Fix -Answers '12.1', '' | Should -Be 0
        @(Get-Changes).Count | Should -Be 0
        (Get-HVLineMatch '^INFO No VM was chosen\. Nothing was changed\.$').Count | Should -Be 1
    }
    It 'S-FIX-08: a node that cannot be read is said, and its VMs are not listed' {
        $global:HVFix.Throw = @('read')
        Invoke-Fix | Should -Be 0
        $warn = '^WARN The VMs of this node could not be read, and none of them is listed: AZL-N1 \(the stand-in node failed the read\)\.$'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        (Get-HVConsoleMatch '^    12\.1  Processor compatibility is off +0 VM\(s\)$').Count | Should -Be 1
    }
    It 'S-FIX-08: without Hyper-V on this server the helpers do not start: phase 1 first' {
        Mock Get-HyperVRoleState { 'Available' }
        Invoke-Fix | Should -Be 1
        (Get-HVLineMatch '^FAIL Hyper-V is not running on this host: phase 1 first\.$').Count | Should -Be 1
        @($global:HVFix.Calls).Count | Should -Be 0
    }
    It 'S-FIX-08: without a cluster nothing is read and nothing is changed' {
        Clear-HVRun
        Get-HVExit (Invoke-FixIssues -Cfg (New-HVCfg)) | Should -Be 1
        (Get-HVLineMatch '^FAIL No cluster is named yet: phase 2 names it and makes the link\. Nothing was changed\.$').Count | Should -Be 1
        @($global:HVFix.Calls).Count | Should -Be 0
    }
}

Describe 'Entry 12: the parts' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'S-FIX-09: the numbers typed for a list: a is all, numbers with commas or blanks, nothing outside the list' {
        ConvertTo-FixPicks -Answer 'a' -Count 3 | Should -Be @(0, 1, 2)
        ConvertTo-FixPicks -Answer '3, 1' -Count 3 | Should -Be @(0, 2)
        ConvertTo-FixPicks -Answer '2 2 9 0 x' -Count 3 | Should -Be @(1)
        @(ConvertTo-FixPicks -Answer '' -Count 3).Count | Should -Be 0
        @(ConvertTo-FixPicks -Answer 'a' -Count 0).Count | Should -Be 0
    }
    It 'S-FIX-09: a line of a node is a row only with nine fields and an id that is a GUID' {
        $tab = [string][char]9
        $node = @{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }
        $good = @('APP-VM-01', '11111111-2222-3333-4444-000000000001', 'Running', '10.0', 'False', '', '1', '2', '0') -join $tab
        (ConvertTo-FixRow -Line $good -Node $node).Name | Should -Be 'APP-VM-01'
        ConvertTo-FixRow -Line ($good -replace '11111111-2222-3333-4444-000000000001', "x'; Stop-VM *; '") -Node $node | Should -BeNullOrEmpty
        ConvertTo-FixRow -Line 'APP-VM-01' -Node $node | Should -BeNullOrEmpty
    }
    It 'the first page takes 12 for the helpers and R for the validation, and the numbers of the list stay' {
        Mock Invoke-FixIssues { Add-HVCall 'Invoke-FixIssues'; 0 }
        Set-HVAnswers @('12')
        $entry = Read-FirstPageChoice -Cfg (New-HVCfg)
        $entry.Action | Should -Be 'fix'
        Invoke-FirstPageEntry -Entry $entry -Cfg (New-HVCfg) | Should -Be 0
        Get-HVCallCount 'Invoke-FixIssues' | Should -Be 1
        @($global:HVConsole | Where-Object { "$_" -like '    12) Fix issues: helpers for what the report found on the VMs*' }).Count | Should -Be 1
        @(Get-FirstPageEntries -State @{}).Count | Should -Be 11
    }
    It 'a step shows its risk after the reason, and a step without a risk shows none' {
        $check = { New-StepCheck -Ok $true -Good 'ok' -Bad 'no' }
        $with = New-FlowStep -Id '9.1' -Name 'Probe' -Why 'because' -Risk 'the VM restarts', 'it cannot be taken back' -Action { } -Check $check
        $null = Invoke-FlowSteps -Title 'Probe' -Steps @($with, (New-FlowStep -Id '9.2' -Name 'Plain' -Action { })) -Ctx @{ Exit = $null }
        (Get-HVConsoleMatch '^      Risk: the VM restarts$').Count | Should -Be 1
        (Get-HVConsoleMatch '^            it cannot be taken back$').Count | Should -Be 1
        @($global:HVConsole | Where-Object { "$_" -like '*Risk:*' }).Count | Should -Be 1
    }
}
