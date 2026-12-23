# Task 15.4 in a window that is not signed in to Azure yet: another window acts while the name of the cluster is asked for the
# plan that was shown after the sign-in (S-FORM-49), and a deployment that Azure works on or has ended is found after it
# (S-FORM-50). The stand-ins are Helpers/Extra.Form.ps1, Extra.FormRun.ps1 and Extra.FormTwo.ps1: no test reaches a real cloud
# or a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Local = 'Local-Admin-Pass-1!'
    $script:WatchWas = $script:FormWatch.Clone()
    # One run of one task, and its row.
    function script:Invoke-FormTask {
        param([string]$Id, [string[]]$Answers = @(), [string[]]$Typed = @())
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $Typed
        $run = Invoke-HVEntryRun -Key 15 -Ids $Id -Answers $Answers
        return @($run.Rows | Where-Object { $_.Id -eq $Id })[0]
    }
    # The world again from its start: a plan that Azure has validated, and a window that is not signed in to Azure.
    function script:Reset-FormWindow {
        $script:AtName = $null
        Set-HVForm
        Set-HVFormRun
        Set-HVFormTwo
        $validated = Invoke-FormTask -Id '15.3' -Answers 'y', '', '' -Typed $script:Local
        $validated.Result | Should -Be 'OK' -Because "the plan is validated before the case begins ($($validated.Detail))"
        $global:HVForm.Azure.Settings.Parts = @(@{ name = 'Check the network'; status = 'Success'; startTimeUtc = '2026-12-22T10:00:00Z' })
        $global:HVForm.Azure.Requests.Clear()
        $global:HVForm.Users = @()
        $global:HVForm.Azure.SignedIn = ''
        foreach ($key in '10.10.50.11', '10.10.50.12') { $global:HVForm.Tags[$key] = @{ NIC1 = '813'; NIC2 = '814' } }
        $global:HVLines.Clear()
        $global:HVConsole.Clear()
        $global:HVPrompts.Clear()
    }
    # What Azure says of the plan from now on.
    function script:Set-FormAzureSays {
        param([string]$Mode, [string]$State)
        $global:HVForm.Azure.Settings.Mode = $Mode
        $global:HVForm.Azure.Settings.State = $State
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm, HVOtherPlan -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Task 15.4 in a window that is not signed in to Azure' {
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
        # what another window does while the second question, the one for the name, is open
        Mock Read-Answer {
            if ($script:AtName -and $global:HVPrompts.Count -eq 1) { & $script:AtName }
            Get-HVNextAnswer -Prompt $Prompt
        }
    }

    # Given a window that was not signed in to Azure, in which task 15.4 has signed in, has shown the plan and asks for the name of
    # the cluster; When another window begins the deployment, ends it, has it stopped, begins a validation, validates the same
    # plan again or one with another VLAN, or removes the plan while that question is open, and the name is typed; Then nothing is
    # sent, the ports for storage keep their VLANs, and the row says that Azure holds something else by now; So that the
    # typed name counts only for the plan on the screen, in this window too; As measured by the requests, the VLANs and the rows.
    It 'S-FORM-49: in a window that signs in first, the typed name counts only for the plan that was shown after the sign-in' {
        $taken = 'Azure has taken another plan of AZL-NEW meanwhile \(it says {0} in {1} mode\): this window sends and changes nothing more'
        $cases = [ordered]@{
            'deploys'         = @({ Set-FormAzureSays 'Deploy' 'InProgress' }, ($taken -f 'InProgress', 'Deploy'))
            'has formed'      = @({ Set-FormAzureSays 'Deploy' 'Succeeded' }, ($taken -f 'Succeeded', 'Deploy'))
            'stopped'         = @({ Set-FormAzureSays 'Deploy' 'Failed' }, ($taken -f 'Failed', 'Deploy'))
            'validates'       = @({ Set-FormAzureSays 'Validate' 'InProgress' }, ($taken -f 'InProgress', 'Validate'))
            'another VLAN'    = @({ $s = $global:HVForm.Azure.Settings; $s.Body = "$($s.Body)" -replace '"vlanId":"813"', '"vlanId":"913"' },
                ($taken -f 'Succeeded', 'Validate'))
            'validated again' = @({ $global:HVForm.Azure.Settings.Parts[0].startTimeUtc = '2026-12-22T11:00:00Z' }, ($taken -f 'Succeeded', 'Validate'))
            'removed'         = @({ $global:HVForm.Azure.Settings.There = $false }, 'the plan of AZL-NEW was removed from Azure meanwhile')
        }
        foreach ($name in $cases.Keys) {
            Reset-FormWindow
            $script:AtName = $cases[$name][0]
            $row = Invoke-FormTask -Id '15.4' -Answers 'y', 'AZL-NEW' -Typed $script:Local
            "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: $($cases[$name][1])" -Because $name
            $global:HVPrompts.Count | Should -Be 2 -Because "the sign-in and the name were asked: $name"
            @($global:HVForm.Azure.Requests) | Should -BeNullOrEmpty -Because $name
            foreach ($key in '10.10.50.11', '10.10.50.12') { "$($global:HVForm.Tags[$key].NIC2)" | Should -Be '814' -Because "$name, $key" }
        }
    }

    # Given a window that is not signed in to Azure, and a deployment that Azure works on or has ended well; When task 15.4 is
    # reached and answered with y; Then its head has said that it signs in after the yes, shows the plan then, and sends it only
    # when the name is typed; no name is asked and nothing is sent; the deployment at work is watched to its end, and the formed
    # cluster is said as formed; So that a deployment is found again from any window, and nobody types a name for nothing; As
    # measured by the lines before the question, by the questions, the requests and the rows.
    It 'S-FORM-50: a deployment that is found after the sign-in is watched after the one yes, and a formed cluster is left' {
        $good = 'Azure reports the deployment of AZL-NEW as Succeeded'
        $cases = [ordered]@{ InProgress = "OK: $good, after 2 minutes in this window"; Succeeded = "OK: $good (it was formed before this run)" }
        foreach ($state in $cases.Keys) {
            Reset-FormWindow
            Set-FormAzureSays 'Deploy' $state
            if ($state -eq 'InProgress') { $global:HVForm.Azure.Settings.Left = @(@{ State = $state; Parts = @() }) + @($global:HVForm.Azure.Script.Deploy) }
            $row = Invoke-FormTask -Id '15.4' -Answers 'y'
            "$($row.Result): $($row.Detail)" | Should -Be $cases[$state]
            @($global:HVPrompts).Count | Should -Be 1 -Because "only the sign-in is asked: $state"
            @($global:HVForm.Azure.Requests) | Should -BeNullOrEmpty -Because $state
            $screen = (@($global:HVConsole) -join ' ') -replace '\s+', ' '
            $head = 'This window is not signed in to Azure yet. After your yes it signs in and shows the plan that Azure holds. ' +
                'That plan is sent only when you then type the name of the cluster.'
            $at = @($head, 'Sign in to Azure and read the plan of AZL-NEW?' | ForEach-Object { $screen.IndexOf($_) })
            $at[0] | Should -BeGreaterThan 0 -Because "the head says what the yes does: $state"
            $at[1] | Should -BeGreaterThan $at[0]
        }
    }
}
