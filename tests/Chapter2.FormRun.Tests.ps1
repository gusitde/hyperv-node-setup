# Step 15 of chapter 2, task 15.3 for real: Azure validates the plan (S-FORM-10 to S-FORM-14, S-FORM-23 and
# S-FORM-24). The stand-ins are
# Helpers/Extra.Form.ps1 and Helpers/Extra.FormRun.ps1: no test reaches a real cloud or a real server. Task 15.4
# is in Chapter2.FormDeploy.Tests.ps1. Fictional names only. ASCII only.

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

Describe 'Step 15, task 15.3: Azure validates the plan' {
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

    # Given a server that is registered and holds its roles, a vault with the two secrets, and six free addresses;
    # When task 15.3 runs, its question is answered with yes and both questions about the ports with Enter; Then
    # the ports are read on the server and the two equal ones are kept in the parameters file, the server is added
    # (its device record), the record of the cluster is made and noted, the settings are sent in validate mode in the
    # shape of Microsoft's template (one server, no witness, no storage ports, the two secrets by name), each part
    # that Azure reports is shown, and the row says that Azure's validation succeeded; So that the plan is proven by
    # Azure before anything is formed; As measured by the requests, the settings that were sent, the file and the row.
    It 'S-FORM-10: task 15.3 asks the ports, sends the plan in validate mode and shows what Azure reports' {
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $run '15.3').Result | Should -Be 'OK'
        (Get-FormRow $run '15.3').Detail | Should -Be "Azure's validation of AZL-NEW: Succeeded, 2 part(s) reported"
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device', 'PUT cluster', 'PUT settings')
        $sent = Get-FormSent
        $sent.deploymentMode | Should -Be 'Validate'
        @($sent.arcNodeResourceIds).Count | Should -Be 1
        @($sent.arcNodeResourceIds)[0] | Should -Match '/providers/Microsoft\.HybridCompute/machines/AZN-01$'
        $data = Get-FormData
        "$($data.cluster.name)|$($data.cluster.witnessType)|$($data.storage.configurationMode)" | Should -Be 'AZL-NEW||Express'
        "$($data.namingPrefix)|$($data.domainFqdn)|$($data.adouPath)" | Should -Be 'azlnew|corp.example|OU=AZL-NEW,OU=Servers,DC=corp,DC=example'
        "$(@($data.physicalNodes)[0].name)|$(@($data.physicalNodes)[0].ipv4Address)" | Should -Be 'AZN-01|10.10.50.11'
        $net = @($data.infrastructureNetwork)[0]
        "$($net.subnetMask)|$($net.gateway)|$(@($net.dnsServers) -join ',')|$($net.useDhcp)" | Should -Be '255.255.255.0|10.10.50.1|10.10.50.2,10.10.50.3|False'
        "$(@($net.ipPools)[0].startingAddress)-$(@($net.ipPools)[0].endingAddress)" | Should -Be '10.10.50.60-10.10.50.65'
        @($data.hostNetwork.intents).Count | Should -Be 1
        $intent = @($data.hostNetwork.intents)[0]
        "$(@($intent.trafficType) -join ',')|$(@($intent.adapter) -join ',')" | Should -Be 'Management,Compute|NIC1,NIC2'
        "$($intent.overrideAdapterProperty)|$($intent.adapterPropertyOverrides.networkDirect)" | Should -Be 'True|Disabled'
        "$($global:HVForm.Azure.Settings.Body)" | Should -Match '"storageNetworks":\[\],"storageConnectivitySwitchless":false'
        @($data.secrets | ForEach-Object { "$($_.eceSecretName)=$($_.secretLocation)" }) | Should -Be @(
            'LocalAdminCredential=https://azl-new-kv.vault.azure.net/secrets/AZL-NEW-LocalAdminCredential',
            'AzureStackLCMUserCredential=https://azl-new-kv.vault.azure.net/secrets/AZL-NEW-AzureStackLCMUserCredential')
        "$($data.optionalServices.customLocation)|$($data.securitySettings.bitlockerBootVolume)" | Should -Be 'azl-new-cl|True'
        "$($global:HVForm.Azure.ClusterBody)" | Should -Match '"type":"SystemAssigned"'
        @((Read-ChapterTwoParameters).deployment.managementPorts) | Should -Be @('NIC1', 'NIC2')
        @(Get-HVGiven | Where-Object { $_.what -eq 'cluster' -and $_.name -eq 'AZL-NEW' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO Ports: management and the VMs on NIC1, NIC2; storage: none for now.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO Azure: Check the directory: InProgress' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO Azure: Check the directory: Success' }).Count | Should -Be 1
        $all = Get-FormAll
        $all | Should -Match 'Let Azure validate the plan for AZL-NEW\?'
        $all | Should -Match 'Ports for management and the VMs \[NIC1, NIC2\]'
        $all | Should -Not -Match ([regex]::Escape($script:Local))
        "$($global:HVForm.Azure.Settings.Body)" | Should -Not -Match ([regex]::Escape($script:Local))
    }

    # Given one thing that a deployment needs and that is missing: a free address, a role or a secret; When task
    # 15.3 runs; Then it fails with the thing and the task that mends it, and no request reaches Azure; So that
    # Azure's validation is not started on a plan that it would refuse late; As measured by the rows and the
    # requests.
    It 'S-FORM-11: an address in use, a missing role or a missing secret stops task 15.3 before Azure is asked' {
        $global:HVForm.Used = @('10.10.50.62')
        $used = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $used '15.3').Result | Should -Be 'FAIL'
        $want = 'in use: 10\.10\.50\.62\. The addresses for the cluster''s services \(10\.10\.50\.60 to 10\.10\.50\.65\) must be free: task 9\.2 names others'
        (Get-FormRow $used '15.3').Detail | Should -Match $want
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        $global:HVForm.Used = @()
        $global:HVForm.Azure.Roles["$($global:HVForm.Azure.Service)"] = @()
        $role = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $role '15.3').Detail | Should -Match '1 role\(s\) of the deployment are not held on \S+ yet: task 15\.2 gives them'
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        Set-HVFormRun
        $global:HVForm.Azure.Named = @('AZL-NEW-LocalAdminCredential')
        $secret = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        $want = 'the vault azl-new-kv does not hold the secret AZL-NEW-AzureStackLCMUserCredential: task 15\.2 writes it'
        (Get-FormRow $secret '15.3').Detail | Should -Match $want
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
    }

    # Given a plan that Azure refuses in a part of its validation, or a request for the settings that Azure does not
    # take; When task 15.3 runs; Then a part that failed is shown with Azure's own words and the row fails with the
    # number of failed parts, and a refused request fails the task with Azure's words; So that the person reads
    # Azure's reason at the console and nothing is formed; As measured by the rows and the lines.
    It 'S-FORM-12: what Azure refuses is shown in its own words: a part of the validation, or the request' {
        $a = $global:HVForm.Azure
        $bad = @{ name = 'Check the directory'; status = 'Error'; exception = @('The unit was not found by the deployment account.') }
        $port = @{ name = 'Check the ports'; status = 'Error'; exception = @('Port 2 has no link.') }
        $a.Script.Validate = @(@{ State = 'InProgress'; Parts = @(@{ name = 'Check the network'; status = 'Success' }) },
            @{ State = 'Failed'; Parts = @(@{ name = 'Check the network'; status = 'Error'; steps = @($port) }, $bad) })
        $a.Why = 'The validation failed.'
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $run '15.3').Result | Should -Be 'FAIL'
        (Get-FormRow $run '15.3').Detail | Should -Match "Azure's validation ended as Failed: 2 part\(s\) failed, Azure's own words are above"
        @($global:HVLines | Where-Object { $_ -eq 'WARN Azure: Check the directory: Error' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'WARN Check the directory: The unit was not found by the deployment account.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'WARN Azure: Check the ports: Error' }).Count | Should -Be 1 -Because 'a failed part of a part is shown'
        @($global:HVLines | Where-Object { $_ -eq 'WARN Check the ports: Port 2 has no link.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq "WARN Azure's answer to the request: The validation failed." }).Count | Should -Be 1
        Set-HVFormRun
        $global:HVForm.Azure.Refuse = 'settings'
        $no = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $no '15.3').Detail | Should -Match 'Azure did not take the plan for validation \(it answered 409\): The request was refused'
    }

    # Given ports that are named by the person; When a name is wrong, the question is asked again with the reason;
    # and when two ports for storage are named, the settings carry a storage group with two networks on the VLANs
    # that Azure Local proposes, through switches; and a later run proposes what was answered; So that the cluster
    # uses the ports that are cabled for it; As measured by the prompts and the settings that were sent.
    It 'S-FORM-13: a wrong port is asked again; named storage ports become a storage group with two networks' {
        $global:HVForm.Ports += @{ Name = 'SLOT 2 Port 1'; Kind = 'Example 25Gb Card'; Up = $true; Speed = 25000000000; Addresses = @() }
        $global:HVForm.Ports += @{ Name = 'SLOT 2 Port 2'; Kind = 'Example 25Gb Card #2'; Up = $true; Speed = 25000000000; Addresses = @() }
        $answers = 'y', 'NIC9', 'SLOT 1 Port 1, NIC1', 'nic1', 'NIC1, NIC2', 'slot 2 port 1', 'slot 2 port 1, SLOT 2 Port 2'
        $run = Invoke-FormRun -Ids '15.3' -Answers $answers -Typed $script:Local
        (Get-FormRow $run '15.3').Result | Should -Be 'OK'
        $all = Get-FormAll
        $all | Should -Match "'NIC9' cannot be used: the server has no port named NIC9\."
        $all | Should -Match "'SLOT 1 Port 1, NIC1' cannot be used: the ports are not of the same kind and speed"
        $all | Should -Match "'NIC1, NIC2' cannot be used: the port NIC1 carries management and the VMs already\."
        $all | Should -Match "'slot 2 port 1' cannot be used: storage takes two ports\."
        $ask = @{ Ports = $global:HVForm.Ports; For = 'management'; Address = '10.10.50.11' }
        (Get-FormPortsDoubt @ask -Names 'NIC2') | Should -Be 'none of them holds the address of the server (10.10.50.11)'
        (Get-FormPortsDoubt @ask -Names 'NIC1', 'SLOT 1 Port 2') | Should -Be 'the port SLOT 1 Port 2 has no link'
        $data = Get-FormData
        @($data.hostNetwork.intents | ForEach-Object { "$($_.name)=$(@($_.adapter) -join ',')" }) | Should -Be @(
            'Compute_Management=NIC1', 'Storage=SLOT 2 Port 1,SLOT 2 Port 2')
        @($data.hostNetwork.storageNetworks | ForEach-Object { "$($_.name)|$($_.networkAdapterName)|$($_.vlanId)" }) | Should -Be @(
            'StorageNetwork1|SLOT 2 Port 1|711', 'StorageNetwork2|SLOT 2 Port 2|712')
        $data.hostNetwork.storageConnectivitySwitchless | Should -Be $false
        $line = 'INFO Ports: management and the VMs on NIC1; storage: SLOT 2 Port 1, SLOT 2 Port 2, VLANs 711 and 712.'
        @($global:HVLines | Where-Object { $_ -like $line }).Count | Should -Be 1
        Set-HVFormSettings -Mode 'Validate' -State 'Failed'
        $global:HVPrompts.Clear()
        $null = Invoke-FormRun -Ids '15.3' -Answers 'y', '', 'none' -Typed $script:Local
        (@($global:HVPrompts) -join "`n") | Should -Match 'Ports for management and the VMs \[NIC1\]'
        (@($global:HVPrompts) -join "`n") | Should -Match 'Ports for storage, through switches \(two\), or none \[SLOT 2 Port 1, SLOT 2 Port 2\]'
        @((Get-FormData).hostNetwork.storageNetworks).Count | Should -Be 0
    }

    # Given what Azure holds already: a plan in deploy mode, a plan that passed, a validation that runs, or one
    # that does not end in the time of this window; When task 15.3 is reached; Then a plan in deploy mode leaves the
    # task out, a plan that passed is validated again only after a yes (a no lets the next task go on), a running
    # validation is watched and nothing is sent, and a validation that has not ended is never taken for one that
    # passed; and a plan of two servers at the start is left out; So that a second run is safe and says where Azure
    # stands; As measured by the rows and the requests.
    It 'S-FORM-14: task 15.3 reads where Azure stands: deploy mode, a plan that passed, a validation that runs or does not end' {
        Set-HVFormSettings -Mode 'Deploy' -State 'InProgress'
        $deploy = Invoke-FormRun -Ids '15.3'
        (Get-FormRow $deploy '15.3').Result | Should -Be 'SKIP'
        (Get-FormRow $deploy '15.3').Detail | Should -Be 'Azure took the plan of AZL-NEW for the deployment already (it says InProgress): task 15.4 goes on'
        Set-HVFormSettings -Mode 'Validate' -State 'Succeeded'
        $again = Invoke-FormRun -Ids '15.3' -Answers 'n'
        (Get-FormRow $again '15.3').Result | Should -Be 'SKIP'
        (Get-FormAll) | Should -Match 'Azure validated a plan for AZL-NEW already\. Validate again \(about 20 minutes\)\?'
        Set-HVFormSettings -Mode 'Validate' -State 'InProgress'
        $still = @{ State = 'InProgress'; Parts = @() }
        $global:HVForm.Azure.Settings.Left = @($still, $still) + @($global:HVForm.Azure.Script.Validate)
        $runs = Invoke-FormRun -Ids '15.3' -Answers 'y'
        (Get-FormRow $runs '15.3').Result | Should -Be 'OK'
        (Get-FormRow $runs '15.3').Detail | Should -Be "Azure's validation of AZL-NEW: Succeeded, 2 part(s) reported"
        $line = 'INFO A validation of AZL-NEW runs in Azure already (it says InProgress): nothing is sent*'
        @($global:HVLines | Where-Object { $_ -like $line }).Count | Should -Be 1
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        Set-HVFormRun
        $script:FormWatch.Validate = 3
        $global:HVForm.Azure.Script.Validate = @(@{ State = 'InProgress'; Parts = @() })
        $late = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $late '15.3').Result | Should -Be 'FAIL'
        $want = "Azure's validation has not ended after 3 minutes here \(it says InProgress\): choose this step again, the task goes on watching"
        (Get-FormRow $late '15.3').Detail | Should -Match $want
        Set-HVPlanFile -Servers 2
        $file = Read-ChapterTwoParameters
        $file.cluster.serversAtStart = 2
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $file.cluster })
        $two = Invoke-FormRun -Ids '15.3'
        (Get-FormRow $two '15.3').Result | Should -Be 'SKIP'
        (Get-FormRow $two '15.3').Detail | Should -Match 'this version forms a cluster from one server, and the parameters start it with 2'
    }

    # Given a server that Azure lists as registered and connected in the resource group, with its roles, the two
    # secrets and six free addresses, but with no device record and no extension of Azure Local (the registration
    # installs none); When task 15.3 runs; Then it asks Azure for no check of the server: in the order of Microsoft's
    # create-cluster template it adds the server (its device record, of the kind HCI with nothing set), notes it and
    # reads it back, waits until Azure lists its four extensions as Succeeded, writing one line with its time at
    # every look, and only then makes the empty record of the cluster and sends the settings in validate mode; a
    # device record that is there already is left as it is, and a second run whose extensions are in looks once; a
    # device record that Azure took but that is not there a minute later, an extension that failed, or four that are
    # not in after the minutes of the wait, fail the task before the cluster is made, with a reason that fits one
    # line of the console; and the Command line of
    # its head names the server and the cluster, or says it in short words when names of 15 characters would run past
    # the console; So that Azure's validation gets a plan that it takes, as soon as the server is ready for it; As
    # measured by the requests in their order, the body of the device record, the record of what was made, the rows,
    # the lines of the wait and their place before the record of the cluster, and the Command line (both forms).
    It 'S-FORM-23: task 15.3 adds the server, waits for its four extensions, then begins the validation' {
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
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
        $there = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $there '15.3').Result | Should -Be 'OK'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT cluster', 'PUT settings')
        @($global:HVLines | Where-Object { $_ -eq 'INFO is there already: the device record of AZN-01 in Azure' }).Count | Should -Be 1
        @($global:HVLines | Select-Object -Skip $before | Where-Object { $_ -match '^INFO \d\d:\d\dZ extensions on AZN-01: ' }).Count | Should -Be 1
        Set-HVFormRun; $global:HVForm.Azure.DeviceTakes = $false
        $gone = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $gone '15.3').Result | Should -Be 'FAIL'
        (Get-FormRow $gone '15.3').Detail | Should -Match 'no device record of AZN-01 a minute later: try this step again'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device')
        Set-HVFormRun; $global:HVForm.Azure.ExtensionFails = 'EdgeRemoteSupport'
        $failed = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $failed '15.3').Result | Should -Be 'FAIL'
        (Get-FormRow $failed '15.3').Detail | Should -Be 'EdgeRemoteSupport failed on AZN-01: see its Extensions in Azure'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device')
        Set-HVFormRun; $script:FormWatch.Extensions = 2; $global:HVForm.Azure.ExtensionLag = 99
        $late = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $late '15.3').Detail | Should -Be 'the four extensions are not in after 2 minutes: try this step again'
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device')
        @($global:HVConsole | Where-Object { $_ -like '  FAIL*' -and $_.Length -gt 104 }) | Should -BeNullOrEmpty
        # the Command line of the head names the server and the cluster, and never runs past the console with long names
        Mock Get-FormValidateLeftOut { '' }; Mock Get-FormPlanLines { @() }; Mock Test-ChapterTwoAzureWindow { $false }
        $named = @{ Data = @{ Place = $null }; What = @(); Ask = ''; Command = '' }; $null = Set-FormValidatePlan -Ctx @{} -Step $named
        $named.Command | Should -Be 'the device record of AZN-01, the record of AZL-NEW, its settings in validate mode'
        Mock Get-FormPlace { @{ Servers = @(@{ name = 'AZN-01-ABCDEFGH' }); Cluster = 'AZL-NEW-ABCDEFG'; Subscription = '' } }
        $head = @{ Data = @{ Place = $null }; What = @(); Ask = ''; Command = '' }; $null = Set-FormValidatePlan -Ctx @{} -Step $head
        ('      Command: ' + $head.Command).Length | Should -BeLessOrEqual 104
        $head.Command | Should -Be 'the device record of each server, the cluster record, its settings in validate mode'
    }

    # Given a validation that Azure reports over three looks, the second of which changes nothing; When task 15.3
    # watches it; Then every look writes one line with its time in UTC, the minute of the watch, what Azure says of
    # the run, how many of its parts are done and which run now, besides the line of each part whose state changed;
    # So that the person sees at every minute what Azure does, and no minute of the watch passes without a line; As
    # measured by the lines of the looks, in their order, and the length of every line.
    It 'S-FORM-24: every look of the watch writes a line with its time, what Azure says and how far its parts are' {
        $net = @{ name = 'Check the network'; status = 'Success' }
        $dir = @{ name = 'Check the directory'; status = 'InProgress' }
        $end = @{ State = 'Succeeded'; Parts = @($net, @{ name = 'Check the directory'; status = 'Success' }) }
        $global:HVForm.Azure.Script.Validate = @(@{ State = 'InProgress'; Parts = @($net, $dir) }, @{ State = 'InProgress'; Parts = @($net, $dir) }, $end)
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $run '15.3').Result | Should -Be 'OK'
        $looks = @($global:HVLines | Where-Object { $_ -match '^INFO \d\d:\d\dZ minute \d+: ' } | ForEach-Object { $_ -replace '^INFO \d\d:\d\dZ ', '' })
        $looks | Should -Be @('minute 1: Azure says InProgress; 1 of 2 parts done; now: Check the directory',
            'minute 2: Azure says InProgress; 1 of 2 parts done; now: Check the directory', 'minute 3: Azure says Succeeded; 2 of 2 parts done')
        @($global:HVLines | Where-Object { $_ -eq 'INFO Azure: Check the directory: InProgress' }).Count | Should -Be 1
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }
}
