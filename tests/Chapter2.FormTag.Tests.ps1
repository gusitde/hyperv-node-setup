# Step 15 of chapter 2 when two servers start the cluster: the VLAN that Azure's own test of the storage network leaves on
# the ports for storage is taken away before the next plan is sent (S-FORM-41), and what stops that (S-FORM-42). The
# stand-ins are Helpers/Extra.Form.ps1, Extra.FormRun.ps1 and Extra.FormTwo.ps1: no test reaches a real cloud or a real
# server. The Azure of the stand-in does what the real one did on 22 December 2026: it leaves the VLANs of the plan on the
# ports after a validation, and it refuses a plan while a port carries one. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Local = 'Local-Admin-Pass-1!'
    $script:WatchWas = $script:FormWatch.Clone()
    function script:Invoke-FormRun {
        param([string[]]$Ids, [string[]]$Answers = @(), [string[]]$Typed = @())
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $Typed
        return (Invoke-HVEntryRun -Key 15 -Ids $Ids -Answers $Answers)
    }
    function script:Get-FormRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Get-FormSaid { return ((@($global:HVLines) -join "`n") -replace '\s+', ' ') }
    # The world again from its start.
    function script:Reset-FormTwo {
        Set-HVForm
        Set-HVFormRun
        Set-HVFormTwo
        $global:HVLines.Clear()
        $global:HVPrompts.Clear()
    }
    # The VLANs that both servers carry now, in one text.
    function script:Get-FormTags {
        $one = { param($tags) "$($tags.NIC1)+$($tags.NIC2)" }
        return "$(& $one $global:HVForm.Tags['10.10.50.11']) $(& $one $global:HVForm.Tags['10.10.50.12'])"
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15 with two servers: the ports for storage carry no VLAN when a plan is sent' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
        Set-HVFormRun
        Install-HVFormRunMocks
        Set-HVFormTwo
        Install-HVFormTwoMocks
        foreach ($key in @($script:WatchWas.Keys)) { $script:FormWatch[$key] = $script:WatchWas[$key] }
    }

    # Given two servers whose ports for storage carry the VLANs that an earlier validation left on one of them; When task
    # 15.3 runs, and task 15.4 after it; Then the VLAN is set to 0 on that server alone, on the ports alone that carry one,
    # it is read back and said in one line, and only then the plan is sent; the validation leaves the VLANs on both servers
    # again, and before the deployment they are taken away on both; the password of the servers is asked once; and ports
    # that carry none are not touched; So that a plan is not refused for what Azure's own test left; As measured by the
    # changes and the requests in their order, the rows, the lines and what the ports carry in the end.
    It 'S-FORM-41: the VLAN that a validation leaves on the ports for storage is taken away before the next plan is sent' {
        $global:HVForm.Tags['10.10.50.11'] = @{ NIC1 = '813'; NIC2 = '814' }
        $global:HVForm.Tag.Dark = 3
        $run = Invoke-FormRun -Ids '15.3', '15.4' -Answers 'y', '', '', 'AZL-NEW' -Typed $script:Local
        "$((Get-FormRow $run '15.3').Result) $((Get-FormRow $run '15.4').Result)" | Should -Be 'OK OK'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device', 'PUT device', 'PUT cluster', 'VLAN 0 10.10.50.11 NIC1,NIC2', 'PUT settings',
            'VLAN 0 10.10.50.11 NIC1,NIC2', 'VLAN 0 10.10.50.12 NIC1,NIC2', 'PUT settings')
        Get-FormTags | Should -Be '0+0 0+0'
        $gone = "Azure's own test leaves that there, and Azure takes no such port: set back to 0, the links are up\."
        $said = Get-FormSaid
        [regex]::Matches($said, "OK AZN-01: NIC1 carries the VLAN 813, NIC2 carries the VLAN 814\. $gone").Count | Should -Be 2
        [regex]::Matches($said, "OK AZN-02: NIC1 carries the VLAN 813, NIC2 carries the VLAN 814\. $gone").Count | Should -Be 1
        $said | Should -Not -Match 'carry no VLAN'
        @($global:HVForm.Prompts | Where-Object { $_ -match 'Password of the local administrator' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
        Reset-FormTwo
        $global:HVForm.Tags['10.10.50.12'].NIC2 = '814'
        (Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests | Where-Object { $_ -like 'VLAN*' }) | Should -Be @('VLAN 0 10.10.50.12 NIC2')
        Reset-FormTwo
        $global:HVForm.Tags['10.10.50.11'] = @{ NIC1 = ''; NIC2 = '0' }
        (Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests | Where-Object { $_ -like 'VLAN*' }) | Should -BeNullOrEmpty
        @(Get-HVLineMatch 'The ports for storage carry no VLAN, as Azure wants them before it gives them their own\.').Count | Should -Be 1
    }

    # Given a server whose ports for storage carry a VLAN, and one thing more: it has a virtual switch already, the VLAN does
    # not go away, or a port does not get its link back; When task 15.3 is about to send the plan; Then the task fails with
    # the port and the reason, a server that is at work is not changed at all, and no plan is sent; and when a deployment
    # that stopped goes on, a server that is at work since its first part keeps its VLANs, this is said, and the
    # deployment is sent; So that the wizard never changes a port that a system works with, and never sends a plan that
    # Azure refuses; As measured by the rows, the changes and the requests, and what the ports carry in the end.
    It 'S-FORM-42: a server at work keeps its VLANs; before a first deployment that stops the task, and so does a port that stays wrong' {
        $global:HVForm.Tags['10.10.50.12'] = @{ NIC1 = '813'; NIC2 = '814' }
        $global:HVForm.Tag.Work['10.10.50.12'] = 'it has a virtual switch'
        $row = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
        $why = 'AZN-02: NIC1 carries the VLAN 813, NIC2 carries the VLAN 814, which Azure refuses, and the server is at work \(it has a virtual switch\)'
        "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: .*$($why): the wizard changes no port there\. Nothing was sent"
        @($global:HVForm.Azure.Requests | Where-Object { $_ -match 'VLAN|settings' }) | Should -BeNullOrEmpty
        Get-FormTags | Should -Be '0+0 813+814'
        foreach ($case in @(@{ Set = 'Stays'; To = $true; Says = 'NIC1 still carries the VLAN 813, NIC2 still carries the VLAN 814' },
                @{ Set = 'Dark'; To = 1000; Says = 'NIC1 has no link, NIC2 has no link' })) {
            Reset-FormTwo
            $global:HVForm.Tags['10.10.50.11'] = @{ NIC1 = '813'; NIC2 = '814' }
            $global:HVForm.Tag[$case.Set] = $case.To
            $row = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
            "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: .*could not be taken away \($($case.Says) after 60 seconds\)\. Nothing was sent"
            @($global:HVForm.Azure.Requests) | Should -Not -Contain 'PUT settings'
        }
        Reset-FormTwo
        (Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3').Result | Should -Be 'OK'
        $s = $global:HVForm.Azure.Settings
        $s.Mode = 'Deploy'; $s.State = 'Failed'
        $global:HVForm.LocalName = 'ASBuiltInAdmin'
        $global:HVForm.Tag.Work['10.10.50.11'] = 'its cluster service runs'
        $global:HVForm.Azure.Requests.Clear()
        (Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW' -Typed $script:Local) '15.4').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests) | Should -Be @('VLAN 0 10.10.50.12 NIC1,NIC2', 'PUT settings')
        Get-FormTags | Should -Be '813+814 0+0'
        Get-FormSaid | Should -Match 'AZN-01: NIC1 carries the VLAN 813, .* It stays: the server is at work \(its cluster service runs\)\.'
    }
}
