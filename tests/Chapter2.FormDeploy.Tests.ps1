# Step 15 of chapter 2, task 15.4 for real: Azure forms the cluster (S-FORM-15 to S-FORM-17, S-FORM-22). The stand-ins are
# Helpers/Extra.Form.ps1 and Helpers/Extra.FormRun.ps1: no test reaches a real cloud or a real server. Task 15.3
# is in Chapter2.FormRun.Tests.ps1. Fictional names only. ASCII only.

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
    function script:Get-FormAll {
        $all = @($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts) + @($global:HVForm.Prompts)
        return (($all -join "`n") -replace '\s+', ' ')
    }
    function script:Get-FormSent { return (("$($global:HVForm.Azure.Settings.Body)" | ConvertFrom-Json).properties) }
    function script:Get-FormData { return @((Get-FormSent).deploymentConfiguration.scaleUnits)[0].deploymentData }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15, task 15.4: Azure forms the cluster' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
        Set-HVFormRun
        Install-HVFormRunMocks
        foreach ($key in @($script:WatchWas.Keys)) { $script:FormWatch[$key] = $script:WatchWas[$key] }
    }

    # Given a plan that Azure has validated; When task 15.4 runs and its question is answered with the name of the
    # cluster; Then the head shows what Azure holds, the settings that Azure holds are sent unchanged in deploy mode,
    # the parts of the one part that Azure reports for a deployment are shown as they change, what Azure added to
    # the settings on its own is not sent back, and the row says that Azure reports the deployment as Succeeded;
    # and another word than the name sends nothing; So that exactly the validated plan is deployed, and only on the
    # name of the cluster; As measured by the request, the settings before and after, the lines and the rows.
    It 'S-FORM-15: task 15.4 sends the validated settings unchanged in deploy mode, on the name of the cluster' {
        Set-HVFormSettings -Mode 'Validate' -State 'Succeeded'
        $before = "$($global:HVForm.Azure.Settings.Body)"
        $no = Invoke-FormRun -Ids '15.4' -Answers 'yes'
        (Get-FormRow $no '15.4').Result | Should -Be 'STOP'
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        $run = Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW'
        (Get-FormRow $run '15.4').Result | Should -Be 'OK'
        (Get-FormRow $run '15.4').Detail | Should -Be 'Azure reports the deployment of AZL-NEW as Succeeded, after 2 minutes in this window'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT settings')
        (Get-FormSent).deploymentMode | Should -Be 'Deploy'
        $after = "$($global:HVForm.Azure.Settings.Body)"
        $after | Should -Be ($before -replace '"deploymentMode":"Validate"', '"deploymentMode":"Deploy"') -Because 'every value is the validated one'
        $after | Should -Not -Match 'assemblyInfo|sbePartnerInfo|hardwareClass' -Because 'what Azure added on its own is not sent back'
        "$($global:HVForm.Azure.Settings.Body)" | Should -Match '"storageNetworks":\[\]'
        "$($global:HVForm.Azure.Settings.Body)" | Should -Match '"scaleUnits":\[\{'
        $all = Get-FormAll
        $all | Should -Match 'Form the cluster AZL-NEW now\? Its server and its data drives then belong to it\.'
        $all | Should -Match 'What Azure holds and has validated for AZL-NEW, and deploys:'
        $all | Should -Match 'the cluster AZL-NEW from AZN-01 \(10\.10\.50\.11\), in the domain corp\.example'
        $all | Should -Match 'its services on 10\.10\.50\.60 to 10\.10\.50\.65; Management and Compute on NIC1, NIC2'
        $line = 'INFO This window may stay open or be closed: Azure goes on, and this task finds the deployment again.'
        @($global:HVLines | Where-Object { $_ -eq $line }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO Azure: Deploy the system: InProgress' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO Azure: Create the cluster: InProgress' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO Azure: Create the cluster: Success' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -like 'INFO Azure: Check the requirements: Success' }).Count | Should -Be 1 -Because 'a part is shown once'
        @($global:HVLines | Where-Object { $_ -like '*Azure: Finalize*' }).Count | Should -Be 0 -Because 'a part that has not started is not shown'
    }

    # Given where a deployment can stand: no plan has passed, the cluster is formed, a deployment runs, or one
    # stopped at a part; When task 15.4 is reached; Then without a validated plan nothing is sent, a formed cluster
    # leaves the task out, a running deployment is watched after a plain yes and nothing is sent, and a stopped one
    # is sent again on the name of the cluster; So that a closed window or a failed part never forms a cluster
    # twice and never loses one; As measured by the rows and the requests.
    It 'S-FORM-16: task 15.4 reads where the deployment stands: not validated, formed, running, or stopped' {
        $none = Invoke-FormRun -Ids '15.4'
        (Get-FormRow $none '15.4').Result | Should -Be 'SKIP'
        (Get-FormRow $none '15.4').Detail | Should -Be 'Azure has not validated a plan for AZL-NEW (it holds no plan): task 15.3 does'
        Set-HVFormSettings -Mode 'Validate' -State 'Failed'
        $failed = Invoke-FormRun -Ids '15.4'
        (Get-FormRow $failed '15.4').Detail | Should -Be 'Azure has not validated a plan for AZL-NEW (it says Failed in Validate mode): task 15.3 does'
        Set-HVFormSettings -Mode 'Deploy' -State 'Succeeded'
        $formed = Invoke-FormRun -Ids '15.4'
        (Get-FormRow $formed '15.4').Result | Should -Be 'SKIP'
        (Get-FormRow $formed '15.4').Detail | Should -Be 'Azure reports the deployment of AZL-NEW as Succeeded already: the cluster is formed'
        Set-HVFormSettings -Mode 'Deploy' -State 'InProgress'
        $still = @{ State = 'InProgress'; Parts = @() }
        $global:HVForm.Azure.Settings.Left = @($still, $still) + @($global:HVForm.Azure.Script.Deploy)
        $runs = Invoke-FormRun -Ids '15.4' -Answers 'y'
        (Get-FormRow $runs '15.4').Result | Should -Be 'OK'
        (Get-FormRow $runs '15.4').Detail | Should -Be 'Azure reports the deployment of AZL-NEW as Succeeded, after 2 minutes in this window'
        $line = 'INFO The deployment of AZL-NEW runs in Azure already (it says InProgress): nothing is sent*'
        @($global:HVLines | Where-Object { $_ -like $line }).Count | Should -Be 1
        (Get-FormAll) | Should -Match 'A deployment of AZL-NEW runs in Azure \(it says InProgress\)\. Watch it here\?'
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        Set-HVFormSettings -Mode 'Deploy' -State 'Failed'
        $again = Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW'
        (Get-FormRow $again '15.4').Result | Should -Be 'OK'
        (Get-FormAll) | Should -Match 'The deployment of AZL-NEW stopped \(Azure says Failed\)\. Let Azure go on from there\?'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT settings')
        (Get-FormSent).deploymentMode | Should -Be 'Deploy'
    }

    # Given a deployment that fails at a part, one that outlasts the time of this window, and a window that is not
    # signed in; When task 15.4 runs; Then a failed part is shown in Azure's own words and the row fails and says
    # that Azure goes on from that part; a deployment that still runs is never taken for one that ended; and a
    # window that is not signed in signs in after the name was typed, and sends nothing when no plan has passed;
    # So that the row never says more than Azure does; As measured by the rows, the lines and the requests.
    It 'S-FORM-17: a failed part, a deployment that outlasts the window, and a window that is not signed in' {
        Set-HVFormSettings -Mode 'Validate' -State 'Succeeded'
        $a = $global:HVForm.Azure
        $bad = @{ name = 'Join the domain'; status = 'Error'; exception = @('The server could not join the domain corp.example.') }
        $a.Script.Deploy = @(@{ State = 'Failed'; Parts = @(@{ name = 'Deploy the system'; status = 'Error'; steps = @($bad) }) })
        $a.Why = 'The deployment failed.'
        $run = Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW'
        (Get-FormRow $run '15.4').Result | Should -Be 'FAIL'
        $want = "Azure's deployment ended as Failed: 1 part\(s\) failed, Azure's own words are above\. Mend the cause and choose this step again: Azure goes on"
        (Get-FormRow $run '15.4').Detail | Should -Match $want
        @($global:HVLines | Where-Object { $_ -eq 'WARN Join the domain: The server could not join the domain corp.example.' }).Count | Should -Be 1
        Set-HVFormSettings -Mode 'Validate' -State 'Succeeded'
        $script:FormWatch.Deploy = 4
        $global:HVForm.Azure.Script.Deploy = @(@{ State = 'InProgress'; Parts = @(@{ name = 'Make the pool'; status = 'InProgress' }) })
        $late = Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW'
        (Get-FormRow $late '15.4').Result | Should -Be 'FAIL'
        $want = 'the deployment of AZL-NEW still runs in Azure after 4 minutes here \(it says InProgress\): choose step 15 again'
        (Get-FormRow $late '15.4').Detail | Should -Match $want
        Set-HVFormRun
        $global:HVForm.Azure.SignedIn = ''
        Mock Open-FormAzure { $global:HVForm.Azure.SignIns++; $global:HVForm.Azure.SignedIn = 'helper@partner.example'; 'helper@partner.example' }
        $out = Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW'
        (Get-FormRow $out '15.4').Result | Should -Be 'FAIL'
        (Get-FormRow $out '15.4').Detail | Should -Match 'Azure has not validated a plan for AZL-NEW: task 15\.3 does\. Nothing was sent'
        $global:HVForm.Azure.SignIns | Should -Be 1
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
    }

    # Given a deployment that runs when the question of task 15.4 is shown, so that the question is a plain yes to
    # watching it, and that has stopped when the answer comes; When the answer is y; Then nothing is sent to Azure,
    # the row fails and says that the step is chosen again and answered with the name of the cluster; So that a
    # deployment is never sent on a plain yes; As measured by the requests and the row.
    It 'S-FORM-22: a yes to watching a deployment never sends one: a deployment that stopped meanwhile is asked again' {
        Set-HVFormSettings -Mode 'Deploy' -State 'InProgress'
        $global:HVForm.Azure.Settings.Left = @(@{ State = 'InProgress'; Parts = @() }, @{ State = 'Failed'; Parts = @() })
        $run = Invoke-FormRun -Ids '15.4' -Answers 'y'
        (Get-FormAll) | Should -Match 'A deployment of AZL-NEW runs in Azure \(it says InProgress\)\. Watch it here\?'
        (Get-FormRow $run '15.4').Result | Should -Be 'FAIL'
        $want = 'the deployment of AZL-NEW stopped while the question was open \(Azure says Failed\): ' +
            'choose step 15 again and answer with its name\. Nothing was sent'
        (Get-FormRow $run '15.4').Detail | Should -Match $want
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        (Get-FormSent).deploymentMode | Should -Be 'Deploy'
    }

    # Given a validated plan in Azure whose server is not the one of the parameters file: the file got another address for
    # it since; When task 15.4 is reached, in a window that is signed in to Azure and in one that is not; Then the task is
    # left out, or stops after the typed name, with both servers named and the task that validates the new plan, and
    # nothing is sent; So that a cluster is never formed from another plan than the one of the file; As measured by the
    # rows and the requests.
    It 'S-FORM-35: a validated plan with other servers than the parameters file is not deployed' {
        Set-HVFormSettings -Mode 'Validate' -State 'Succeeded'
        $a = $global:HVForm.Azure
        $a.Settings.Body = "$($a.Settings.Body)" -replace '10\.10\.50\.11', '10.10.50.19'
        $want = 'Azure has validated a plan for AZN-01 \(10\.10\.50\.19\), and the parameters start the cluster with AZN-01 \(10\.10\.50\.11\): ' +
            'task 15\.3 validates that one'
        $row = Get-FormRow (Invoke-FormRun -Ids '15.4') '15.4'
        "$($row.Result): $($row.Detail)" | Should -Match "^SKIP: $want"
        $a.SignedIn = ''
        Mock Open-FormAzure { $global:HVForm.Azure.SignedIn = 'helper@partner.example'; 'helper@partner.example' }
        $out = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW') '15.4'
        "$($out.Result): $($out.Detail)" | Should -Match "^FAIL: $want\. Nothing was sent"
        @($a.Requests).Count | Should -Be 0
    }

    # Given a deployment that stopped and is sent again, while Azure does not answer about the new request and its settings
    # still show the old end for a moment, or show an end that stays; When task 15.4 watches; Then the old end is not taken
    # for the new one: the task watches until the settings have shown the run at work and then its end; and an end that
    # stays is taken for the end after three more looks; So that a running deployment is never called a failed one; As
    # measured by the rows with their minutes.
    It 'S-FORM-37: the end of an earlier run is not taken for the end of the one that was just sent' {
        $a = $global:HVForm.Azure
        Set-HVFormSettings -Mode 'Deploy' -State 'Failed'
        $a.OperationReadFails = 99
        $a.Script.Deploy = @(@{ State = 'Failed'; Parts = @() }, @{ State = 'InProgress'; Parts = @() }, @{ State = 'Succeeded'; Parts = @() })
        $run = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW') '15.4'
        "$($run.Result): $($run.Detail)" | Should -Be 'OK: Azure reports the deployment of AZL-NEW as Succeeded, after 3 minutes in this window'
        Set-HVFormSettings -Mode 'Deploy' -State 'Failed'
        $a.Script.Deploy = @(@{ State = 'Failed'; Parts = @() })
        $global:HVLines.Clear()
        $stays = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW') '15.4'
        "$($stays.Result): $($stays.Detail)" | Should -Match "^FAIL: .*Azure's deployment ended as Failed"
        @($global:HVLines | Where-Object { $_ -match '^INFO \d\d:\d\dZ minute \d+: Azure says Failed' }).Count | Should -Be 4
    }
}
