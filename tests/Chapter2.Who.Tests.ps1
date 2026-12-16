# Step 20.2 of chapter 2 for real (S-WHO-1 to S-WHO-12): who and where. The person signs in to Azure with a code, for
# this window only; then every answer that can be listed is chosen from a list that was read (the subscription, the resource
# group, the place in Active Directory); this version works in one region, which is told. The answers go into the parameters
# file. The stand-in holds Azure and the directory as lists. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The stand-in for Azure and the directory: who is signed in, what can be listed, and every call that was made.
    function global:Set-HVWho {
        $subs = @(@{ Name = 'Production'; Id = '11111111-1111-1111-1111-111111111111'; State = 'Enabled' },
            @{ Name = 'Old one'; Id = '22222222-2222-2222-2222-222222222222'; State = 'Disabled' },
            @{ Name = 'Lab'; Id = '33333333-3333-3333-3333-333333333333'; State = 'Enabled' })
        $tenant = 'aaaaaaaa-0000-0000-0000-000000000001'
        $seen = @($subs | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Id = $_.Id; State = $_.State; TenantId = $tenant } })
        $groups = @([pscustomobject]@{ ResourceGroupName = 'rg-azl-old'; Location = 'eastus' },
            [pscustomobject]@{ ResourceGroupName = 'rg-west'; Location = 'westeurope' })
        $global:HVWho = @{ Account = ''; SignsIn = 'consultant@partner.example'; Calls = [System.Collections.Generic.List[string]]::new()
            Subscriptions = $seen; Groups = $groups
            Users = @{ consultant = $true; helper = $true; gone = $false }; Chosen = ''
            Units = @('OU=Servers,DC=corp,DC=example', 'OU=Clusters,DC=corp,DC=example'); Tools = 'there'
            Below = @{ 'OU=Clusters,DC=corp,DC=example' = @('OU=East,OU=Clusters,DC=corp,DC=example', 'OU=West,OU=Clusters,DC=corp,DC=example') } }
    }
    function script:Install-WhoMocks {
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = $global:HVWho.Tools; Text = $global:HVWho.Tools } }) }
        Mock Get-ChapterTwoRunningAccount { 'CORP\consultant' }
        Mock Disable-AzContextAutosave { $global:HVWho.Calls.Add("Disable-AzContextAutosave $Scope") }
        Mock Update-AzConfig { $global:HVWho.Calls.Add("Update-AzConfig LoginExperienceV2=$LoginExperienceV2 $Scope") }
        Mock Connect-AzAccount {
            $global:HVWho.Calls.Add("Connect-AzAccount device=$UseDeviceAuthentication scope=$Scope tenant=$Tenant")
            $global:HVWho.Account = $global:HVWho.SignsIn
        }
        Mock Get-AzContext {
            if (-not $global:HVWho.Account) { return $null }
            return [pscustomobject]@{ Account = [pscustomobject]@{ Id = $global:HVWho.Account }; Subscription = [pscustomobject]@{ Id = $global:HVWho.Chosen } }
        }
        Mock Set-AzContext { $global:HVWho.Calls.Add("Set-AzContext $Subscription $Scope"); $global:HVWho.Chosen = $Subscription }
        Mock Get-AzSubscription { @($global:HVWho.Subscriptions) }
        Mock Get-AzResourceGroup {
            if ($Name) { return @($global:HVWho.Groups | Where-Object { $_.ResourceGroupName -eq $Name }) }
            return @($global:HVWho.Groups | Where-Object { $_.Location -eq $Location })
        }
        Install-WhoDirectoryMocks
    }
    function script:Install-WhoDirectoryMocks {
        Mock Get-ADUser {
            $name = [regex]::Match("$Filter", "'([^']+)'").Groups[1].Value -replace '@.*$', ''
            if (-not $global:HVWho.Users.ContainsKey($name)) { return @() }
            return @([pscustomobject]@{ SamAccountName = $name; Enabled = $global:HVWho.Users[$name] })
        }
        Mock Get-ADDomain { [pscustomobject]@{ DistinguishedName = 'DC=corp,DC=example' } }
        Mock Get-ADComputer { [pscustomobject]@{ DistinguishedName = 'CN=HV-NODE-01,OU=Hosts,OU=Servers,DC=corp,DC=example' } }
        Mock Get-ADOrganizationalUnit {
            $names = @($global:HVWho.Below["$SearchBase"])
            if ("$SearchBase" -eq 'DC=corp,DC=example') { $names = @($global:HVWho.Units) }
            return @($names | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ DistinguishedName = $_ } })
        }
        Mock Get-ADObject { if ("$Identity" -notlike '*DC=corp,DC=example') { throw 'no such object' }; [pscustomobject]@{ DistinguishedName = "$Identity" } }
    }
    # Step 20.2 as the entry builds it, and its run alone with the typed answers: @{ Exit; Rows }.
    function script:Invoke-WhoOnly {
        param([string[]]$Answers)
        Set-HVAnswers $Answers
        return (Invoke-ChapterTwoSteps -Steps @(New-ChapterTwoFlowStep -Data @((Get-ChapterTwoEntry -Key 20).Steps)[1]))
    }
    # The answers of a plain run: the home tenant, the first subscription, the first group, both accounts by Enter, the first place.
    $script:Plain = @('', '2', '1', '', '', '1')
}
AfterAll {
    Remove-Item -Path function:global:Set-HVWho -ErrorAction SilentlyContinue
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 20.2: who and where' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVWho
        Install-WhoMocks
    }

    It 'S-WHO-1: a sign-in with a code for this window, a choice from each list, the region told, and the answers in the parameters file' {
        $run = Invoke-WhoOnly -Answers $script:Plain
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $calls = @($global:HVWho.Calls)
        $calls[0] | Should -Be 'Disable-AzContextAutosave Process'
        $calls[1] | Should -Be 'Update-AzConfig LoginExperienceV2=Off Process'
        @($calls | Where-Object { $_ -eq 'Connect-AzAccount device=True scope=Process tenant=' }).Count | Should -Be 1
        # the list is in the order of the names (Lab, Production): the answer 2 is Production
        $calls[-1] | Should -Be 'Set-AzContext 11111111-1111-1111-1111-111111111111 Process'
        # nothing is saved from the first call on: no sign-in is made or used before it
        $signIn = [array]::IndexOf($calls, 'Connect-AzAccount device=True scope=Process tenant=')
        [array]::IndexOf($calls, 'Disable-AzContextAutosave Process') | Should -BeLessThan $signIn
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^     1\) Lab  \(33333333-3333-3333-3333-333333333333\)$'
        $text | Should -Match '(?m)^     2\) Production  \(11111111-1111-1111-1111-111111111111\)$'
        $text | Should -Not -Match 'Old one'
        $told = 'INFO This version of the wizard works in one region of Azure: East US. It is not asked.'
        @($global:HVLines | Where-Object { $_ -eq $told }).Count | Should -Be 1
        $text | Should -Not -Match 'rg-west'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.who.directoryAccount | Should -Be 'CORP\consultant'
        $file.who.azureAccount | Should -Be 'consultant@partner.example'
        $file.azure.subscriptionName | Should -Be 'Production'
        $file.azure.region | Should -Be 'eastus'
        $file.azure.resourceGroup | Should -Be 'rg-azl-old'
        $file.azure.resourceGroupIsNew | Should -BeFalse
        $file.directory.unitPlace | Should -Be 'OU=Hosts,OU=Servers,DC=corp,DC=example'
        $run.Rows[0].Detail | Should -Match '^Active Directory account CORP\\consultant; Azure account consultant@partner\.example; subscription Production; '
        $run.Rows[0].Detail | Should -Match 'group rg-azl-old \(there already\) in East US; the unit will be made in OU=Hosts,OU=Servers,DC=corp,DC=example$'
    }

    It 'S-WHO-2: a new resource group is named and noted as new; a name that cannot be one, or a group in another region, writes nothing' {
        (Invoke-WhoOnly -Answers @('', '2', '2', 'rg-azl-new', '', '', '1')).Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.azure.resourceGroup | Should -Be 'rg-azl-new'
        $file.azure.resourceGroupIsNew | Should -BeTrue
        [System.IO.File]::Delete((Get-ChapterTwoParametersPath))
        $global:HVWho.Account = ''
        $bad = Invoke-WhoOnly -Answers @('', '2', '2', 'not a name!', '')
        $bad.Rows[0].Result | Should -Be 'FAIL'
        $bad.Rows[0].Detail | Should -Match "'not a name!' cannot be the name of a resource group: a name of 1 to 90 letters"
        $global:HVWho.Account = ''
        $west = Invoke-WhoOnly -Answers @('', '2', '2', 'rg-west', '')
        $west.Rows[0].Detail | Should -Match 'the resource group rg-west is there already, in westeurope: this version works in East US'
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }

    It 'S-WHO-3: a tenant that is typed is the tenant of the sign-in' {
        (Invoke-WhoOnly -Answers @('corp.example', '2', '1', '', '', '1')).Rows[0].Result | Should -Be 'OK'
        @($global:HVWho.Calls | Where-Object { $_ -eq 'Connect-AzAccount device=True scope=Process tenant=corp.example' }).Count | Should -Be 1
    }

    It 'S-WHO-4: an account that is signed in already in this window is offered: a yes signs in no second time, a no signs in again' {
        $global:HVWho.Account = 'consultant@partner.example'
        (Invoke-WhoOnly -Answers @('y', '2', '1', '', '', '1')).Rows[0].Result | Should -Be 'OK'
        @($global:HVWho.Calls | Where-Object { $_ -like 'Connect-AzAccount*' }).Count | Should -Be 0
        # the window is set up before the sign-in that is there is offered or used: the first call switches the saving off
        @($global:HVWho.Calls)[0] | Should -Be 'Disable-AzContextAutosave Process'
        @($global:HVWho.Calls)[-1] | Should -Be 'Set-AzContext 11111111-1111-1111-1111-111111111111 Process'
        @(Get-HVConsoleMatch 'The Azure commands on this server are signed in as consultant@partner\.example\. Go on with this account\?').Count |
            Should -Be 1
        (Invoke-WhoOnly -Answers @('n', '', '2', '1', '', '', '1')).Rows[0].Result | Should -Be 'OK'
        @($global:HVWho.Calls | Where-Object { $_ -like 'Connect-AzAccount*' }).Count | Should -Be 1
    }

    It 'S-WHO-5: another account of the person is read in Active Directory: one that is not there, or is disabled, writes nothing' {
        (Invoke-WhoOnly -Answers @('', '2', '1', 'CORP\helper', 'helper@partner.example', '1')).Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.who.directoryAccount | Should -Be 'CORP\helper'
        $file.who.azureAccount | Should -Be 'helper@partner.example'
        $file.who.signedInAs | Should -Be 'consultant@partner.example'
        [System.IO.File]::Delete((Get-ChapterTwoParametersPath))
        $global:HVWho.Account = ''
        (Invoke-WhoOnly -Answers @('', '2', '1', 'CORP\nobody', '')).Rows[0].Detail | Should -Match 'Active Directory has no account CORP\\nobody'
        $global:HVWho.Account = ''
        (Invoke-WhoOnly -Answers @('', '2', '1', 'gone', '')).Rows[0].Detail | Should -Match 'the account gone is disabled in Active Directory'
        $global:HVWho.Account = ''
        (Invoke-WhoOnly -Answers @('', '2', '1', '', 'not an address', '')).Rows[0].Detail | Should -Match "'not an address' is no sign-in name of Azure"
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }

    It 'S-WHO-6: a place that is typed must be a path that the directory has, without a character the deployment refuses' {
        (Invoke-WhoOnly -Answers @('', '2', '1', '', '', '4', 'OU=New,OU=Servers,DC=corp,DC=example')).Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.directory.unitPlace | Should -Be 'OU=New,OU=Servers,DC=corp,DC=example'
        Get-ChapterTwoUnitPlaceDoubt -Path 'Servers' | Should -Match '^a path like OU=Servers,DC=corp,DC=example$'
        Get-ChapterTwoUnitPlaceDoubt -Path 'OU=R&D,DC=corp,DC=example' | Should -Match 'the deployment of Azure Local does not take'
        Get-ChapterTwoUnitPlaceDoubt -Path 'OU=Servers,DC=other,DC=example' | Should -Be 'Active Directory has no such place'
        Get-ChapterTwoUnitPlaceDoubt -Path 'OU=Servers,DC=corp,DC=example' | Should -Be ''
        # the unit that holds this server stands first in the list, then the units at the top of the domain
        @(Get-ChapterTwoUnitPlaces) | Should -Be @('OU=Hosts,OU=Servers,DC=corp,DC=example', 'OU=Clusters,DC=corp,DC=example', 'OU=Servers,DC=corp,DC=example')
        # a place that has units below it offers them next: no path is typed to reach a unit that lies deeper
        $global:HVWho.Account = ''
        (Invoke-WhoOnly -Answers @('', '2', '1', '', '', '2', '2')).Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.directory.unitPlace | Should -Be 'OU=East,OU=Clusters,DC=corp,DC=example'
        @(Get-HVConsoleMatch 'In OU=Clusters,DC=corp,DC=example itself, or in a unit below it\?').Count | Should -Be 1
        $global:HVWho.Account = ''
        (Invoke-WhoOnly -Answers @('', '2', '1', '', '', '2', '1')).Rows[0].Detail | Should -Match 'the unit will be made in OU=Clusters,DC=corp,DC=example$'
    }

    It 'S-WHO-7: a session that cannot ask, or a server without the tools, leaves the step out: no sign-in is started' {
        Set-HVCanAsk $false
        $run = Invoke-WhoOnly -Answers @()
        $run.Rows[0].Result | Should -Be 'SKIP'
        $run.Rows[0].Detail | Should -Be 'this session cannot ask: the questions of this step are asked at the console of the server'
        Set-HVCanAsk $true
        $global:HVWho.Tools = 'missing'
        $run = Invoke-WhoOnly -Answers $script:Plain
        $run.Rows[0].Detail | Should -Be 'a tool for it is not on this server (Az.Accounts, Az.Resources, RSAT-AD-PowerShell): step 20.1 installs it'
        $global:HVWho.Calls.Count | Should -Be 0
    }

    It 'S-WHO-8: the parameters file names its server, keeps the sections of other entries, and holds no secret' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = [ordered]@{ name = 'AZL-NEW' } })
        (Invoke-WhoOnly -Answers $script:Plain).Rows[0].Result | Should -Be 'OK'
        $raw = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw
        $file = $raw | ConvertFrom-Json
        $file._computer | Should -Be 'HV-NODE-01'
        $file._note | Should -Match 'No password is in this file'
        $file.cluster.name | Should -Be 'AZL-NEW'
        $raw | Should -Not -Match '(?i)password"\s*:|secret|token|refresh'
        @((Read-ChapterTwoParameters).Keys) | Should -Be @('cluster', 'who', 'azure', 'directory')
        $env:COMPUTERNAME = 'OTHER-HOST'
        (Read-ChapterTwoParameters).Count | Should -Be 0
        $env:COMPUTERNAME = 'HV-NODE-01'
    }

    It 'S-WHO-9: an account that sees no enabled subscription stops the step with the sentence, and nothing is written' {
        $global:HVWho.Subscriptions = @($global:HVWho.Subscriptions | Where-Object { $_.State -ne 'Enabled' })
        $run = Invoke-WhoOnly -Answers @('', '')
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'the account sees no enabled subscription'
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }

    It 'S-WHO-11: a parameters file that cannot be read is never written over: the step stops before its first question' {
        $path = Get-ChapterTwoParametersPath
        [System.IO.File]::WriteAllText($path, '{ "cluster": { "name": "AZL-NEW" }, "who": { "directoryAcc')
        $before = [System.IO.File]::ReadAllText($path)
        $run = Invoke-WhoOnly -Answers @('')
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'the parameters file .+HyperV-Node\.newcluster\.json cannot be read \('
        $run.Rows[0].Detail | Should -Match 'It is never written over: move it away, or put a good copy in its place, then choose the entry again\.$'
        [System.IO.File]::ReadAllText($path) | Should -BeExactly $before
        $global:HVWho.Calls.Count | Should -Be 0
        { Save-ChapterTwoParameters -Sections ([ordered]@{ who = [ordered]@{ directoryAccount = 'x' } }) } | Should -Throw '*cannot be read*'
        [System.IO.File]::ReadAllText($path) | Should -BeExactly $before
        [System.IO.File]::Exists("$path.new") | Should -BeFalse
    }

    It 'S-WHO-12: a parameters file that another server wrote is never written over either, and its server is named' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = [ordered]@{ name = 'AZL-OTHER' } })
        $path = Get-ChapterTwoParametersPath
        $before = [System.IO.File]::ReadAllText($path)
        $env:COMPUTERNAME = 'OTHER-HOST'
        try {
            (Get-ChapterTwoParametersState).State | Should -Be 'other'
            $run = Invoke-WhoOnly -Answers @('')
            $run.Rows[0].Detail | Should -Match 'was written by another server \(HV-NODE-01\)\. It is never written over'
            [System.IO.File]::ReadAllText($path) | Should -BeExactly $before
        }
        finally { $env:COMPUTERNAME = 'HV-NODE-01' }
        (Get-ChapterTwoParametersState).State | Should -Be 'ok'
    }

    It 'S-WHO-10: the entry names both real steps, in its head and in the title of its table' {
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 20
        $said = 'WARN IN THIS VERSION steps 20.1 and 20.2 do their work for real, each after its own questions. Every other step of this entry is a DRY RUN:'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
        ($global:HVConsole -join "`n") | Should -Match 'Entry 20 - Requirements and rights \(steps 20\.1 and 20\.2 real, the others a dry run\)'
        @($global:HVLines | Where-Object { $_ -eq 'INFO 20.2 Who and where (real in this version): it reads' }).Count | Should -Be 1
    }
}
