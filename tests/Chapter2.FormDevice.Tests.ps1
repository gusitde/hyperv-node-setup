# Step 15 of chapter 2, task 15.3 for real: the server is added to Azure Local (its device record), Azure installs
# its four extensions, and only then is the plan sent (S-FORM-23). The other scenarios of task 15.3 are in
# Chapter2.FormRun.Tests.ps1. The stand-ins are Helpers/Extra.Form.ps1 and Helpers/Extra.FormRun.ps1: no test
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
    function script:Invoke-FormValidate { return (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) }
    function script:Get-FormLooks {
        param([int]$From = 0)
        return @($global:HVLines | Select-Object -Skip $From | Where-Object { $_ -match '^INFO \d\d:\d\dZ extensions on AZN-01: ' })
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15, task 15.3: the server is added and its extensions are waited for' {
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

    # Given a server that Azure lists as registered and connected in the resource group, with its roles, the two
    # secrets and six free addresses, but with no device record and no extension of Azure Local (the registration
    # installs none); When task 15.3 runs; Then it asks Azure for no check of the server: in the order of Microsoft's
    # create-cluster template it adds the server (its device record, of the kind HCI with nothing set), notes it and
    # reads it back, waits until Azure lists its four extensions as Succeeded, writing one line with its time at
    # every look, and only then makes the empty record of the cluster and sends the settings in validate mode; a
    # device record that is there already is left as it is, and a second run whose extensions are in looks once; a
    # read of the extensions that fails is said with its time and looked at again; a device record that Azure took
    # but that is not there a minute later, an extension that failed (said with its server on a line of its own),
    # reads that fail as often in a row as the wait allows, or four that are not in after the minutes of the wait,
    # fail the task before the cluster is made, with a fixed reason that fits one line of the console; and the
    # Command line of its head names the server and the cluster, or says it in short words when names of 15
    # characters would run past the console; So that Azure's validation gets a plan that it takes, as soon as the
    # server is ready for it; As measured by the requests in their order, the body of the device record, the record
    # of what was made, the rows, the lines of the wait and their place before the record of the cluster, the length
    # of every FAIL and WARN line, and the Command line (both forms).
    It 'S-FORM-23: task 15.3 adds the server, waits for its four extensions, then begins the validation' {
        $run = Invoke-FormValidate
        (Get-FormRow $run '15.3').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device', 'PUT cluster', 'PUT settings')
        "$($global:HVForm.Azure.DeviceBody)" | Should -Be '{"kind":"HCI","properties":{}}'
        @(Get-HVGiven | Where-Object { $_.what -eq 'device' -and $_.where -eq 'machine AZN-01' }).Count | Should -Be 1
        $lines = @($global:HVLines)
        $made = [array]::IndexOf($lines, 'OK made: the device record of AZN-01: the server is added; Azure installs its extensions now')
        $looks = @(0..($lines.Count - 1) | Where-Object { $lines[$_] -match '^INFO \d\d:\d\dZ extensions on AZN-01: ' })
        $in = [array]::IndexOf($lines, "OK Azure's four extensions are installed on the server.")
        $cluster = [array]::IndexOf($lines, 'OK made: the record of the cluster AZL-NEW in Azure (empty until the deployment)')
        $looks.Count | Should -Be 2
        @($made, $in, $cluster | Where-Object { $_ -lt 0 }) | Should -BeNullOrEmpty -Because 'each of the three lines is there'
        ($made -lt $looks[0] -and $looks[-1] -lt $in -and $in -lt $cluster) | Should -BeTrue -Because 'device, wait, then the cluster'
        $lines[$looks[0]] | Should -Match 'extensions on AZN-01: LcmController Creating, DeviceManagementExtension not there'
        Set-HVFormRun
        $a = $global:HVForm.Azure; $a.Devices = @('AZN-01'); $a.Installing = $true; $a.ExtensionLag = 0; $before = $global:HVLines.Count
        $there = Invoke-FormValidate
        (Get-FormRow $there '15.3').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT cluster', 'PUT settings')
        @($global:HVLines | Where-Object { $_ -eq 'INFO is there already: the device record of AZN-01 in Azure' }).Count | Should -Be 1
        @(Get-FormLooks -From $before).Count | Should -Be 1
        Set-HVFormRun; $global:HVForm.Azure.ExtensionReadFails = 1
        (Get-FormRow (Invoke-FormValidate) '15.3').Result | Should -Be 'OK'
        $miss = '^WARN \d\d:\d\dZ Azure could not be read \(Azure answered 503 to a read of extensions\)'
        @($global:HVLines | Where-Object { $_ -match $miss }).Count | Should -Be 1
        Set-HVFormRun; $global:HVForm.Azure.DeviceTakes = $false
        (Get-FormRow (Invoke-FormValidate) '15.3').Detail | Should -Be 'no device record a minute later: choose this step again'
        @($global:HVLines | Where-Object { $_ -eq 'WARN no device record of AZN-01 a minute after Azure took it' }).Count | Should -Be 1
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device')
        Set-HVFormRun; $global:HVForm.Azure.ExtensionFails = 'DeviceManagementExtension'
        (Get-FormRow (Invoke-FormValidate) '15.3').Detail | Should -Be 'an extension did not install (see above): choose this step again'
        $said = 'WARN DeviceManagementExtension Failed on AZN-01: Azure shows why at the machine, under Extensions'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device')
        Set-HVFormRun; $script:FormWatch.Misses = 2; $global:HVForm.Azure.ExtensionReadFails = 2
        (Get-FormRow (Invoke-FormValidate) '15.3').Detail | Should -Be 'Azure could not be read 2 times in a row: choose this step again'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device')
        Set-HVFormRun; $script:FormWatch.Extensions = 2; $global:HVForm.Azure.ExtensionLag = 99; $before = $global:HVLines.Count
        (Get-FormRow (Invoke-FormValidate) '15.3').Detail | Should -Be 'the extensions are not in after 2 minutes: choose this step again'
        @(Get-FormLooks -From $before).Count | Should -Be 3 -Because 'a look at once, then one each minute for two minutes'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device')
        @($global:HVConsole | Where-Object { $_ -match '^  (FAIL|WARN)' -and $_.Length -gt 104 }) | Should -BeNullOrEmpty
        Mock Get-FormValidateLeftOut { '' }; Mock Get-FormPlanLines { @() }; Mock Test-ChapterTwoAzureWindow { $false }
        $named = @{ Data = @{ Place = $null }; What = @(); Ask = ''; Command = '' }; $null = Set-FormValidatePlan -Ctx @{} -Step $named
        $named.Command | Should -Be 'records of AZN-01 and AZL-NEW; VLANID 0 on storage ports; the plan to validate'
        Mock Get-FormPlace { @{ Servers = @(@{ name = 'AZN-01-ABCDEFGH' }); Cluster = 'AZL-NEW-ABCDEFG'; Subscription = '' } }
        $head = @{ Data = @{ Place = $null }; What = @(); Ask = ''; Command = '' }; $null = Set-FormValidatePlan -Ctx @{} -Step $head
        ('      Command: ' + $head.Command).Length | Should -BeLessOrEqual 104
        $head.Command | Should -Be 'records of the servers and the cluster; VLANID 0 on storage ports; the plan to validate'
    }
}
