# Step 15 of chapter 2 when two servers start the cluster: the witness and its key (S-FORM-27), the plan that Azure
# validates and deploys (S-FORM-28), what stops a plan of two servers before Azure is asked (S-FORM-29, S-FORM-34), a
# witness that does not work (S-FORM-40, S-FORM-38). The extensions that must have one version on both are in
# Chapter2.FormAlike.Tests.ps1. The stand-ins are Helpers/Extra.Form.ps1, Extra.FormRun.ps1 and Extra.FormTwo.ps1: no test
# reaches a real cloud or a real server. Fictional names only. ASCII only.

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
        $p.publicNetworkAccess | Should -Be 'Enabled' -Because 'the servers reach their witness over the internet'
        $a.Storage.Late | Should -BeLessThan 1 -Because 'the task waits until Azure says that the account is ready'
        @($a.Secrets.Keys | Sort-Object) | Should -Be @('AZL-NEW-AzureStackLCMUserCredential', 'AZL-NEW-LocalAdminCredential', 'AZL-NEW-WitnessStorageKey')
        $a.Secrets['AZL-NEW-WitnessStorageKey'] | Should -BeExactly $a.Storage.Key -Because 'the stand-in keeps a secret with its base64 taken off'
        foreach ($id in 1, 2) { @($a.Roles["aaaaaaaa-0000-0000-0000-00000000000$id"]).Count | Should -Be 3 -Because "server $id" }
        @($global:HVForm.Users | Select-Object -Unique) | Should -Be @('AZN-01\Administrator@10.10.50.11', 'AZN-02\Administrator@10.10.50.12')
        @(Get-HVGiven | Where-Object { $_.what -eq 'witness' -and $_.name -eq 'azlnewwitness' }).Count | Should -Be 1
        $all = Get-FormAll
        $all | Should -Match 'Make the vault and the witness of AZL-NEW, write 3 secrets and give the 4 roles in Azure\?'
        $all | Should -Match '- the storage account azlnewwitness, for the witness of the two servers: it is made now'
        foreach ($hidden in $a.Storage.Key, $script:Local, $script:Deploy) {
            $coded = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($hidden))
            foreach ($text in $hidden, $coded) { $all | Should -Not -Match ([regex]::Escape($text)) }
        }
        $secret = Get-FormWitnessSecret -Place (Get-FormPlace)
        (New-Object System.Management.Automation.PSCredential('key', $secret)).GetNetworkCredential().Password |
            Should -BeExactly 'UzNjcmV0LVN0b3JhZ2UtS2V5LW9mLXRoZS13aXRuZXNzPT0=' -Because 'base64 of the key in UTF-8'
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
        @($data.hostNetwork.intents | ForEach-Object { "$($_.adapterPropertyOverrides.networkDirectTechnology)" }) | Should -Be @('', 'RoCEv2')
        $secrets = @($data.secrets | ForEach-Object { "$($_.eceSecretName)=$(($_.secretLocation -split '/')[-1])" })
        $secrets | Should -Be @('LocalAdminCredential=AZL-NEW-LocalAdminCredential',
            'AzureStackLCMUserCredential=AZL-NEW-AzureStackLCMUserCredential', 'WitnessStorageKey=AZL-NEW-WitnessStorageKey')
        $all = Get-FormAll
        $all | Should -Match 'Ports for storage, two \(the first on VLAN 813, the second on 814\) \[NIC1, NIC2\]'
        $all | Should -Match 'its witness: the storage account azlnewwitness; storage through switches, VLANs 813 and 814'
        @($global:HVLines | Where-Object { $_ -in 'INFO The ports of AZN-01:', 'INFO The ports of AZN-02:' }).Count | Should -Be 2
        foreach ($name in 'AZN-01', 'AZN-02') { $all | Should -Match "extensions on $($name): LcmController Succeeded, " }
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
        $validated = $data | ConvertTo-Json -Depth 12 -Compress
        $global:HVForm.Azure.Nulls = $true
        $deploy = Invoke-FormRun -Ids '15.4' -Answers 'AZL-NEW' -Typed $script:Local
        (Get-FormRow $deploy '15.4').Result | Should -Be 'OK'
        (Get-FormSent).deploymentMode | Should -Be 'Deploy'
        $kept = Get-FormData
        (@($kept.hostNetwork.storageNetworks)[0].PSObject.Properties.Name) | Should -Not -Contain 'storageAdapterIPInfo'
        ($kept | ConvertTo-Json -Depth 12 -Compress) | Should -BeExactly $validated -Because 'not one value changes, also when Azure answers a null'
        $all = Get-FormAll
        $all | Should -Match 'its witness: the storage account azlnewwitness; storage: NIC1 on VLAN 813, NIC2 on VLAN 814'
        $all | Should -Match 'Form the cluster AZL-NEW now\? Its servers and their data drives then belong to it\.'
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
        foreach ($case in @(@('State', 'free', 'azlnewwitness is not there: task 15\.2 makes it'), @('Keys', $false, $wrong[1][2]), $wrong[2],
                @('secret', '', 'does not hold the secret AZL-NEW-WitnessStorageKey: task 15\.2 writes it'))) {
            Reset-FormTwo
            if ($case[0] -eq 'secret') { $global:HVForm.Azure.Named = @($global:HVForm.Azure.Named | Where-Object { $_ -notmatch 'Witness' }) }
            else { $global:HVForm.Azure.Storage[$case[0]] = $case[1] }
            $row = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'y', '', '' -Typed $script:Local) '15.3'
            "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: .*$($case[2])"
            @($global:HVForm.Azure.Requests).Count | Should -Be 0
        }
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

    # Given a storage account for the witness that Azure takes and does not get ready, and one whose keys arrive as an
    # answer that is cut off; When task 15.2 runs; Then the first fails after three minutes with what Azure said last, and
    # the second fails with words that hold neither the key nor a part of it; no secret of the witness is written; So that a
    # person knows what to mend, and a key never reaches the screen or a log; As measured by the rows, the text on the
    # screen and the calls.
    It 'S-FORM-40: a witness that is not ready says why, and a key that cannot be read is not shown' {
        $typed = $script:Deploy, $script:Deploy, $script:Local
        Reset-FormTwo -Bare
        $global:HVForm.Azure.Storage.Late = 99
        $row = Get-FormRow (Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $typed) '15.2'
        $why = 'azlnewwitness is not ready 3 minutes after Azure took it \(Azure answered 404 to a question about the account\)'
        "$($row.Result): $($row.Detail)" | Should -Match "^FAIL: .*$why"
        Reset-FormTwo -Bare
        $global:HVForm.Azure.Storage.Cut = $true
        $cut = Get-FormRow (Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $typed) '15.2'
        $want = 'Azure gives no value that can be read for the access key of the storage account azlnewwitness'
        "$($cut.Result): $($cut.Detail)" | Should -Match "^FAIL: .*$want"
        "$($cut.Detail) $(Get-FormAll)" | Should -Not -Match 'S3cret'
        @($global:HVForm.Azure.Calls | Where-Object { $_ -match 'Witness' }).Count | Should -Be 0
    }

    # Given two servers of which one port got an address by DHCP: a port for storage of the second server, or the second
    # management port of the first one; When task 15.3 reads the ports; Then the pair with that port is not proposed, and a
    # line says which port of which server holds which address and how it is taken away; the same names typed by hand are
    # refused with the same words; no request reaches Azure; and an address that Windows gives itself is no reason; So that
    # Azure's own check does not refuse the plan twenty minutes later; As measured by the lines, the prompts and the
    # requests.
    It 'S-FORM-34: a port that got an address by DHCP is not proposed, and is refused when it is typed' {
        $storage = @{ On = '10.10.50.12'; Port = 1; Of = 'NIC2'; Names = 'NIC1, NIC2'; Said = 'on AZN-02'; Answers = 'y', '', 'NIC1, NIC2', '' }
        $second = @{ On = '10.10.50.11'; Port = 2; Of = 'SLOT 1 Port 1'; Names = 'SLOT 1 Port 2, SLOT 1 Port 1'; Said = 'on AZN-01'
            Answers = 'y', 'SLOT 1 Port 2, SLOT 1 Port 1', '' }
        foreach ($case in $storage, $second) {
            Reset-FormTwo
            $global:HVForm.PortsOf[$case.On][$case.Port].Addresses = @('10.10.50.177')
            $row = Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers $case.Answers -Typed $script:Local) '15.3'
            "$($row.Result): $($row.Detail)" | Should -Match '^FAIL: no answer came for: Ports for' -Because 'nothing is proposed, and Enter cancels'
            $mend = "on the server, Set-NetIPInterface '$($case.Of)' -Dhcp Disabled"
            $why = "$($case.Said), the port $($case.Of) has the address 10\.10\.50\.177, which Azure refuses there \($mend"
            $lines = ($global:HVLines -join ' ') -replace '\s+', ' '
            $lines | Should -Match "WARN Not proposed for \w+: $($case.Names), because $why"
            (Get-FormAll) | Should -Match "'$($case.Names)' cannot be used: $why"
            @($global:HVForm.Azure.Requests).Count | Should -Be 0
        }
    }

    # Given a formed cluster of two servers whose witness is online, or offline, or not there; When task 15.5 runs; Then an
    # eighth line names the witness with its state: OK when it is online, else MISSING with where the servers must get
    # through; So that a cluster is not called good that stops as soon as either server fails; As measured by the rows and
    # the lines.
    It 'S-FORM-38: task 15.5 reads the witness of two servers as an eighth line' {
        Set-HVFormSettings -Mode 'Deploy' -State 'Succeeded'
        $good = Get-FormRow (Invoke-FormRun -Ids '15.5' -Typed $script:Local) '15.5'
        "$($good.Result): $($good.Detail)" | Should -Be 'OK: 8 of 8 lines are OK'
        (Get-FormAll) | Should -Match 'OK F-8 Cloud Witness: Online'
        foreach ($case in @(@(@{ Name = 'Cloud Witness'; State = 'Failed' }), 'Cloud Witness: Failed'), @(@(), 'the cluster has none')) {
            $global:HVForm.Cluster.Witness = @($case[0])
            $bad = Get-FormRow (Invoke-FormRun -Ids '15.5' -Typed $script:Local) '15.5'
            "$($bad.Result): $($bad.Detail)" | Should -Be 'GAPS: 7 of 8 lines are OK; MISSING: F-8'
            $all = Get-FormAll
            $all | Should -Match "F-8 MISSING: $($case[1])"
            $all | Should -Match 'the servers must reach azlnewwitness\.blob\.core\.windows\.net over HTTPS'
        }
    }
}
