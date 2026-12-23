# Step 15 of chapter 2 when two servers start the cluster: one version of each of Azure's four extensions on every server.
# An older one is raised (S-FORM-32), Azure Local's record of a server that does not follow is written again (S-FORM-33),
# nothing is asked twice or too early while Azure works itself (S-FORM-36), and the versions are compared once more before
# the deployment (S-FORM-39). The stand-ins are Helpers/Extra.Form.ps1, Extra.FormRun.ps1 and Extra.FormTwo.ps1: no test
# reaches a real cloud or a real server. Fictional names only. ASCII only.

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
    # The world again from its start. -Bare: task 15.2 has not run.
    function script:Reset-FormTwo {
        param([switch]$Bare)
        Set-HVForm
        Set-HVFormRun
        Set-HVFormTwo -Bare:$Bare
        $global:HVLines.Clear()
        $global:HVPrompts.Clear()
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15 with two servers: one version of each extension on both' {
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

    # Given two servers that were added on different days: one of Azure's extensions has an older version on the first
    # server; When task 15.3 runs; Then Azure is asked once, for that server and that extension alone, to raise it to the
    # version of the other one, before the record of the cluster is made; the task waits until the extension has that
    # version, and only then sends the plan; servers that are even are asked nothing; and a raise that Azure ends badly
    # stops the task with Azure's words, one that does not end stops it when the minutes are over, and no plan is sent; So
    # that a plan is not refused for the days between two installs; As measured by the requests in their order, the body
    # of the one that raises, the lines and the rows.
    It 'S-FORM-32: an extension that is older on one server is raised before the plan is sent, and nothing else is' {
        $a = $global:HVForm.Azure
        $a.Versions['AZN-01'] = @{ TelemetryAndDiagnostics = '2.0.9.0'; LcmController = '30.2611.0.1530' }
        $a.Versions['AZN-02'] = @{ TelemetryAndDiagnostics = '2.0.58.0'; LcmController = '30.2611.0.1530' }
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $run '15.3').Result | Should -Be 'OK'
        @($a.Requests) | Should -Be @('PUT device', 'PUT device', 'POST raise AZN-01', 'PUT device again AZN-01', 'PUT cluster', 'PUT settings')
        $a.Raise.Body | Should -Be '{"extensionTargets":{"Example.Publisher.TelemetryAndDiagnostics":{"targetVersion":"2.0.58.0"}}}'
        $all = Get-FormAll
        $all | Should -Match 'AZN-01 has TelemetryAndDiagnostics 2\.0\.9\.0, another server has 2\.0\.58\.0: Azure raises it now'
        $all | Should -Match 'AZN-01: TelemetryAndDiagnostics 2\.0\.9\.0 \(Updating\), 2\.0\.58\.0 is wanted'
        @(Get-HVLineMatch 'No server has an older version of an extension than another server\.').Count | Should -Be 1
        Reset-FormTwo
        $even = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $even '15.3').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests | Where-Object { $_ -like 'POST*' }).Count | Should -Be 0
        Reset-FormTwo
        $global:HVForm.Azure.Versions['AZN-02'] = @{ EdgeRemoteSupport = '1.0.12.0' }
        $global:HVForm.Azure.Versions['AZN-01'] = @{ EdgeRemoteSupport = '1.0.13.2' }
        $global:HVForm.Azure.Raise.Fails = 'The agent of the machine did not answer.'
        $bad = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $bad '15.3').Result | Should -Be 'FAIL'
        (Get-FormRow $bad '15.3').Detail | Should -Match 'Azure did not raise the extensions of AZN-02 \(its words are above\): choose this step again'
        (Get-FormAll) | Should -Match "Azure's answer for AZN-02: The agent of the machine did not answer\."
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device', 'PUT device', 'POST raise AZN-02')
        Reset-FormTwo
        $script:FormWatch.Extensions = 2
        $global:HVForm.Azure.Versions['AZN-01'] = @{ LcmController = '30.2611.0.1530' }
        $global:HVForm.Azure.Raise.Looks = 9
        $slow = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
        "$($slow.Result): $($slow.Detail)" | Should -Match '^FAIL: .*the servers have different versions of an extension after 2 minutes still'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device', 'PUT device', 'POST raise AZN-02')
    }

    # Given two servers whose extensions have one version, while Azure Local's record of the first one still shows an
    # older one, as it does after a raise until somebody writes it; When task 15.3 runs; Then the record of that server
    # alone is written again, once, with the network ports that it holds, no extension is touched, the task waits until
    # Azure has written it and it shows the version, and only then sends the plan; a write that Azure ends badly stops the
    # task with Azure's words, also when the record shows the version by then, and a record that still shows the old one ends
    # it when the minutes are over, each time after one write and with no plan sent; So that Azure's validation reads what is installed; As measured by the
    # requests in their order, the body of the one that writes, the lines and the rows.
    It 'S-FORM-33: a record of a server that is older than its extensions is written again before the plan is sent' {
        $even = @{ TelemetryAndDiagnostics = '2.0.58.0' }
        $late = @{ Shown = @{ TelemetryAndDiagnostics = '2.0.56.0' }; Written = $false }
        $a = $global:HVForm.Azure
        $a.Versions = @{ 'AZN-01' = @{} + $even; 'AZN-02' = @{} + $even }
        $a.Late['AZN-01'] = @{} + $late
        $a.Again.Steps = 'Updating none', 'Updating', 'Succeeded none'
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $run '15.3').Result | Should -Be 'OK'
        @($a.Requests) | Should -Be @('PUT device', 'PUT device', 'PUT device again AZN-01', 'PUT cluster', 'PUT settings')
        $a.Again.Body | Should -Be ('{"kind":"HCI","properties":{"deviceConfiguration":{"nicDetails":[{"adapterName":"SLOT 1 Port 2",' +
            '"ip4Address":"of AZN-01","dnsServers":["10.10.50.2"]}]}}}')
        $all = Get-FormAll
        $all | Should -Match "Azure Local's record of AZN-01 is older than its extensions: it is written again, with what it holds"
        $row = 'AZN-01: TelemetryAndDiagnostics 2\.0\.58\.0 \(Succeeded\), 2\.0\.58\.0 is wanted; '
        $all | Should -Match "$($row)Azure Local's record of the server still shows 2\.0\.56\.0"
        $lines = ($global:HVLines -join ' ') -replace '\s+', ' '
        [regex]::Matches($lines, "$($row)Azure writes its record of the server").Count | Should -Be 2 -Because 'it is not at rest in two of the looks'
        [regex]::Matches($lines, "$($row)Azure Local's record of the server shows no version yet").Count | Should -Be 1
        @(Get-HVLineMatch 'No server has an older version of an extension than another server\.').Count | Should -Be 1
        $said = 'Azure did not write the record of AZN-01 \(its words are above\): choose this step again'
        $over = "Azure Local's record of a server does not show its extensions after 2 minutes still: choose this step again"
        foreach ($case in @(@('The record is locked.', 'Failed', $true, $said), @('The record is locked.', 'Failed', $false, $said),
                @('It was stopped.', 'Canceled', $false, $said), @('', '', $true, $over))) {
            Reset-FormTwo
            $script:FormWatch.Extensions = 2
            $a = $global:HVForm.Azure
            $a.Versions = @{ 'AZN-01' = @{} + $even; 'AZN-02' = @{} + $even }
            $a.Late['AZN-01'] = @{} + $late
            $a.Again.Fails, $a.Again.End, $a.Again.Stays = $case[0..2]
            $a.Again.Steps = @()
            $a.Again.Runs = 1
            $bad = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
            "$($bad.Result): $($bad.Detail)" | Should -Match "^FAIL: .*$($case[3])" -Because "$($case[1]), the old versions stay: $($case[2])"
            @($a.Requests) | Should -Be @('PUT device', 'PUT device', 'PUT device again AZN-01')
            if ($case[0]) { (Get-FormAll) | Should -Match "Azure's answer for AZN-01: $([regex]::Escape($case[0]))" }
        }
    }

    # Given two servers while Azure works by itself: it still installs an extension or writes the record of the server whose
    # record is old, it raises an extension of the second server while the first one is being raised, a read is not answered,
    # no record names one of the extensions, or one version is written in two ways; When task 15.3 runs; Then nothing is
    # asked while Azure works on that server; the first server is asked again, for the newer version, when it is done with
    # the first request, and each record is written once after that; a read that is not answered is said and done again, and
    # ends the task only when it stays so; what no record names is not waited for, and one version is not raised to itself;
    # So that what Azure does in the middle costs neither the plan nor half an hour; As measured by the requests in their
    # order, the look at which the record is written, the bodies and the rows.
    It 'S-FORM-36: nothing is asked while Azure works itself, a newer version is asked for again, a missed read is done again' {
        $even = @{ TelemetryAndDiagnostics = '2.0.58.0' }
        foreach ($case in 'Busy', 'Works', 'Never', 'Fails') {
            Reset-FormTwo
            $a = $global:HVForm.Azure
            $a.Versions = @{ 'AZN-01' = @{} + $even; 'AZN-02' = @{} + $even }
            $a.Late['AZN-01'] = @{ Shown = @{ TelemetryAndDiagnostics = '2.0.56.0' }; Written = $false }
            if ($case -in 'Busy', 'Works') { $a.Own.$case['AZN-01'] = 1 }
            if ($case -eq 'Never') { $a.Own.Never = @('EdgeRemoteSupport') }
            if ($case -eq 'Fails') { $a.Own.Fails = 2 }
            $row = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
            "$($row.Result)" | Should -Be 'OK' -Because $case
            @($a.Requests) | Should -Be @('PUT device', 'PUT device', 'PUT device again AZN-01', 'PUT cluster', 'PUT settings') -Because $case
            $a.Again.At | Should -Be $(if ($case -in 'Busy', 'Works') { 3 } else { 2 }) -Because "$($case): the look at which the record is read to be written"
        }
        @(Get-HVLineMatch 'Azure could not be read or asked \(Azure answered 503 to a read of the record\)').Count | Should -Be 2
        Reset-FormTwo
        $global:HVForm.Azure.Own.Fails = 99
        $gone = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
        "$($gone.Result): $($gone.Detail)" | Should -Match '^FAIL: .*Azure answered 503 to a read of the record'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device', 'PUT device')
        Reset-FormTwo
        $a = $global:HVForm.Azure
        $a.Versions = @{ 'AZN-01' = @{ TelemetryAndDiagnostics = '2.0.9.0'; LcmController = '30.2611.0' }
            'AZN-02' = @{ TelemetryAndDiagnostics = '2.0.58.0'; LcmController = '30.2611.0.0' } }
        $a.Raise.Quiet = 1
        $a.Raise.Looks = 2
        $a.Own.Turn = @{ Of = 'AZN-02'; At = 3; To = @{ TelemetryAndDiagnostics = '2.0.60.0' } }
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $run '15.3').Result | Should -Be 'OK'
        @($a.Requests) | Should -Be @('PUT device', 'PUT device', 'POST raise AZN-01', 'PUT device again AZN-02', 'POST raise AZN-01',
            'PUT device again AZN-01', 'PUT cluster', 'PUT settings')
        $a.Raise.Body | Should -Be '{"extensionTargets":{"Example.Publisher.TelemetryAndDiagnostics":{"targetVersion":"2.0.60.0"}}}'
        @(Get-HVLineMatch 'No server has an older version of an extension than another server\.').Count | Should -Be 1
        Reset-FormTwo
        $a = $global:HVForm.Azure
        $a.Versions = @{ 'AZN-01' = @{} + $even; 'AZN-02' = @{} + $even }
        $a.Late['AZN-01'] = @{ Shown = @{ TelemetryAndDiagnostics = '2.0.56.0' }; Written = $false }
        $a.Own.Turn = @{ Of = 'AZN-02'; At = 2; To = @{ TelemetryAndDiagnostics = '2.0.60.0' } }
        $twice = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $twice '15.3').Result | Should -Be 'OK'
        @($a.Requests) | Should -Be @('PUT device', 'PUT device', 'PUT device again AZN-01', 'POST raise AZN-01', 'PUT device again AZN-02',
            'PUT device again AZN-01', 'PUT cluster', 'PUT settings') -Because 'a record that was written before a raise is old after it'
    }

    # Given a validated plan of two servers, one of which got a newer extension from Azure since; When task 15.4 is answered
    # with the name of the cluster; Then the other server is raised and its record is written, and only then the plan is
    # sent for the deployment; and when the versions do not come together, nothing is sent; So that a deployment is not
    # refused for a version, from which step 15 has no way back to the validation; As measured by the requests in their
    # order and the rows.
    It 'S-FORM-39: the versions are brought together once more before the deployment is sent' {
        $a = $global:HVForm.Azure
        (Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3').Result | Should -Be 'OK'
        $a.Requests.Clear()
        $a.Versions['AZN-01'] = @{ LcmController = '30.2701.0.10' }
        (Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW' -Typed $script:Local) '15.4').Result | Should -Be 'OK'
        $vlans = 'VLAN 0 10.10.50.11 NIC1,NIC2', 'VLAN 0 10.10.50.12 NIC1,NIC2'
        @($a.Requests) | Should -Be (@('POST raise AZN-02', 'PUT device again AZN-02') + $vlans + @('PUT settings'))
        Reset-FormTwo
        $a = $global:HVForm.Azure
        (Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3').Result | Should -Be 'OK'
        $a.Requests.Clear()
        $a.Versions['AZN-01'] = @{ LcmController = '30.2701.0.10' }
        $a.Raise.Fails = 'The agent of the machine did not answer.'
        $row = Get-FormRow (Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW') '15.4'
        "$($row.Result): $($row.Detail)" | Should -Match '^FAIL: .*Azure did not raise the extensions of AZN-02'
        @($a.Requests) | Should -Be @('POST raise AZN-02')
        (Get-FormSent).deploymentMode | Should -Be 'Validate'
    }
}
