# Step 15 of chapter 2 when Azure and the parameters file do not stand still: another window sends a plan while this one waits
# (S-FORM-43); a deployment that stopped, or a validated plan, is not the one of the parameters file any more (S-FORM-44); the
# key of the witness never reaches the log of a run (S-FORM-45); Azure names no operation for a request (S-FORM-46); Azure holds
# another plan than the one on the screen (S-FORM-47), or begins the deployment while task 15.2 asks (S-FORM-48). The
# stand-ins are Helpers/Extra.Form.ps1, Extra.FormRun.ps1 and Extra.FormTwo.ps1: no test reaches a real cloud or a real
# server. Fictional names only. ASCII only.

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
    # The world again from its start, with a plan that Azure has validated.
    function script:Reset-FormPlan {
        Set-HVForm
        Set-HVFormRun
        Set-HVFormTwo
        $script:Slept = 0
        $validated = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
        $validated.Result | Should -Be 'OK' -Because "the plan is validated before the case begins ($($validated.Detail))"
        $global:HVForm.Azure.Settings.Parts = @(@{ name = 'Check the network'; status = 'Success'; startTimeUtc = '2026-12-22T10:00:00Z' })
        $global:HVForm.Azure.Requests.Clear()
        $global:HVForm.Users = @()
        $global:HVLines.Clear()
    }
    # What was sent and changed after the other window had sent its plan.
    function script:Get-FormAfter {
        $all = @($global:HVForm.Azure.Requests)
        $all | Should -Contain 'the other window'
        return @($all | Select-Object -Skip ([array]::IndexOf($all, 'the other window') + 1))
    }
    # The parameters file with a third server in it, and the servers of the start in this order.
    function script:Set-FormStart {
        param([int[]]$Order)
        $all = @((Read-ChapterTwoParameters).servers)
        $third = $all[1] | ConvertTo-Json -Depth 5 | ConvertFrom-Json
        $third.name = 'AZN-03'; $third.address = '10.10.50.13'; $third.serviceTag = 'ABC1233'
        $all += $third
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = @($Order | ForEach-Object { $all[$_ - 1] }) })
    }
    # The parameters file with another witness in it.
    function script:Set-FormWitness {
        param([string]$Name)
        $cluster = (Read-ChapterTwoParameters).cluster
        $cluster.witness = $Name
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster })
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm, HVOtherPlan -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15 while Azure and the parameters file do not stand still' {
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

    # Given a window in which task 15.3 or 15.4 has read where Azure stands, and waits: for the password of the servers, for an
    # extension that Azure raises, or for the links of the ports; When another window sends a plan meanwhile, for the deployment,
    # for one that had stopped, for a new validation or with another witness, and Azure works on it or has ended it (the one that
    # had stopped stops again); Then this window sends no plan, changes
    # no port and asks for no extension any more, it ends its wait at that look, and its row says what Azure has taken; and When
    # the task is chosen again, it goes on from what Azure says, without a request; So that no plan goes over one that Azure works
    # on, no plan is deployed that nobody was shown, and nothing is changed on servers that Azure deploys; As measured by what was
    # sent and changed after the other plan, by the waits, by the rows, and by the VLANs that the servers carry.
    It 'S-FORM-43: a plan that another window sent meanwhile stops this one: nothing more is sent or changed' {
        Mock Read-GuestSecret {
            if ($global:HVOtherPlan.At -eq 'password') { Send-HVFormOther }
            return (ConvertTo-SecureString -String 'Local-Admin-Pass-1!' -AsPlainText -Force)
        }
        Mock Start-Sleep { $script:Slept++; if ($global:HVOtherPlan.At -in 'extension', 'links' -and $script:Slept -eq 2) { Send-HVFormOther } }
        $cases = @(@('15.4', 'password', 'Deploy', 'InProgress'), @('15.4', 'password', 'Deploy', 'Succeeded'), @('15.4', 'password', 'Validate', 'InProgress'),
            @('15.4', 'password', 'Validate', 'Succeeded'), @('15.4', 'password', 'Validate', 'Succeeded', 'otherwitness'),
            @('15.4', 'password', 'Deploy', 'Failed', '', 'stopped before'),
            @('15.4', 'extension', 'Deploy', 'InProgress'), @('15.4', 'links', 'Validate', 'InProgress'), @('15.3', 'password', 'Deploy', 'InProgress'),
            @('15.3', 'password', 'Validate', 'Accepted'), @('15.3', 'links', 'Validate', 'Succeeded'))
        foreach ($case in $cases) {
            $id, $at, $mode, $state, $witness, $before = $case
            $why = "$id, at the $($at): $mode $state"
            $global:HVOtherPlan = @{ At = '' }
            Reset-FormPlan
            if ($before) { $global:HVForm.Azure.Settings.Mode = 'Deploy'; $global:HVForm.Azure.Settings.State = 'Failed' }
            $script:Slept = 0
            if ($at -eq 'extension') { $global:HVForm.Azure.Versions['AZN-01'] = @{ LcmController = '30.2701.0.10' }; $global:HVForm.Azure.Raise.Looks = 9 }
            $global:HVForm.Tag.Dark = 1
            $global:HVOtherPlan = @{ At = $at; Mode = $mode; State = $state; Witness = $witness }
            $answers = @{ '15.3' = @('y', '', ''); '15.4' = @('AZL-NEW') }[$id]
            $row = Get-FormRow (Invoke-FormRun -Ids $id -Answers $answers) $id
            $want = "Azure has taken another plan of AZL-NEW meanwhile \(it says $state in $mode mode\): this window sends and changes nothing more\. " +
                'Choose this step again, it goes on from there'
            "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: .*$want" -Because $why
            @(Get-FormAfter) | Should -BeNullOrEmpty -Because $why
            if ($at -ne 'password') { $script:Slept | Should -Be 2 -Because "the other window came at the second wait: $why" }
            if ($mode -eq 'Deploy') { "$($global:HVForm.Tags['10.10.50.12'].NIC2)" | Should -Be '814' -Because "the deployment gave the port its VLAN: $why" }
            if ($mode -ne 'Deploy' -or $state -ne 'InProgress') { continue }
            $global:HVOtherPlan = @{ At = '' }
            $global:HVForm.Azure.Settings.Left = @(@{ State = 'InProgress'; Parts = @() }) + @($global:HVForm.Azure.Script.Deploy)
            $on = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'y') '15.4'
            "$($on.Result): $($on.Detail)" | Should -Match '^OK: Azure reports the deployment of AZL-NEW as Succeeded' -Because $why
            @(Get-FormAfter) | Should -BeNullOrEmpty -Because "it is watched, not sent: $why"
        }
    }

    # Given a deployment that stopped at a part, or a plan that Azure validated, for AZN-01 and AZN-02 with the witness
    # azlnewwitness; and a parameters file that by now starts the cluster with AZN-01 and AZN-03, or names another witness; When
    # task 15.4 is chosen, in a window that is signed in to Azure and in one that is not; Then it is left out, or stops after the
    # sign-in, with both plans in words and the task that sets it right; no server is asked, no VLAN is changed and nothing is
    # sent; and the same two servers in another order go on; So that no cluster is formed from servers that nobody wants any
    # more, and no port of a server outside the plan is changed; As measured by the rows, the requests and the sign-ins.
    It 'S-FORM-44: a deployment that stopped goes on only with the servers and the witness of the parameters file' {
        $first = 'AZN-01 \(10\.10\.50\.11\), AZN-02 \(10\.10\.50\.12\) and the witness azlnewwitness'
        $third = 'AZN-01 \(10\.10\.50\.11\), AZN-03 \(10\.10\.50\.13\) and the witness azlnewwitness'
        $other = 'AZN-01 \(10\.10\.50\.11\), AZN-02 \(10\.10\.50\.12\) and the witness anotherwitness'
        $text = @{ Deploy = 'Azure began the deployment with {0}, and the parameters start the cluster with {1}: it goes on only with what it began with, ' +
                'and task 9\.2 names that again'
            Validate = 'Azure has validated a plan for {0}, and the parameters start the cluster with {1}: task 15\.3 validates that one' }
        foreach ($mode in 'Deploy', 'Validate') {
            foreach ($change in 'server', 'witness') {
                Reset-FormPlan
                if ($mode -eq 'Deploy') { $global:HVForm.Azure.Settings.Mode = 'Deploy'; $global:HVForm.Azure.Settings.State = 'Failed' }
                $want = $text[$mode] -f $first, $(if ($change -eq 'server') { $third } else { $other })
                if ($change -eq 'server') { Set-FormStart -Order 1, 3, 2 } else { Set-FormWitness 'anotherwitness' }
                foreach ($key in '10.10.50.11', '10.10.50.12', '10.10.50.13') { $global:HVForm.Tags[$key] = @{ NIC1 = '813'; NIC2 = '814' } }
                $row = Get-FormRow (Invoke-FormRun -Ids '15.4') '15.4'
                "$($row.Result): $($row.Detail)" | Should -Match "^SKIP: $want\z" -Because "$mode, $change"
                $global:HVForm.Azure.SignedIn = ''
                $out = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'y') '15.4'
                "$($out.Result): $($out.Detail)" | Should -Match "^FAIL: .*$want\. Nothing was sent" -Because "$mode, $change"
                @($global:HVForm.Azure.Requests) | Should -BeNullOrEmpty -Because "$mode, $change"
                @($global:HVForm.Users) | Should -BeNullOrEmpty -Because 'no server was signed in to'
            }
        }
        Reset-FormPlan
        $global:HVForm.Azure.Settings.Mode = 'Deploy'; $global:HVForm.Azure.Settings.State = 'Failed'
        Set-FormStart -Order 2, 1, 3
        (Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW' -Typed $script:Local) '15.4').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests)[-1] | Should -Be 'PUT settings'
    }

    # Given an answer of Azure with the keys of the witness: whole, with signs that JSON writes in another way, cut off in the
    # middle of the first key, or with something behind its end; and a log that writes down what the window says, as every run
    # has one; When the key is taken for the vault; Then a whole key is the one of the answer, a key that is cut off ends in words
    # of our own, and neither the log nor the list of errors holds a part of a key; So that the key stands in the vault alone;
    # As measured by the secret, the words, the log and the errors.
    It 'S-FORM-45: the key of the witness never reaches the log of a run, also when the answer of Azure cannot be read' {
        $place = Get-FormPlace
        $whole = '{"keys":[{"keyName":"key1","value":"S3cret+Key/1==","permissions":"FULL"},' +
            '{"keyName":"key2","value":"S3cret-Key-2==","permissions":"FULL"}]}'
        $answers = [ordered]@{ whole = $whole; coded = ($whole -replace '\+', '\u002B' -replace '/', '\/')
            cut = $whole.Substring(0, $whole.IndexOf('S3cret') + 9); more = "$($whole)x"; second = $whole.Substring(0, $whole.IndexOf('S3cret-Key-2') + 9) }
        $none = 'Azure gives no value that can be read for the access key of the storage account azlnewwitness'
        $log = Join-Path $TestDrive 'witness.log'
        Mock Invoke-AzRestMethod { [pscustomobject]@{ StatusCode = 200; Content = $global:HVOtherPlan } } -ParameterFilter { $Path -match 'listKeys' }
        $Error.Clear()
        $null = Start-Transcript -LiteralPath $log
        $got = [ordered]@{}
        try {
            foreach ($name in $answers.Keys) {
                $global:HVOtherPlan = $answers[$name]
                try { $got[$name] = ConvertFrom-GuestSecret -Secret (Get-FormWitnessSecret -Place $place) } catch { $got[$name] = "$($_.Exception.Message)" }
            }
        }
        finally { $null = Stop-Transcript }
        $coded = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes('S3cret+Key/1=='))
        @($got.Values) | Should -Be @($coded, $coded, $none, $coded, $coded)
        [System.IO.File]::ReadAllText($log) | Should -Not -Match 'S3cret'
        ($Error | Out-String) | Should -Not -Match 'S3cret'
        "${function:Get-FormWitnessSecret}" | Should -Not -Match 'ConvertFrom-Json' -Because 'Windows PowerShell writes a text that it cannot read into the log'
    }

    # Given a deployment that stopped and is sent again, for which Azure names no operation, and settings that still show the old
    # end at the first look; When task 15.4 watches; Then the old end is not taken for the new one; and a deployment or a validation
    # that was found at work and has ended by the first look is taken as ended at once; So that a running deployment is never
    # called a failed one, and nobody waits for one that is over; As measured by the rows with their minutes.
    It 'S-FORM-46: without an operation of Azure the end of an earlier run is not taken for the end of the new one' {
        Reset-FormPlan
        $a = $global:HVForm.Azure
        $a.Settings.Mode = 'Deploy'; $a.Settings.State = 'Failed'
        $a.Unnamed = $true
        $a.Script.Deploy = @(@{ State = 'Failed'; Parts = @() }, @{ State = 'InProgress'; Parts = @() }, @{ State = 'Succeeded'; Parts = @() })
        $row = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW' -Typed $script:Local) '15.4'
        "$($row.Result): $($row.Detail)" | Should -Be 'OK: Azure reports the deployment of AZL-NEW as Succeeded, after 3 minutes in this window'
        $a.Settings.State = 'InProgress'
        $a.Settings.Left = @(@{ State = 'InProgress'; Parts = @() }, @{ State = 'InProgress'; Parts = @() }, @{ State = 'Failed'; Parts = @() })
        $found = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'y') '15.4'
        "$($found.Result): $($found.Detail)" | Should -Match "^FAIL: .*Azure's deployment ended as Failed"
        @($global:HVLines | Where-Object { $_ -match 'minute \d+: Azure says Failed' }).Count | Should -Be 2 -Because 'each run looked once at it'
        Reset-FormPlan
        $global:HVForm.Azure.Settings.State = 'InProgress'
        $global:HVForm.Azure.Settings.Left = @('InProgress', 'InProgress', 'Failed' | ForEach-Object { @{ State = $_; Parts = @() } })
        $three = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y' -Typed $script:Local) '15.3'
        "$($three.Result): $($three.Detail)" | Should -Match "^FAIL: .*Azure's validation ended as Failed"
        @($global:HVLines | Where-Object { $_ -match 'minute \d+: Azure says Failed' }).Count | Should -Be 1 -Because 'the validation was over by then'
    }

    # Given a plan that Azure has validated, and a window that shows it with the question of task 15.4; When another window validates
    # a plan with other VLANs and other addresses for the same servers while the question is open, or the plan is removed from
    # Azure by then or a moment later, and the name of the cluster is typed; Then nothing is sent, and the row says what Azure holds; and
    # When the window is not signed in to Azure; Then the task asks for the sign-in alone, shows the plan that Azure holds after it, asks
    # for the name then, and sends that plan or nothing; So that no plan is deployed that nobody has seen; As measured by the order
    # of the questions and the lines, by the requests and by the rows.
    It 'S-FORM-47: the name of the cluster counts only for the plan that this window has shown' {
        $other = {
            $s = $global:HVForm.Azure.Settings
            $s.Body = "$($s.Body)" -replace '"vlanId":"813"', '"vlanId":"913"' -replace '"vlanId":"814"', '"vlanId":"914"'
            $s.Body = $s.Body -replace '10\.10\.50\.60', '10.10.50.70' -replace '10\.10\.50\.65', '10.10.50.75'
        }
        $removed = { $global:HVForm.Azure.Settings.There = $false }
        Mock Read-Answer { if ($global:HVOtherPlan.At -eq 'question') { & $global:HVOtherPlan.Do }; Get-HVNextAnswer -Prompt $Prompt }
        Mock Read-GuestSecret {
            if ($global:HVOtherPlan.At -eq 'password') { & $global:HVOtherPlan.Do }
            return (ConvertTo-SecureString -String 'Local-Admin-Pass-1!' -AsPlainText -Force)
        }
        $gone = 'this window sends and changes nothing more\. Choose this step again, it goes on from there'
        $cases = @(@('question', $other, "Azure has taken another plan of AZL-NEW meanwhile \(it says Succeeded in Validate mode\): $gone"),
            @('question', $removed, 'Azure has not validated a plan for AZL-NEW: task 15\.3 does\. Nothing was sent'),
            @('password', $removed, "the plan of AZL-NEW was removed from Azure meanwhile: $gone"))
        foreach ($case in $cases) {
            $global:HVOtherPlan = @{ At = '' }
            Reset-FormPlan
            $global:HVOtherPlan = @{ At = $case[0]; Do = $case[1] }
            $row = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW') '15.4'
            "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: $($case[2])"
            @($global:HVForm.Azure.Requests) | Should -BeNullOrEmpty -Because $case[2]
        }
        $asks = @{ Validate = 'Form the cluster AZL-NEW now?'; Deploy = 'The deployment of AZL-NEW stopped (Azure says Failed). Let Azure go on from there?' }
        $said = @{ 'no' = 'FAIL: the name AZL-NEW was not typed after its plan was shown. Nothing was sent'
            'AZL-NEW' = 'OK: Azure reports the deployment of AZL-NEW as Succeeded, after 2 minutes in this window' }
        foreach ($case in @('Validate', 'no'), @('Validate', 'AZL-NEW'), @('Deploy', 'no'), @('Deploy', 'AZL-NEW')) {
            $mode, $name = $case
            $global:HVOtherPlan = @{ At = '' }
            Reset-FormPlan
            & $other
            if ($mode -eq 'Deploy') { $global:HVForm.Azure.Settings.Mode = 'Deploy'; $global:HVForm.Azure.Settings.State = 'Failed' }
            $global:HVForm.Azure.SignedIn = ''
            $global:HVConsole.Clear()
            $row = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'y', $name) '15.4'
            "$($row.Result): $($row.Detail)" | Should -Be $said[$name] -Because $mode
            @($global:HVForm.Azure.Requests) -contains 'PUT settings' | Should -Be ($name -eq 'AZL-NEW') -Because "$mode, $name"
            $screen = @($global:HVConsole) -join ' '
            $marks = 'Sign in to Azure and read the plan of AZL-NEW?', 'its services on 10.10.50.70 to 10.10.50.75', 'NIC1 on VLAN 913', $asks[$mode]
            $at = @($marks | ForEach-Object { $screen.IndexOf($_) })
            $at[0] | Should -BeGreaterThan 0
            @($at | Sort-Object) | Should -Be $at -Because "the plan stands between the two questions: $mode"
        }
    }

    # Given task 15.2 that asks for the password of the servers; When another window begins the deployment meanwhile, and Azure works on
    # it or has formed the cluster by then; Then the task writes no secret, and its row says so; So that no secret changes while Azure
    # reads it; As measured by the secrets that were written and by the row.
    It 'S-FORM-48: task 15.2 writes no secret once Azure has begun the deployment' {
        $deploy = 'Deploy-Account-Pw-9$'
        Mock Read-GuestSecret {
            $text = $global:HVForm.Typed.Dequeue()
            if ($global:HVForm.Typed.Count -eq 0) { Send-HVFormOther }
            return (ConvertTo-SecureString -String $text -AsPlainText -Force)
        }
        $want = [ordered]@{ InProgress = 'OK: Azure forms AZL-NEW now (it says InProgress): what that needs is there, no secret is written any more'
            Succeeded = 'OK: Azure has formed AZL-NEW already: what that needed is there, no secret is written any more' }
        foreach ($state in $want.Keys) {
            $global:HVOtherPlan = @{ Mode = 'Validate'; State = 'Succeeded' }
            Reset-FormPlan
            Set-HVFormDirectoryThere -Password $deploy
            $global:HVOtherPlan = @{ Mode = 'Deploy'; State = $state }
            $row = Get-FormRow (Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y' -Typed $deploy, $script:Local) '15.2'
            "$($row.Result): $($row.Detail)" | Should -Be $want[$state]
            @($global:HVForm.Azure.Requests) | Should -Contain 'the other window'
            @($global:HVForm.Azure.Calls | Where-Object { $_ -like 'secret *' }) | Should -BeNullOrEmpty -Because $state
        }
    }
}
