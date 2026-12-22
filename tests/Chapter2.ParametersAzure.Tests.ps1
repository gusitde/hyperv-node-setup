# Step 9 of chapter 2, the names in Azure asked at once (S-PAZ-1 to S-PAZ-6), on the owner's word of 21 December 2026:
# a customer who does not know a name, or makes a mistake, hears it when the name is typed, not an hour later. Task 9.2
# lists the vaults and storage accounts of the resource group of the new cluster, and asks Azure about a name that is
# typed (taken by somebody else: said and asked again). Nothing is made in Azure. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Set-AzKnown {
        $net = @{ Address = '10.10.50.20'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2', '10.10.50.3') }
        $global:HVKnown = @{ Domain = 'corp.example'; Network = $net; TimeZone = 'W. Europe Standard Time'; TimeServers = @('dc01.corp.example')
            None = @(); Unread = @() }
    }
    # The answers of a whole run with one server in the end; the OU and the account are new (Enter keeps the proposal),
    # and $Vault answers the question of the vault (one answer or more).
    function script:Get-AzAnswers {
        param([string[]]$Vault)
        return @('1', '1', 'azl-new', '', '', '', '', 'azn-01', 'abc1234', '10.10.60.11', '10.10.50.11', '10.10.50.60', '', '') + @($Vault) + @('', '')
    }
    function script:Invoke-AzRun { param([string[]]$Vault) return (Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AzAnswers -Vault $Vault)) }
    function script:Get-AzFile { return ([System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json')) | ConvertFrom-Json) }
    $script:Bag = @{ File = @{ azure = @{ subscriptionId = 'sub-1'; resourceGroup = 'rg-azl-new' } } }
}
AfterAll {
    Remove-Variable -Name HVWho, HVKnown -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9: the names in Azure are asked of Azure when they are typed' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-AzKnown
        Mock Get-ChapterTwoKnown { $global:HVKnown }
        Mock Get-ChapterTwoUnitsBelow { @() }
        Mock Test-ChapterTwoAzureWindow { $true }
        Mock Get-ChapterTwoAzureJson { [pscustomobject]@{ value = @() } }
        Mock Get-ChapterTwoAzureNameState { if ($Name -eq 'azl-new-kv') { 'taken' } else { 'free' } }
        Set-HVGiveFile
    }

    # Given this window is signed in to the subscription, the resource group holds no vault, and Azure has the name
    # azl-new-kv taken; When the vault is answered with azl-new-kv, then with azl-new-kv2; Then the first is said with
    # the reason and asked again, and the second is taken with what Azure said; So that a name that cannot be made is
    # known when it is typed; As measured by the lines and the file.
    It 'S-PAZ-1: a typed name that Azure has taken is said and asked again; a free one is taken with what Azure said' {
        $null = Invoke-AzRun -Vault 'azl-new-kv', 'azl-new-kv2'
        @(Get-HVLineMatch "^WARN 'azl-new-kv' cannot be used: Azure has the name azl-new-kv taken, by another vault").Count | Should -Be 1
        @(Get-HVLineMatch '^OK Azure: Azure has the name azl-new-kv2 free\.$').Count | Should -Be 1
        "$((Get-AzFile).cluster.vault)" | Should -Be 'azl-new-kv2'
    }

    # Given the resource group of the new cluster holds the vaults kv-b and kv-a; When task 9.2 lists them and the second
    # is chosen; Then kv-b is taken as there already, with a line that says who reads whether it can be used, and Azure is
    # not asked whether its name is free; So that a vault that the customer made beforehand is chosen, not typed, and is
    # not taken for one that is ready; As measured by the list, the line, the file and the questions to Azure.
    It 'S-PAZ-2: the vaults of the resource group are listed; one that is chosen is taken as there already' {
        Mock Get-ChapterTwoAzureJson {
            $roles = @{ enableRbacAuthorization = $true }
            $two = @([pscustomobject]@{ name = 'kv-b'; properties = $roles }, [pscustomobject]@{ name = 'kv-a'; properties = $roles })
            if ("$Path" -like '*Microsoft.KeyVault/vaults?*') { return [pscustomobject]@{ value = $two } }
            [pscustomobject]@{ value = @() }
        }
        $null = Invoke-AzRun -Vault '2'
        $list = '1\) kv-a \(there already\) 2\) kv-b \(there already\) 3\) A new vault: its name is typed'
        (($global:HVConsole -join ' ') -replace '\s+', ' ') | Should -Match $list
        $said = 'OK Taken: the vault kv-b, there already in the resource group\. Task 9\.3 reads whether it can be used\.'
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match $said
        "$((Get-AzFile).cluster.vault)" | Should -Be 'kv-b'
        Should -Invoke Get-ChapterTwoAzureNameState -Times 0 -Exactly
        @(Get-ParametersAzureThere -Bag $script:Bag -Kind 'storage').Count | Should -Be 0
        $where = '/subscriptions/sub-1/resourceGroups/rg-azl-new/providers/Microsoft.Storage/storageAccounts?*'
        Should -Invoke Get-ChapterTwoAzureJson -ParameterFilter { "$Path" -like $where }
    }

    # Given this window is not signed in, or Azure does not answer; When a name is typed; Then it is taken, and a line
    # says that Azure was not asked, or did not answer, and that task 9.3 asks again; and a storage account that Azure
    # has taken is said in its own words; So that a missing sign-in never stops the questions, and is never taken for
    # a free name; As measured by the lines and what the read returns.
    It 'S-PAZ-3: without the sign-in, or without an answer of Azure, the name is taken and the line says that task 9.3 asks' {
        Mock Test-ChapterTwoAzureWindow { $false }
        $null = Invoke-AzRun -Vault 'azl-new-kv3'
        @(Get-HVLineMatch '^INFO Azure was not asked about azl-new-kv3 \(not signed in here\); task 9\.3 asks it\.$').Count | Should -Be 1
        Mock Test-ChapterTwoAzureWindow { $true }
        Mock Get-ChapterTwoAzureNameState { throw 'Azure answered 503 to a question about checkNameAvailability' }
        Get-ParametersAzureDoubt -Bag $script:Bag -Key 'cluster.vault' -Value 'azl-x' | Should -Be ''
        @(Get-HVLineMatch '^INFO Azure did not answer about azl-x \(Azure answered 503').Count | Should -Be 1
        Mock Get-ChapterTwoAzureNameState { 'taken' }
        Get-ParametersAzureDoubt -Bag $script:Bag -Key 'cluster.witness' -Value 'azlx' | Should -Match 'by another storage account or by a deleted one'
        Get-ParametersAzureDoubt -Bag $script:Bag -Key 'cluster.name' -Value 'AZL-NEW' | Should -Be ''
    }

    # Given the resource group holds the vault kv-rbac, which gives its rights by roles, and kv-pol, which gives them by
    # access policies; When task 9.2 lists the vaults and kv-pol is typed; Then kv-pol is not offered and is named in an
    # INFO line, the typed kv-pol is said with the reason and asked again, and line P-8 of task 9.3 reads MISSING for it
    # and OK for kv-rbac; So that a vault that step 15 could not use is never taken; As measured by the list, the lines
    # and the line P-8.
    It 'S-PAZ-4: a vault that gives its rights by access policies is not offered, refused when typed, and MISSING in P-8' {
        Mock Get-ChapterTwoAzureJson {
            $vaults = @([pscustomobject]@{ name = 'kv-rbac'; properties = @{ enableRbacAuthorization = $true } },
                [pscustomobject]@{ name = 'kv-pol'; properties = @{ enableRbacAuthorization = $false } })
            if ("$Path" -match 'Microsoft\.KeyVault/vaults/kv-pol\?') { return $vaults[1] }
            if ("$Path" -match 'Microsoft\.KeyVault/vaults/kv-rbac\?') { return $vaults[0] }
            if ("$Path" -match 'Microsoft\.KeyVault/vaults\?') { return [pscustomobject]@{ value = $vaults } }
            [pscustomobject]@{ value = @() }
        }
        Mock Get-ChapterTwoAzureNameState { if ("$Name" -like 'kv-*') { 'ours' } else { 'free' } }
        $null = Invoke-AzRun -Vault '2', 'kv-pol', 'azl-kv-new'
        (($global:HVConsole -join ' ') -replace '\s+', ' ') | Should -Match '1\) kv-rbac \(there already\) 2\) A new vault: its name is typed'
        @(Get-HVLineMatch '^INFO Not offered, as they give their rights by access policies, not by roles: kv-pol\.$').Count | Should -Be 1
        $said = "cannot be used: the vault kv-pol gives its rights by access policies, not by roles as step 15 needs"
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match ([regex]::Escape($said))
        "$((Get-AzFile).cluster.vault)" | Should -Be 'azl-kv-new'
        $file = @{ azure = @{ subscriptionId = 'sub-1'; resourceGroup = 'rg-azl-new' } }
        $pol = Get-CheckAzureLine -Id 'P-8' -File $file -Kind 'vault' -What 'vault' -Name 'kv-pol'
        "$($pol.Result)|$($pol.Found)" | Should -Match '\AMISSING\|the vault kv-pol is there already, .*, and it gives its rights by access policies'
        (Get-CheckAzureLine -Id 'P-8' -File $file -Kind 'vault' -What 'vault' -Name 'kv-rbac').Result | Should -Be 'OK'
    }

    # Given two vaults of the resource group that give their rights by roles: kv-off, whose public network access is
    # off, and kv-wall, whose firewall refuses every network that it does not name; When task 9.3 reads line P-8 for
    # each; Then both read NOT CHECKED with the reason and with what to do, never OK; and a vault that is open reads OK
    # as before; So that a vault that step 15 or the servers may not reach is never taken as ready; As measured by the
    # result, what was found and the advice of the line.
    It 'S-PAZ-5: a vault that is closed to the public network reads NOT CHECKED in P-8, never OK' {
        Mock Get-ChapterTwoAzureJson {
            $said = @{ enableRbacAuthorization = $true }
            if ("$Path" -match 'vaults/kv-off\?') { $said.publicNetworkAccess = 'Disabled' }
            if ("$Path" -match 'vaults/kv-wall\?') { $said.networkAcls = @{ defaultAction = 'Deny'; bypass = 'AzureServices' } }
            if ("$Path" -match 'vaults/kv-open\?') { $said.publicNetworkAccess = 'Enabled'; $said.networkAcls = @{ defaultAction = 'Allow' } }
            [pscustomobject]@{ properties = $said }
        }
        Mock Get-ChapterTwoAzureNameState { 'ours' }
        $file = @{ azure = @{ subscriptionId = 'sub-1'; resourceGroup = 'rg-azl-new' } }
        $off = Get-CheckAzureLine -Id 'P-8' -File $file -Kind 'vault' -What 'vault' -Name 'kv-off'
        $off.Result | Should -Be 'NOT CHECKED'
        $off.Found | Should -Match 'it gives its rights by roles, and its public network access is off: whether step 15 and the servers reach it was not read\z'
        $off.Do | Should -Match '\ALet this server and the servers in \(the networking of the vault\), or choose another vault'
        $wall = Get-CheckAzureLine -Id 'P-8' -File $file -Kind 'vault' -What 'vault' -Name 'kv-wall'
        "$($wall.Result)|$($wall.Found)" | Should -Match '\ANOT CHECKED\|.*and its firewall refuses every network that it does not name: '
        (Get-CheckAzureLine -Id 'P-8' -File $file -Kind 'vault' -What 'vault' -Name 'kv-open').Result | Should -Be 'OK'
        (Get-ChapterTwoVaultFacts -Subscription 'sub-1' -Group 'rg-azl-new' -Name 'kv-off').Rbac | Should -BeTrue
    }

    # Given storage accounts of the resource group: one that refuses its access key; three that take it and are closed to
    # the public network (its access off, a firewall, a perimeter); one that is open; and one of the kind that Azure gives
    # no value for, because nobody set it; When task 9.3 reads line P-9 for each; Then the first reads MISSING, for the
    # witness of a cluster signs in with that key, the next three NOT CHECKED, each with its reason, and the last two OK;
    # one that Azure does not give reads NOT CHECKED; and the typed name of one that is there says that task 9.3 reads it;
    # So that a storage account that the cluster could not use as its witness is never taken as ready; As measured by the
    # result, what was found and the advice of the line.
    It 'S-PAZ-6: a storage account that refuses its access key is MISSING in P-9, a closed one NOT CHECKED, an open one OK' {
        $script:Accounts = @{ stnokey = @{ allowSharedKeyAccess = $false }; stoff = @{ publicNetworkAccess = 'Disabled' }
            stwall = @{ networkAcls = @{ defaultAction = 'Deny' } }; stedge = @{ publicNetworkAccess = 'SecuredByPerimeter' }; stold = @{}
            stopen = @{ allowSharedKeyAccess = $true; publicNetworkAccess = 'Enabled'; networkAcls = @{ defaultAction = 'Allow' } } }
        Mock Get-ChapterTwoAzureJson {
            $name = [regex]::Match("$Path", '/rg-azl-new/providers/Microsoft\.Storage/storageAccounts/(\w+)\?api-version=').Groups[1].Value
            if (-not $script:Accounts.ContainsKey($name)) { throw 'Azure answered 403' }
            [pscustomobject]@{ properties = $script:Accounts[$name] }
        }
        Mock Get-ChapterTwoAzureNameState { 'ours' }
        $file = @{ azure = @{ subscriptionId = 'sub-1'; resourceGroup = 'rg-azl-new' } }
        $keys = 'it takes its access key'; $unread = 'whether the servers reach it was not read'
        $says = [ordered]@{ stnokey = 'MISSING|and it refuses a call with its access key: the witness of a cluster signs in with that key'
            stoff = "NOT CHECKED|$keys, and its public network access is off: $unread"
            stwall = "NOT CHECKED|$keys, and its firewall refuses every network that it does not name: $unread"
            stedge = "NOT CHECKED|$keys, and a network security perimeter of Azure decides who reaches it: $unread"
            stopen = "OK|$keys"; stold = "OK|$keys"; stgone = 'NOT CHECKED|it could not be read: Azure answered 403' }
        foreach ($name in $says.Keys) {
            $result, $found = $says[$name] -split '\|'
            $line = Get-CheckAzureLine -Id 'P-9' -File $file -Kind 'storage' -What 'storage account' -Name $name
            $line.Result | Should -Be $result -Because $name
            $line.Found | Should -Match "$([regex]::Escape($found))\z"
        }
        (Get-CheckAzureLine -Id 'P-9' -File $file -Kind 'storage' -What 'storage account' -Name 'stnokey').Do |
            Should -Match '\AAllow the access key \(the configuration of the storage account\), or choose another storage account'
        Get-ParametersAzureDoubt -Bag $script:Bag -Key 'cluster.witness' -Value 'stold' | Should -Be ''
        $typed = 'OK Azure: the storage account stold is there already, in the resource group of the new cluster; task 9\.3 reads whether it can be used\.'
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match $typed
    }
}
