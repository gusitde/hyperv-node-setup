# Who else uses a thing that the old cluster leaves behind (Down/ListUsers.ps1, ListContent.ps1, ListNew.ps1, ListAzure.ps1; S-DOWN-52). The
# stand-ins are Helpers/Extra.DownWorld.ps1: no test asks a real Azure. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The list as task 17.3 wrote it for the old cluster of the test: its record, its machines, its vault and its witness.
    function script:Set-DuList {
        param([string[]]$Secrets = @('LocalAdminCredential'), [string]$UniqueId = $global:HVDownId)
        $script:DuId = @{ cluster = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'cluster' -Name 'AZL-OLD')
            vault = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'vault' -Name 'azl-old-kv')
            witness = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'witness' -Name 'azloldwitness'); group = $global:HVDownOld
            machine = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name 'AZL-N2') }
        $all = @('AZL-N1', 'AZL-N2', 'AZL-N3' | ForEach-Object {
                New-HVDownEntry "machine:$_" @{ id = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name $_) } })
        $all += @(New-HVDownEntry 'cluster:AZL-OLD' @{ id = $script:DuId.cluster }) + @(New-HVDownEntry 'vault:azl-old-kv' @{ id = $script:DuId.vault })
        $all += @(New-HVDownEntry 'witness:azloldwitness' @{ id = $script:DuId.witness })
        Set-HVDownFile -Cluster @{ uniqueId = $UniqueId; secrets = $Secrets; registration = @{ id = $script:DuId.cluster } } -More @{ list = $all }
    }
    # Who else uses the thing with that key, as one text: 'looked | users | why'.
    function script:Get-DuSaid {
        param([string]$Key, [string]$Id)
        $entry = @(Get-DownEntries | Where-Object { $_.key -eq $Key })[0]
        if (-not $entry) { $entry = New-HVDownEntry $Key @{ id = $Id } }
        $now = Get-DownUsers -Entry $entry
        @($now.Keys | Sort-Object) | Should -Be @('Looked', 'Others', 'Why')
        return "$($now.Looked) | $(@($now.Others) -join ' + ') | $($now.Why)"
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDown -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Who else uses a thing' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVDownWorld
        Install-HVDownMocks
        Install-HVDownLiveMocks
        Add-HVDownThing -Id (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'vault' -Name 'azl-old-kv')
        $global:HVDown.Names["$(Get-HVDownIdOf -Group $global:HVDownOld -Kind 'vault' -Name 'azl-old-kv')/secrets"] = @('LocalAdminCredential')
        Set-DuList
        # The account sees three subscriptions. One is disabled: Azure still shows what is in it, so it counts.
        $script:DuLab = "$global:HVDownLab/resourceGroups/rg-lab"
    }

    # Given a vault that another cluster in another subscription names in its settings, that holds a secret and a key which the old cluster does
    # not explain; When it is asked who else uses it; Then each of them is a sentence, a secret by its name alone, and the number of
    # subscriptions that were read is there; So that the vault of another system is never deleted with the old cluster; As
    # measured by the answer, also after the secrets could not be read, and for a cluster whose settings name no secret.
    It 'S-DOWN-52: a vault has every cluster, secret and key as a user that the old cluster does not explain' {
        Get-DuSaid 'vault:azl-old-kv' | Should -Be '3 |  | '
        Add-HVDownCluster -Group $script:DuLab -Name 'LAB-CL' -Vault 'azl-old-kv'
        $global:HVDown.Names["$($script:DuId.vault)/secrets"] = @('LocalAdminCredential', 'sql-backup-key')
        $global:HVDown.Names["$($script:DuId.vault)/keys"] = @('disk-key')
        Get-DuSaid 'vault:azl-old-kv' | Should -Be ('3 | the cluster LAB-CL (resource group rg-lab) has its secrets in it + it holds the secret ' +
            'sql-backup-key, which AZL-OLD does not explain + it holds the key disk-key, which AZL-OLD does not explain | ')
        $global:HVDown.Fail["$($script:DuId.vault)/secrets"] = 403
        Get-DuSaid 'vault:azl-old-kv' | Should -BeLike '3 | the cluster LAB-CL *disk-key*| the names of its secrets could not be read (Azure answered 403*'

        $global:HVDown.Fail.Clear()
        $global:HVDown.Names["$($script:DuId.vault)/keys"] = @()
        $global:HVDown.Things.Remove((Get-HVDownIdOf -Group $script:DuLab -Kind 'cluster' -Name 'LAB-CL') + '/deploymentSettings/default')
        Set-DuList -Secrets @()
        $global:HVDown.Names["$($script:DuId.vault)/secrets"] = @('AZL-OLD-LocalAdminCredential', 'WitnessStorageKey', 'LAB-CL-LocalAdminCredential')
        Get-DuSaid 'vault:azl-old-kv' | Should -Be '3 | it holds the secret LAB-CL-LocalAdminCredential, which AZL-OLD does not explain | '
    }

    # Given a witness account that another cluster names, that holds the object of another cluster and a file share of its own, and one whose
    # objects cannot be read, or cannot be told apart; When it is asked; Then every one of them is a sentence, and an object that could
    # not be read or told stands under Why; So that no cluster loses its witness; As measured by the answers and by the sign-in of the read.
    It 'S-DOWN-52: a witness account has every cluster, object and store in it as a user, and what was not read is said' {
        Get-DuSaid 'witness:azloldwitness' | Should -Be '3 |  | '
        Should -Invoke New-AzStorageContext -ParameterFilter { $UseConnectedAccount -and $StorageAccountName -eq 'azloldwitness' } -Times 1 -Exactly
        Add-HVDownCluster -Group $script:DuLab -Name 'LAB-CL' -Vault 'lab-kv' -Witness 'azloldwitness'
        $global:HVDown.Objects['azloldwitness'] = @($global:HVDownId, 'cccccccc-0000-0000-0000-0000000000ff')
        $global:HVDown.Names["$($script:DuId.witness)/fileServices/default/shares"] = @('profiles')
        $said = Get-DuSaid 'witness:azloldwitness'
        $said | Should -Match 'the cluster LAB-CL \(resource group rg-lab\) names it as its witness'
        $said | Should -Match 'it holds the file share profiles'
        $said | Should -Match 'holds the witness of another cluster, whose id is cccccccc-0000-0000-0000-0000000000ff \| \z'
        $global:HVDown.ObjectsFail = 'This request is not authorized to perform this operation.'
        Get-DuSaid 'witness:azloldwitness' | Should -Match '\| the objects in its container msft-cloud-witness.+could not be read \(This request is not auth'
        $global:HVDown.ObjectsFail = ''
        Set-DuList -UniqueId ''
        Get-DuSaid 'witness:azloldwitness' | Should -Match 'could not be read \(which one is that of AZL-OLD is not known\)\z'
        $global:HVDown.Fail["$($script:DuId.witness)/queueServices/default/queues"] = 'The request timed out.'
        Get-DuSaid 'witness:azloldwitness' | Should -Match 'its queues could not be read \(The request timed out\)'
    }

    # Given the resource group of the old cluster with only its own things, with a machine of another system, with the new cluster in it, and
    # with a vault that others use; When it is asked; Then its own things are no user, every other thing is one, and what is in the vault
    # counts too; So that a group is deleted only by somebody who read what goes with it; As measured by the answers.
    It 'S-DOWN-52: a resource group has everything in it as a user that is not the old cluster''s own' {
        Get-DuSaid 'group:rg-azl-old' $global:HVDownOld | Should -Be '3 |  | '
        $global:HVDown.Names["$($script:DuId.vault)/secrets"] = @('sql-backup-key')
        Add-HVDownThing -Id (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name 'PAYROLL-01')
        Get-DuSaid 'group:rg-azl-old' $global:HVDownOld | Should -Be ('3 | it holds azl-old-kv (Microsoft.KeyVault/vaults), which others use + ' +
            'it holds PAYROLL-01 (Microsoft.HybridCompute/machines) | ')
        $global:HVDown.Fail["$($script:DuId.vault)/secrets"] = 403
        Get-DuSaid 'group:rg-azl-old' $global:HVDownOld | Should -Match '\| who else uses azl-old-kv in it was not read as a whole\z'
        Get-DuSaid 'group:rg-azl-new' $global:HVDownNew | Should -Match '^3 \| the new cluster AZL-NEW lives in it \+ '
        $global:HVDown.Fail["$global:HVDownOld/resources"] = 403
        Get-DuSaid 'group:rg-azl-old' $global:HVDownOld | Should -Match '^3 \|  \| what lies in it could not be read \(Azure answered 403'
    }

    # Given a subscription of which the account sees a part only, one that does not answer, a cluster whose settings cannot be read, and a new
    # cluster that no server answers for; When it is asked; Then the number counts only what was read as a whole, and each gap is a
    # sentence under Why; a list that comes in pages is read to its end; So that an answer without users never hides a gap; As
    # measured by the answers.
    It 'S-DOWN-52: what was not read as a whole is not counted, and is said' {
        $global:HVDown.Rights['33333333-3333-3333-3333-333333333333'] = @('Microsoft.AzureStackHCI/*/read')
        Get-DuSaid 'vault:azl-old-kv' | Should -Be '2 |  | the subscription Lab was not read as a whole (your account may read only a part of it)'
        $global:HVDown.Rights.Clear()
        $global:HVDown.Fail["$global:HVDownLab/resources"] = 'The request timed out.'
        Get-DuSaid 'vault:azl-old-kv' | Should -Be '2 |  | the subscription Lab was not read as a whole (The request timed out)'
        $global:HVDown.Fail.Clear()
        foreach ($n in 1..3) { Add-HVDownCluster -Group $script:DuLab -Name "LAB-CL$n" -Vault $(if ($n -eq 3) { 'azl-old-kv' } else { 'lab-kv' }) }
        $global:HVDown.Page = 1
        Get-DuSaid 'vault:azl-old-kv' | Should -Be '3 | the cluster LAB-CL3 (resource group rg-lab) has its secrets in it | '
        $settings = (Get-HVDownIdOf -Group $script:DuLab -Kind 'cluster' -Name 'LAB-CL1') + '/deploymentSettings/default'
        $global:HVDown.Fail[$settings] = 500
        Get-DuSaid 'vault:azl-old-kv' | Should -Match '\| the settings of the cluster LAB-CL1 \(resource group rg-lab\) were not read \(Azure answered 500'
        $global:HVDown.Fail.Clear()
        $global:HVDown.Live.Remove('AZN-01')
        Get-DuSaid 'vault:azl-old-kv' | Should -Match ('\| the new cluster AZL-NEW could not be read \(no server of the plan answers as a ' +
            'server of it\)\z')
        Mock Get-AzSubscription { }
        Get-DuSaid 'vault:azl-old-kv' | Should -Match '^0 \| .*your account sees no subscription in Azure\z'
    }

    # Given a lock on one machine and one on the whole group, an app with which another cluster signs in, a machine that the settings of another
    # cluster name, an account and an address of the new cluster, a record of a VM, and more users than fit; When it is asked; Then the lock on the
    # machine has no other user and the others have theirs, Microsoft Support stands for what nobody knows here, and a long list ends
    # with the number of the rest; So that each kind has an answer that is true; As measured by the answers.
    It 'S-DOWN-52: a lock, an app, a machine, an account and a name have the users that they can have' {
        $lock = '/providers/Microsoft.Authorization/locks/keep'
        Get-DuSaid 'lock:one' "$($script:DuId.machine)$lock" | Should -Be '0 |  | '
        Get-DuSaid 'lock:all' "$global:HVDownOld$lock" | Should -Be '0 | it protects everything in rg-azl-old | '
        $app = 'dddddddd-0000-0000-0000-0000000000a1'
        Get-DuSaid 'app:AZL-OLD' $app | Should -Be '3 |  | '
        Add-HVDownCluster -Group $script:DuLab -Name 'LAB-CL' -App $app -Vault 'lab-kv' -Machines @($script:DuId.machine)
        Get-DuSaid 'app:AZL-OLD' $app | Should -Be '3 | the cluster LAB-CL (resource group rg-lab) signs in to Azure with it | '
        Get-DuSaid 'machine:AZL-N2' | Should -Be '3 | the cluster LAB-CL (resource group rg-lab) has it as one of its servers | '
        Get-DuSaid 'account:AZN-01' | Should -Be '0 | AZN-01 is the name of a server of the new cluster AZL-NEW | '
        (Get-DownUsers -Entry (New-HVDownEntry 'dns:AZL-FS@corp.example' @{ address = '10.10.50.63' })).Others |
            Should -Be 'its address 10.10.50.63 belongs to the new cluster AZL-NEW'
        foreach ($kind in 'vm', 'bridge', 'location') { Get-DuSaid "${kind}:x" | Should -Match '^0 \|  \| .*Microsoft Support says it\z' }
        $global:HVDown.Names["$($script:DuId.witness)/blobServices/default/containers"] = @('msft-cloud-witness') + @(1..25 | ForEach-Object { "box$_" })
        $now = Get-DownUsers -Entry (New-HVDownEntry 'witness:azloldwitness' @{ id = $script:DuId.witness })
        $now.Others.Count | Should -Be 21
        $now.Others[-1] | Should -Be 'and 5 more'
    }
}
