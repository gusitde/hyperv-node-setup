# Step 9 of chapter 2, the names in Azure asked at once (S-PAZ-1 to S-PAZ-3), on the owner's word of 21 December 2026:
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
    # is chosen; Then kv-b is taken as there already, and Azure is not asked whether its name is free; So that a vault
    # that the customer made beforehand is chosen, not typed; As measured by the list, the line, the file and the
    # questions to Azure.
    It 'S-PAZ-2: the vaults of the resource group are listed; one that is chosen is taken as there already' {
        Mock Get-ChapterTwoAzureJson {
            $two = @([pscustomobject]@{ name = 'kv-b' }, [pscustomobject]@{ name = 'kv-a' })
            if ("$Path" -like '*Microsoft.KeyVault/vaults?*') { return [pscustomobject]@{ value = $two } }
            [pscustomobject]@{ value = @() }
        }
        $null = Invoke-AzRun -Vault '2'
        $list = '1\) kv-a \(there already\) 2\) kv-b \(there already\) 3\) A new vault: its name is typed'
        (($global:HVConsole -join ' ') -replace '\s+', ' ') | Should -Match $list
        @(Get-HVLineMatch '^OK Taken: the vault kv-b, there already in the resource group\.$').Count | Should -Be 1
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
}
