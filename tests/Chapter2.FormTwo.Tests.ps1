# Step 15 of chapter 2 when two servers start the cluster: the witness and its key (S-FORM-27), the plan that Azure
# validates and deploys (S-FORM-28), what stops a plan of two servers before Azure is asked (S-FORM-29), and the
# extensions that must have one version on both (S-FORM-32), in Azure Local's record of each server too (S-FORM-33). The
# stand-ins are Helpers/Extra.Form.ps1, Extra.FormRun.ps1 and Extra.FormTwo.ps1: no test reaches a real cloud or a real
# server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Deploy = 'Deploy-Account-Pw-9$'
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
    # The world again from its start. -Bare: task 15.2 has not run.
    function script:Reset-FormTwo {
        param([switch]$Bare)
        Set-HVForm
        Set-HVFormRun
        Set-HVFormTwo -Bare:$Bare
        $global:HVLines.Clear()
        $global:HVPrompts.Clear()
    }
    # One value of the parameters file changed: the section, the key and the value.
    function script:Set-FormAnswer {
        param([string]$Section, [string]$Key, $Value)
        $file = Read-ChapterTwoParameters
        $file.$Section | Add-Member -NotePropertyName $Key -NotePropertyValue $Value -Force
        Save-ChapterTwoParameters -Sections ([ordered]@{ $Section = $file.$Section })
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15 with two servers at the start' {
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

    # Given a plan that starts with two servers, both registered and connected, and neither vault, role nor storage
    # account; When tasks 15.1 and 15.2 run and their questions are answered with yes; Then the password of the local
    # administrator is proven on both servers, each server's identity gets its three roles and the service its one,
    # the storage account of the plan is made as Microsoft's template makes it (StorageV2, Standard_LRS, HTTPS
    # alone, TLS 1.2, its key allowed), its first key goes into the vault in base64 as the third secret, the account
    # is in the record, and no key and no password is on the screen; and a second run makes nothing twice; So that
    # two servers find their witness in Azure before the deployment asks for it; As measured by the request, the
    # secrets, the roles, the record, the rows and the text.
    It 'S-FORM-27: task 15.2 makes the witness of two servers and puts its key into the vault as the third secret' {
        Reset-FormTwo -Bare
        $run = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        $good = 'the vault, 3 secrets and the witness are read back; every role is held (3 per server)'
        "$((Get-FormRow $run '15.2').Result)|$((Get-FormRow $run '15.2').Detail)" | Should -Be "OK|$good"
        $a = $global:HVForm.Azure
        @($a.Requests) | Should -Be @('PUT storage')
        $body = $a.Storage.Body | ConvertFrom-Json
        "$($body.location)|$($body.kind)|$($body.sku.name)" | Should -Be 'eastus|StorageV2|Standard_LRS'
        $p = $body.properties
        "$($p.supportsHttpsTrafficOnly)|$($p.minimumTlsVersion)|$($p.allowSharedKeyAccess)|$($p.allowBlobPublicAccess)" | Should -Be 'True|TLS1_2|True|False'
        @($a.Secrets.Keys | Sort-Object) | Should -Be @('AZL-NEW-AzureStackLCMUserCredential', 'AZL-NEW-LocalAdminCredential', 'AZL-NEW-WitnessStorageKey')
        $a.Secrets['AZL-NEW-WitnessStorageKey'] | Should -BeExactly $a.Storage.Key -Because 'the stand-in keeps a secret with its base64 taken off'
        foreach ($id in 1, 2) { @($a.Roles["aaaaaaaa-0000-0000-0000-00000000000$id"]).Count | Should -Be 3 -Because "server $id" }
        @($global:HVForm.Users | Select-Object -Unique) | Should -Be @('AZN-01\Administrator@10.10.50.11', 'AZN-02\Administrator@10.10.50.12')
        @(Get-HVGiven | Where-Object { $_.what -eq 'witness' -and $_.name -eq 'azlnewwitness' }).Count | Should -Be 1
        $all = Get-FormAll
        $all | Should -Match 'Make the vault and the witness of AZL-NEW, write 3 secrets and give the 4 roles in Azure\?'
        $all | Should -Match '- the storage account azlnewwitness, for the witness of the two servers: it is made now'
        foreach ($hidden in $a.Storage.Key, $script:Local, $script:Deploy) { $all | Should -Not -Match ([regex]::Escape($hidden)) }
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
        $a.Requests.Clear(); $a.Calls.Clear()
        $again = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Local
        (Get-FormRow $again '15.2').Result | Should -Be 'OK'
        @($a.Requests).Count | Should -Be 0
        @($a.Calls) | Should -Be @('secret AZL-NEW-LocalAdminCredential in azl-new-kv', 'secret AZL-NEW-AzureStackLCMUserCredential in azl-new-kv',
            'secret AZL-NEW-WitnessStorageKey in azl-new-kv')
        @($global:HVLines | Where-Object { $_ -eq 'INFO is there already: the storage account azlnewwitness' }).Count | Should -Be 1
    }

    # Given two servers with their roles, the three secrets, the storage account and two pairs of equal ports each;
    # When task 15.3 runs and its questions are answered with yes and Enter, and then task 15.4 with the name of the
    # cluster; Then the ports are read on both servers, the pair with the address of the server is proposed for
    # management and the faster pair for storage, the first storage port gets the first VLAN of the plan; both servers
    # are added to Azure before the cluster; the settings name both servers, the witness, the three secrets, two
    # groups of ports and two storage networks; and the deployment sends the same data again; So that Azure is asked
    # for the cluster that the plan describes; As measured by the prompts, the requests in their order, the settings
    # that were sent, and their equality in both modes.
    It 'S-FORM-28: tasks 15.3 and 15.4 send Azure a plan of two servers with its witness and its storage networks' {
        $run = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        "$((Get-FormRow $run '15.3').Result)|$((Get-FormRow $run '15.3').Detail)" | Should -Be "OK|Azure's validation of AZL-NEW: Succeeded, 2 part(s) reported"
        @($global:HVForm.Azure.Requests) | Should -Be @('PUT device', 'PUT device', 'PUT cluster', 'PUT settings')
        @($global:HVForm.Azure.Devices) | Should -Be @('AZN-01', 'AZN-02')
        @((Get-FormSent).arcNodeResourceIds | ForEach-Object { ($_ -split '/')[-1] }) | Should -Be @('AZN-01', 'AZN-02')
        $data = Get-FormData
        $c = $data.cluster
        $witness = "$($c.name)|$($c.witnessType)|$($c.witnessPath)|$($c.cloudAccountName)|$($c.azureServiceEndpoint)"
        $witness | Should -Be 'AZL-NEW|Cloud||azlnewwitness|core.windows.net'
        @($data.physicalNodes | ForEach-Object { "$($_.name)=$($_.ipv4Address)" }) | Should -Be @('AZN-01=10.10.50.11', 'AZN-02=10.10.50.12')
        $intent = { param($i) "$(@($i.trafficType) -join '+')=$(@($i.adapter) -join ',')|$($i.adapterPropertyOverrides.networkDirect)" }
        @($data.hostNetwork.intents | ForEach-Object { & $intent $_ }) |
            Should -Be @('Management+Compute=SLOT 1 Port 2,SLOT 1 Port 1|Disabled', 'Storage=NIC1,NIC2|Enabled')
        @($data.hostNetwork.storageNetworks | ForEach-Object { "$($_.networkAdapterName)=$($_.vlanId)" }) | Should -Be @('NIC1=813', 'NIC2=814')
        "$($data.hostNetwork.storageConnectivitySwitchless)|$($data.hostNetwork.enableStorageAutoIp)" | Should -Be 'False|True'
        $secrets = @($data.secrets | ForEach-Object { "$($_.eceSecretName)=$(($_.secretLocation -split '/')[-1])" })
        $secrets | Should -Be @('LocalAdminCredential=AZL-NEW-LocalAdminCredential',
            'AzureStackLCMUserCredential=AZL-NEW-AzureStackLCMUserCredential', 'WitnessStorageKey=AZL-NEW-WitnessStorageKey')
        $all = Get-FormAll
        $all | Should -Match 'Ports for storage, two \(the first on VLAN 813, the second on 814\) \[NIC1, NIC2\]'
        $all | Should -Match 'its witness: the storage account azlnewwitness; storage through switches, VLANs 813 and 814'
        @($global:HVLines | Where-Object { $_ -in 'INFO The ports of AZN-01:', 'INFO The ports of AZN-02:' }).Count | Should -Be 2
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
        $validated = $data | ConvertTo-Json -Depth 12 -Compress
        $deploy = Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW'
        (Get-FormRow $deploy '15.4').Result | Should -Be 'OK'
        (Get-FormSent).deploymentMode | Should -Be 'Deploy'
        (Get-FormData | ConvertTo-Json -Depth 12 -Compress) | Should -BeExactly $validated -Because 'not one value changes between the two'
    }

    # Given a plan of two servers and one thing that does not fit: three servers at the start, no name for the
    # witness, a direct cable for storage, one VLAN for both storage networks, a storage account that somebody else
    # holds, that refuses its key or that is not there, a port that the second server does not have or has with
    # another speed, or no pair of ports for storage; When task 15.2 or 15.3 is reached; Then it is left out or fails
    # with the thing and what sets it right, and no request reaches Azure; So that Azure is never asked for a cluster
    # of two that cannot stand; As measured by the rows and the requests.
    It 'S-FORM-29: what does not fit two servers stops tasks 15.2 and 15.3 before Azure is asked' {
        $two = 'a cluster that starts with two servers needs a witness, and task 9\.2 has not named its storage account yet'
        $left = @(@('cluster', 'serversAtStart', 3, 'forms a cluster from one server or from two, and the parameters start it with 3'),
            @('cluster', 'witness', '', $two),
            @('network', 'storageThroughSwitches', $false, 'storage through switches, and the parameters have a direct cable'),
            @('network', 'storageVlans', @(813, 813), 'does not hold two VLANs for storage yet: task 9\.2 asks it'),
            @('network', 'storageVlans', @(), 'two VLANs for storage'))
        foreach ($case in $left) {
            Reset-FormTwo
            Set-FormAnswer -Section $case[0] -Key $case[1] -Value $case[2]
            $row = Get-FormRow (Invoke-FormRun -Ids '15.3') '15.3'
            "$($row.Result): $($row.Detail)" | Should -Match "^SKIP: .*$($case[3])" -Because "$($case[1]) = $($case[2])"
            @($global:HVForm.Azure.Requests).Count | Should -Be 0
        }
        $wrong = @(@('State', 'taken', 'the name azlnewwitness is taken in Azure by another storage account'),
            @('Keys', $false, 'it refuses a call with its access key'),
            @('Closed', 'its public network access is off', 'cannot be the witness: its public network access is off'))
        foreach ($case in $wrong) {
            Reset-FormTwo
            $global:HVForm.Azure.Storage[$case[0]] = $case[1]
            $row = Get-FormRow (Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local) '15.2'
            "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: .*$($case[2])" -Because $case[0]
            @($global:HVForm.Azure.Calls).Count | Should -Be 0
        }
        Reset-FormTwo
        $global:HVForm.Azure.Storage.State = 'free'
        $gone = Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local
        (Get-FormRow $gone '15.3').Detail | Should -Match 'azlnewwitness is not there: task 15\.2 makes it'
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        foreach ($case in @(@('gone', 'on AZN-02, the server has no port named NIC2'), @('slow', 'they are not of the same kind and speed on every server'))) {
            Reset-FormTwo
            $ports = @($global:HVForm.PortsOf['10.10.50.12'])
            if ($case[0] -eq 'gone') { $ports = @($ports | Where-Object { $_.Name -ne 'NIC2' }) }
            else { foreach ($port in $ports[0, 1]) { $port.Speed = 10000000000 } }
            $global:HVForm.PortsOf['10.10.50.12'] = $ports
            $row = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', 'NIC1, NIC2', '' -Typed $script:Local) '15.3'
            "$($row.Result): $($row.Detail)" | Should -Match '^FAIL: no answer came for: Ports for storage' -Because 'no pair is proposed, and Enter cancels'
            (Get-FormAll) | Should -Match "'NIC1, NIC2' cannot be used: $($case[1])"
            @($global:HVForm.Azure.Requests).Count | Should -Be 0
        }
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
        @(Get-HVLineMatch 'Every server has the same version of each extension\.').Count | Should -Be 1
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
    # task with Azure's words, and a record that still shows the old version ends it when the minutes are over, each time
    # after one write and with no plan sent; So that Azure's validation reads what is installed; As measured by the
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
        @(Get-HVLineMatch 'Every server has the same version of each extension\.').Count | Should -Be 1
        foreach ($case in @(@('The record is locked.', 'Azure did not write the record of AZN-01 \(its words are above\): choose this step again'),
                @('', "Azure Local's record of a server does not show its extensions after 2 minutes still: choose this step again"))) {
            Reset-FormTwo
            $script:FormWatch.Extensions = 2
            $a = $global:HVForm.Azure
            $a.Versions = @{ 'AZN-01' = @{} + $even; 'AZN-02' = @{} + $even }
            $a.Late['AZN-01'] = @{} + $late
            $a.Again.Fails = $case[0]
            $a.Again.Stays = $true
            $bad = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
            "$($bad.Result): $($bad.Detail)" | Should -Match "^FAIL: .*$($case[1])"
            @($a.Requests) | Should -Be @('PUT device', 'PUT device', 'PUT device again AZN-01')
            if ($case[0]) { (Get-FormAll) | Should -Match "Azure's answer for AZN-01: The record is locked\." }
        }
    }
}
