# Task 7.2 of chapter 2 for real (S-WHO-1 to S-WHO-14, without 5): who and where. The person signs in to Azure with a code, for
# this window only; then every answer that can be listed is chosen from a list that was read (the subscription, the resource
# group, the place in Active Directory); this version works in one region, which is told. Two people take part: the
# administrator who gives the rights and the person who does the work, as a rule two accounts; the person at the console says
# which of the two they are, and an administrator names the accounts of the other: Chapter2.People.Tests.ps1. The answers
# go into the parameters file. The stand-in holds Azure and the directory as lists: Helpers/Extra.Who.ps1. Here the
# person who does the work sits at the console. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of a plain run by the person who does the work: the home tenant, the second subscription, the first group,
    # "the person who does the work", the first place.
    $script:Plain = @('', '2', '1', '2', '1')
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Task 7.2: who and where' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVWho
        Install-HVWhoMocks
    }

    It 'S-WHO-1: a sign-in with a code for this window, a choice from each list, the region told, and the answers in the parameters file' {
        $run = Invoke-HVWhoOnly -Answers $script:Plain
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
        $file.who.answeredBy | Should -Be 'worker'
        $file.who.worker.directoryAccount | Should -Be 'CORP\consultant'
        $file.who.worker.azureAccount | Should -Be 'consultant@partner.example'
        $file.who.administrator.directoryAccount | Should -Be ''
        $file.azure.subscriptionName | Should -Be 'Production'
        $file.azure.region | Should -Be 'eastus'
        $file.azure.resourceGroup | Should -Be 'rg-azl-old'
        $file.azure.resourceGroupIsNew | Should -BeFalse
        $file.directory.unitPlace | Should -Be 'OU=Hosts,OU=Servers,DC=corp,DC=example'
        # the answers are shown as a list, and the line that reads the task back stays short
        $run.Rows[0].Detail | Should -Be 'the file holds these answers; this window works in the subscription Production'
        $text | Should -Match '(?m)^Does the work \(this account\)\s+CORP\\consultant; in Azure consultant@partner\.example\s*$'
        $text | Should -Match '(?m)^Subscription\s+Production\s*$'
        $text | Should -Match '(?m)^Resource group\s+rg-azl-old \(there already\), in East US\s*$'
        $text | Should -Match '(?m)^The unit will be made in\s+OU=Hosts,OU=Servers,DC=corp,DC=example\s*$'
        $text | Should -Not -Match '(?m)^Gives the rights\s'
    }

    It 'S-WHO-2: a new resource group is named and noted as new; a name that cannot be one, or a group in another region, writes nothing' {
        (Invoke-HVWhoOnly -Answers @('', '2', '2', 'rg-azl-new', '2', '1')).Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.azure.resourceGroup | Should -Be 'rg-azl-new'
        $file.azure.resourceGroupIsNew | Should -BeTrue
        [System.IO.File]::Delete((Get-ChapterTwoParametersPath))
        $global:HVWho.Account = ''
        $bad = Invoke-HVWhoOnly -Answers @('', '2', '2', 'not a name!', '')
        $bad.Rows[0].Result | Should -Be 'FAIL'
        $bad.Rows[0].Detail | Should -Match "'not a name!' cannot be the name of a resource group: a name of 1 to 90 letters"
        $global:HVWho.Account = ''
        $west = Invoke-HVWhoOnly -Answers @('', '2', '2', 'rg-west', '')
        $west.Rows[0].Detail | Should -Match 'the resource group rg-west is there already, in westeurope: this version works in East US'
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }

    It 'S-WHO-3: a tenant that is typed is the tenant of the sign-in' {
        (Invoke-HVWhoOnly -Answers @('corp.example', '2', '1', '2', '1')).Rows[0].Result | Should -Be 'OK'
        @($global:HVWho.Calls | Where-Object { $_ -eq 'Connect-AzAccount device=True scope=Process tenant=corp.example' }).Count | Should -Be 1
    }

    It 'S-WHO-4: an account that is signed in already in this window is offered: a yes signs in no second time, a no signs in again' {
        $global:HVWho.Account = 'consultant@partner.example'
        (Invoke-HVWhoOnly -Answers @('y', '2', '1', '2', '1')).Rows[0].Result | Should -Be 'OK'
        @($global:HVWho.Calls | Where-Object { $_ -like 'Connect-AzAccount*' }).Count | Should -Be 0
        # the window is set up before the sign-in that is there is offered or used: the first call switches the saving off
        @($global:HVWho.Calls)[0] | Should -Be 'Disable-AzContextAutosave Process'
        @($global:HVWho.Calls)[-1] | Should -Be 'Set-AzContext 11111111-1111-1111-1111-111111111111 Process'
        @(Get-HVConsoleMatch 'The Azure commands on this server are signed in as consultant@partner\.example\. Go on with this account\?').Count |
            Should -Be 1
        (Invoke-HVWhoOnly -Answers @('n', '', '2', '1', '2', '1')).Rows[0].Result | Should -Be 'OK'
        @($global:HVWho.Calls | Where-Object { $_ -like 'Connect-AzAccount*' }).Count | Should -Be 1
    }

    It 'S-WHO-6: a place that is typed must be a path that the directory has, without a character the deployment refuses' {
        (Invoke-HVWhoOnly -Answers @('', '2', '1', '2', '4', 'OU=New,OU=Servers,DC=corp,DC=example')).Rows[0].Result | Should -Be 'OK'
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
        (Invoke-HVWhoOnly -Answers @('', '2', '1', '2', '2', '2')).Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        $file.directory.unitPlace | Should -Be 'OU=East,OU=Clusters,DC=corp,DC=example'
        @(Get-HVConsoleMatch 'In OU=Clusters,DC=corp,DC=example itself, or in a unit below it\?').Count | Should -Be 1
        $global:HVWho.Account = ''
        (Invoke-HVWhoOnly -Answers @('', '2', '1', '2', '2', '1')).Rows[0].Result | Should -Be 'OK'
        (Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json).directory.unitPlace | Should -Be 'OU=Clusters,DC=corp,DC=example'
    }

    # Given the OU East, made for the new cluster beforehand with no computer in it, and the OU Hosts that holds one;
    # When task 7.2 reaches East and the answer says it is the OU of the cluster; Then the file keeps East as there
    # already, with the place above it, and the list says so; and Hosts, said to be the OU of the cluster, is refused in
    # a WARN line and the place is asked again; Enter keeps a place for a new OU (S-WHO-1); So that an OU that a
    # customer made beforehand is taken as it is, and one that serves other machines never; As measured by the file,
    # the rows and the lines.
    It 'S-WHO-14: an OU made beforehand is chosen as the OU of the cluster; one that holds a computer is refused' {
        Mock Get-ChapterTwoUnitComputers { if ("$Unit" -like 'OU=Hosts,*') { @('HV-NODE-01') } else { @() } }
        (Invoke-HVWhoOnly -Answers @('', '2', '1', '2', '2', '2', '2')).Rows[0].Result | Should -Be 'OK'
        $file = Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json
        "$($file.directory.unitPlace)|$($file.directory.unitThere)|$($file.directory.unit)" | Should -Be 'OU=Clusters,DC=corp,DC=example|True|East'
        @(Get-HVConsoleMatch 'What is the OU East for the new cluster\?').Count | Should -Be 1
        ($global:HVConsole -join "`n") | Should -Match '(?m)^The OU of the cluster\s+OU=East,OU=Clusters,DC=corp,DC=example \(there already\)\s*$'
        $global:HVWho.Account = ''
        (Invoke-HVWhoOnly -Answers @('', '2', '1', '2', '1', '2', '2', '2', '2')).Rows[0].Result | Should -Be 'OK'
        $warn = 'WARN The OU Hosts cannot be the OU of the new cluster: it holds 1 computer account\(s\), like HV-NODE-01\. Choose again\.'
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match $warn
        (Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json).directory.unit | Should -Be 'East'
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }

    It 'S-WHO-7: a session that cannot ask, or a server without the tools, leaves the task out: no sign-in is started' {
        Set-HVCanAsk $false
        $run = Invoke-HVWhoOnly -Answers @()
        $run.Rows[0].Result | Should -Be 'SKIP'
        $run.Rows[0].Detail | Should -Be 'this session cannot ask: the questions of this task are asked at the console of the server'
        Set-HVCanAsk $true
        $global:HVWho.Tools = 'missing'
        $run = Invoke-HVWhoOnly -Answers $script:Plain
        $run.Rows[0].Detail | Should -Be 'a tool for it is not on this server (Az.Accounts, Az.Resources, RSAT-AD-PowerShell): task 7.1 installs it'
        $global:HVWho.Calls.Count | Should -Be 0
    }

    It 'S-WHO-8: the parameters file names its server, keeps the sections of other steps, and holds no secret' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = [ordered]@{ name = 'AZL-NEW' } })
        (Invoke-HVWhoOnly -Answers $script:Plain).Rows[0].Result | Should -Be 'OK'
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

    It 'S-WHO-9: an account that sees no enabled subscription stops the task with the sentence, and nothing is written' {
        $global:HVWho.Subscriptions = @($global:HVWho.Subscriptions | Where-Object { $_.State -ne 'Enabled' })
        $run = Invoke-HVWhoOnly -Answers @('', '')
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'the account sees no enabled subscription'
        [System.IO.File]::Exists((Get-ChapterTwoParametersPath)) | Should -BeFalse
    }

    It 'S-WHO-11: a parameters file that cannot be read is never written over: the task stops before its first question' {
        $path = Get-ChapterTwoParametersPath
        [System.IO.File]::WriteAllText($path, '{ "cluster": { "name": "AZL-NEW" }, "who": { "directoryAcc')
        $before = [System.IO.File]::ReadAllText($path)
        $run = Invoke-HVWhoOnly -Answers @('')
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'the parameters file .+HyperV-Node\.newcluster\.json cannot be read \('
        $run.Rows[0].Detail | Should -Match 'It is never written over: move it away, or put a good copy in its place, then choose the step again\.$'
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
            $run = Invoke-HVWhoOnly -Answers @('')
            $run.Rows[0].Detail | Should -Match 'was written by another server \(HV-NODE-01\)\. It is never written over'
            [System.IO.File]::ReadAllText($path) | Should -BeExactly $before
        }
        finally { $env:COMPUTERNAME = 'HV-NODE-01' }
        (Get-ChapterTwoParametersState).State | Should -Be 'ok'
    }

    It 'S-WHO-13: no line that the task writes is longer than the head of a task, 104 characters: none breaks in a word' {
        (Invoke-HVWhoOnly -Answers $script:Plain).Rows[0].Result | Should -Be 'OK'
        @(($global:HVConsole -join "`n") -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    It 'S-WHO-10: the step names both real tasks, in its head and in the title of its table' {
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 7
        $said = 'WARN IN THIS VERSION every task of this step does its work for real, each after its own questions.'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
        ($global:HVConsole -join "`n") | Should -Match 'Step 7 - Check the requirements\s+\(every task real\)'
        $writes = 'INFO 7.2 Who and where (real in this version): it writes one file, and changes nothing else'
        @($global:HVLines | Where-Object { $_ -eq $writes }).Count | Should -Be 1
    }
}
