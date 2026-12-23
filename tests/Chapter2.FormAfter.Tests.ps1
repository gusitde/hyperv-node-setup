# Step 15 of chapter 2 once Azure has taken the plan for the deployment (S-FORM-30, S-FORM-31): the servers of a formed
# cluster know their local administrator under another name, and a step that is chosen again leaves the deployment
# alone. The stand-ins are Helpers/Extra.Form.ps1 and Helpers/Extra.FormRun.ps1: no test reaches a real cloud or a real
# server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Local = 'Local-Admin-Pass-1!'
    $script:Deploy = 'Deploy-Account-Pw-9$'
    function script:Invoke-FormRun {
        param([string[]]$Ids, [string[]]$Answers = @(), [string[]]$Typed = @())
        $global:HVAnswers.Clear()
        $global:HVForm.Users = @()
        $global:HVForm.Prompts.Clear()
        Set-HVFormTyped -Texts $Typed
        return (Invoke-HVEntryRun -Key 15 -Ids $Ids -Answers $Answers)
    }
    function script:Get-FormRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    # Azure works on the deployment for that many looks, and then ends it well
    function script:Set-FormRunning {
        param([int]$Looks)
        Set-HVFormSettings -Mode 'Deploy' -State 'InProgress'
        $still = @{ State = 'InProgress'; Parts = @() }
        $global:HVForm.Azure.Settings.Left = @(@($still) * $Looks) + @($global:HVForm.Azure.Script.Deploy)
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15, once Azure has taken the plan for the deployment' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
        Set-HVFormDirectoryThere -Password $script:Deploy
        Set-HVFormRun
        Install-HVFormRunMocks
    }

    # Given a formed cluster: Azure Local has given the local administrator of its servers the name ASBuiltInAdmin and
    # left its password; When tasks 15.5 and 15.6 run; Then the server takes the first sign-in, under that name, and the
    # cluster is read; an account that has its old name back is opened under the old name, second; and a wrong password
    # is tried once for each name and no more, and the lines of the server are NOT CHECKED; So that a cluster that stands
    # is verified with the password that everybody knows, and no account is locked; As measured by the names of the
    # sign-ins, their number and the rows.
    It 'S-FORM-30: the servers of a formed cluster are opened under the new name of their local administrator' {
        Set-HVFormSettings -Mode 'Deploy' -State 'Succeeded'
        $run = Invoke-FormRun -Ids '15.5', '15.6' -Typed $script:Local
        (Get-FormRow $run '15.5').Detail | Should -Be '7 of 7 lines are OK'
        (Get-FormRow $run '15.6').Detail | Should -Be '2 of 2 lines are OK'
        @($global:HVForm.Users) | Should -Be @('AZN-01\ASBuiltInAdmin@10.10.50.11', 'AZN-01\ASBuiltInAdmin@10.10.50.11')
        $global:HVForm.LocalName = 'Administrator'
        $old = Invoke-FormRun -Ids '15.5' -Typed $script:Local
        (Get-FormRow $old '15.5').Detail | Should -Be '7 of 7 lines are OK'
        $names = @($global:HVForm.Users | ForEach-Object { ($_ -split '[\\@]')[1] })
        $names | Should -Be @('ASBuiltInAdmin', 'Administrator', 'Administrator')
        $wrong = Invoke-FormRun -Ids '15.5' -Typed 'Not-the-local-pass-1!'
        (Get-FormRow $wrong '15.5').Detail | Should -Be '4 of 7 lines are OK; NOT CHECKED: F-5, F-6, F-7'
        @($global:HVForm.Users).Count | Should -Be 2 -Because 'each name is tried once'
        @($global:HVForm.Prompts).Count | Should -Be 1 -Because 'the password is asked once'
    }

    # Given a deployment that Azure works on, or a cluster that it has formed; When step 15 is chosen again; Then the
    # tasks 15.1 to 15.3 are left out and say why, no password is asked, nothing is written into the vault, and task 15.4
    # goes on watching; a window that is not signed in yet signs in at task 15.2, sees the deployment, and changes
    # nothing; and a deployment that stopped lets both tasks run, on a server whose account has its other name already
    # too; So that a second look never disturbs what Azure works on, and a password can still be set right when it was the
    # cause; As measured by the rows, the password questions, the sign-ins and the calls that change Azure.
    It 'S-FORM-31: step 15 that is chosen again leaves a deployment alone that Azure works on, and a formed cluster' {
        Set-FormRunning -Looks 5
        $run = Invoke-FormRun -Ids '15.1', '15.2', '15.3', '15.4' -Answers 'y'
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('SKIP', 'SKIP', 'SKIP', 'OK')
        $now = 'Azure forms AZL-NEW now (it says InProgress): what that needs is there, nothing is made or written'
        foreach ($id in '15.1', '15.2') { (Get-FormRow $run $id).Detail | Should -Be $now }
        $formed = Invoke-FormRun -Ids '15.1', '15.2'
        $done = 'Azure has formed AZL-NEW already: what that needed is there, nothing is made or written'
        @($formed.Rows | ForEach-Object { "$($_.Result) $($_.Detail)" }) | Should -Be @("SKIP $done", "SKIP $done")
        @($global:HVForm.Prompts).Count | Should -Be 0
        Set-FormRunning -Looks 5
        $global:HVForm.Azure.SignedIn = ''
        $late = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y' -Typed $script:Deploy
        "$((Get-FormRow $late '15.2').Result) $((Get-FormRow $late '15.2').Detail)" | Should -Be "OK $now"
        $global:HVForm.Azure.SignIns | Should -Be 1
        @($global:HVForm.Prompts).Count | Should -Be 1 -Because 'only the directory asked its password'
        @($global:HVForm.Users).Count | Should -Be 0
        @($global:HVForm.Azure.Calls).Count + @($global:HVForm.Azure.Requests).Count | Should -Be 0 -Because 'nothing is changed in Azure'
        Set-HVFormSettings -Mode 'Deploy' -State 'Failed'
        $global:HVForm.LocalName = 'ASBuiltInAdmin'
        $again = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y' -Typed $script:Deploy, $script:Local
        @($again.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK')
        @($global:HVForm.Users | ForEach-Object { ($_ -split '[\\@]')[1] }) | Should -Be @('Administrator', 'ASBuiltInAdmin')
        @($global:HVForm.Azure.Secrets.Keys).Count | Should -Be 2
    }
}
