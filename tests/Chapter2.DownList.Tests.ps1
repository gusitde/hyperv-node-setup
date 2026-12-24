# Task 17.3 of chapter 2 as a whole (AzureLocalCluster/Down/List*.ps1; S-DOWN-05, -15, -53, -54, -56). The old cluster, Azure, the directory and
# DNS are stand-ins (Helpers/Extra.DownWorld.ps1, Extra.DownOld.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The row of task 17.3 after a run of the step with the tasks 17.1 and 17.3 (and what $More names).
    function script:Invoke-DlRun {
        param([string[]]$More = @())
        $script:DlRun = Invoke-HVEntryRun -Key 17 -Ids (@('17.1', '17.3') + $More)
        return @($script:DlRun.Rows | Where-Object { $_.Id -eq '17.3' })[0]
    }
    # The entries of the list as short texts: 'key | task | says'.
    function script:Get-DlEntries { return @(Get-DownEntries | ForEach-Object { "$($_.key) | $($_.task) | $($_.says)" } | Sort-Object) }
    # One entry of the list by its key.
    function script:Get-DlEntry { param([string]$Key) return @(Get-DownEntries | Where-Object { $_.key -eq $Key })[0] }
    # A section of the list as one text.
    function script:Get-DlSection { param([string]$Name) return (ConvertTo-Json -InputObject (Read-GuardFile -Kind 'takedown')[$Name] -Depth 6 -Compress) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDown -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The list of what the old cluster left' {
    BeforeEach { Initialize-HVDownList }

    # Given an old cluster of the older kind, registered with Azure, with one server that runs the new cluster by now, one that is up and one that is
    # paused, and with two roles; When the step reaches task 17.3; Then the file holds the cluster, every server with its tag, its account, its
    # address and its machine, every VM with its place, and one entry for each thing with the task that removes it; So that nothing is
    # forgotten when the servers are erased; As measured by the sections of the file, by no question and by no call that changes anything.
    It 'S-DOWN-53: every account, name and record of the old cluster is on the list, each with its task' {
        $row = Invoke-DlRun
        "$($row.Result): $($row.Detail)" | Should -Be 'OK: the list is there: 21 things; for tasks 17.5, 17.7, 17.8: 19; left to you: 2'
        $script:DlRun.Exit | Should -Be 0
        $app = 'app:dddddddd-0000-0000-0000-0000000000a1'
        Get-DlEntries | Should -Be @(@('AZL-FS', 'AZL-N1', 'AZL-N2', 'AZL-N3', 'AZL-OLD', 'CAU-AZL-OLD' | ForEach-Object { "account:$_ | 17.8 | remove" }) +
            @("$app | 17.5 | remove", 'cluster:AZL-OLD | 17.5 | remove', 'group:rg-azl-old |  | left to you', 'witness:azloldwitness |  | left to you') +
            @('AZL-FS@corp.example', 'AZL-FS@corp.example#10.10.50.22', 'AZL-FS@corp.example#10.10.50.23', 'AZL-N1@corp.example', 'AZL-N2@corp.example',
                'AZL-N3@corp.example', 'AZL-OLD@corp.example', 'CAU-AZL-OLD@corp.example' | ForEach-Object { "dns:$_ | 17.8 | remove" }) +
            @(1..3 | ForEach-Object { "machine:AZL-N$_ | 17.7 | remove" }) | Sort-Object)
        $list = Read-GuardFile -Kind 'takedown'
        "$($list.cluster.name) $($list.cluster.domain) $($list.cluster.kind) $($list.cluster.by) $($list.cluster.node)" |
            Should -Be 'AZL-OLD corp.example 22H2 CORP\admin AZL-N2.corp.example'
        "$($list.cluster.registration.id) $($list.cluster.registration.group)" | Should -Be "$(Get-HVDownIdOf $global:HVDownOld 'cluster' 'AZL-OLD') rg-azl-old"
        $n = { param($i) $o = $list.nodes[$i]; "$($o.name) $($o.tag) $($o.state) $($o.vms) $($o.sid) $($o.dns) $(($o.machineId -split '/')[-1])" }
        $sid = { param($name) @($global:HVDown.Accounts | Where-Object { $_.Name -eq $name })[0].Sid }
        & $n 0 | Should -Be "AZL-N1 ABC1231 Down -1 $(& $sid 'AZL-N1') 10.10.50.21 AZL-N1"
        & $n 1 | Should -Be "AZL-N2 ABC1232 Up 0 $(& $sid 'AZL-N2') 10.10.50.22 AZL-N2"
        & $n 2 | Should -Be "AZL-N3 ABC1233 Paused 0 $(& $sid 'AZL-N3') 10.10.50.23 AZL-N3"
        @($list.vms | ForEach-Object { "$($_.name) $($_.where) $($_.on)" }) | Should -Be @('APP-VM-03 new AZN-01', 'PAYROLL-01 loaner HV-NODE-01')
        @($global:HVPrompts).Count | Should -Be 0
        @(Get-HVChangeCalls) | Should -BeNullOrEmpty
        $said = $global:HVConsole -join "`n"
        $said | Should -Match '3 x Machine record AZL-N1, AZL-N2, AZL-N3 +resource group rg-azl-old +for task 17\.7 \(dry run\)'
        $said | Should -Match 'Witness azloldwitness: LEFT TO YOU: no other user found in the 3 subscription\(s\) that your'
    }

    # Given a vault with one secret that the old cluster does not explain, a witness account while one subscription cannot be read, a server of the
    # old cluster whose machine lies in the group of the new cluster, and a role with an address of the new cluster; When task 17.3 writes the
    # list; Then the vault and the group read do not delete, the account not checked, and all are left to a person; So that the clean-up never
    # takes down another system; As measured by the entries, the secret by its name only, and nothing of the new cluster in an entry to remove.
    It 'S-DOWN-05: what others use, or what could not be read as a whole, is left to a person' {
        $vault = Get-HVDownIdOf -Group $global:HVDownOld -Kind 'vault' -Name 'azl-old-kv'
        Add-HVDownThing -Id $vault
        $global:HVDown.Names["$vault/secrets"] = @('AZL-OLD-LocalAdminCredential', 'backup-sql-password')
        Add-HVDownCluster -Group $global:HVDownOld -Name 'AZL-OLD' -Vault 'azl-old-kv' -Witness 'azloldwitness' -Secrets @('AZL-OLD-LocalAdminCredential')
        $there = Get-HVDownIdOf -Group $global:HVDownNew -Kind 'machine' -Name 'AZL-N3'
        Add-HVDownThing -Id $there -With @{ properties = @{ status = 'Connected'; detectedProperties = @{ serialNumber = 'ABC1233' } } }
        $global:HVDown.Servers['AZL-N3'].Arc.Id = $there
        # its first record, in the group of the old cluster, has no sign of life any more
        $global:HVDown.Things[(Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name 'AZL-N3')].properties.status = 'Expired'
        $global:HVDown.Says.Addresses += @{ Node = ''; Role = 'Files'; Address = '10.10.50.61' }
        $global:HVDown.Dns['AZL-FS.corp.example'] = @('10.10.50.61')
        $global:HVDown.Fail["$global:HVDownLab/resources"] = 403
        (Invoke-DlRun).Result | Should -Be 'GAPS'
        $e = { param($key) $one = Get-DlEntry $key; "$($one.task)|$($one.says)|$(@($one.others) -join ' + ')|$($one.why)" }
        & $e 'vault:azl-old-kv' | Should -Match '\A\|do not delete\|it holds the secret backup-sql-password, which AZL-OLD does not explain\|.*subscription Lab'
        & $e 'witness:azloldwitness' | Should -Match '\A\|not checked\|\|.*subscription Lab.* 403'
        & $e 'group:rg-azl-old' | Should -Match '\A\|do not delete\|it holds azl-old-kv \(Microsoft\.KeyVault/vaults\), which others use\|'
        & $e 'group:rg-azl-new' | Should -Match '\A\|do not delete\|the new cluster AZL-NEW lives in it \+ it holds AZN-01 \('
        & $e 'dns:AZL-FS@corp.example' | Should -Be '|left to you||its address 10.10.50.61 belongs to the new cluster AZL-NEW'
        # both records of the third server: the one that its agent names, and the one that the record of the cluster names
        @(Get-DownEntries | Where-Object { $_.kind -eq 'machine' -and $_.name -eq 'AZL-N3' } | ForEach-Object { "$($_.task) $($_.where)" } | Sort-Object) |
            Should -Be @('17.7 rg-azl-new', '17.7 rg-azl-old')
        $mine = @(Get-DownEntries | Where-Object { $_.says -eq 'remove' })
        $mine.Count | Should -BeGreaterThan 15
        @($mine | Where-Object { $_.name -match '\A(AZL-NEW|AZN-0\d|azl-new-kv)\z' -or $_.address -match '\A10\.10\.50\.(1\d|6[0-5])\z' -or
                $_.id -match '/(AZL-NEW|AZN-0\d|azl-new-kv)(/|\z)|OU=AZL-NEW,' }) | Should -BeNullOrEmpty
        $text = (Get-HVDownFiles)['takedown.json']
        $text | Should -Not -Match 'nobody else|no one else|vault\.azure\.net'
        @(Get-HVChangeCalls) | Should -BeNullOrEmpty
    }
}

Describe 'The list when the step runs once more' {
    BeforeEach { Initialize-HVDownList }

    # Given the list of an earlier run, a machine that task 17.7 removed since, a server that task 17.4 took out of the old cluster, an account that
    # somebody deleted by hand, and a cluster that is not registered any more; When task 17.3 runs again; Then all of them and the note of task 17.7
    # stay on the list; So that an incomplete read never makes the list shorter; As measured by the entries, the rows of the servers and the note.
    It 'S-DOWN-54: a second run keeps what does not show any more, and what the tasks noted' {
        $null = Invoke-DlRun
        $before = Get-DlEntries
        $tags = Get-DlSection 'nodes'
        Set-DownEntry -Key 'machine:AZL-N2' -Change @{ goneAt = '2026-12-22T11:00:00Z'; goneBy = 'task 17.7' }
        $global:HVDown.Things.Remove((Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name 'AZL-N2'))
        $global:HVDown.Run.Nodes = @($global:HVDown.Run.Nodes | Where-Object { $_.Name -ne 'AZL-N1' })
        $global:HVDown.Says.Addresses = @($global:HVDown.Says.Addresses | Where-Object { $_.Node -ne 'AZL-N1' })
        $global:HVDown.Accounts = @($global:HVDown.Accounts | Where-Object { $_.Name -ne 'AZL-N3' })
        $global:HVDown.Says.Self.Azure = @{ Status = 'NotYet'; Id = ''; Why = '' }
        (Invoke-DlRun).Detail | Should -Be 'the list is there: 21 things; for tasks 17.5, 17.7, 17.8: 18; left to you: 2'
        # the registration ended in between: where the record of the cluster lay stays known
        "$((Read-GuardFile -Kind 'takedown')['cluster'].registration.id)" | Should -Be (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'cluster' -Name 'AZL-OLD')
        Get-DlEntries | Should -Be $before
        "$((Get-DlEntry 'machine:AZL-N2').goneBy) $((Get-DlEntry 'machine:AZL-N2').goneAt)" | Should -Be 'task 17.7 2026-12-22T11:00:00Z'
        "$((Get-DlEntry 'account:AZL-N3').goneAt)|$((Get-DlEntry 'account:AZL-N3').sid)" | Should -Match '\A\|S-1-5-21-'
        $rows = @((Read-GuardFile -Kind 'takedown')['nodes'] | ForEach-Object { "$($_.name) $($_.tag) $($_.dns)" } | Sort-Object)
        $rows | Should -Be @('AZL-N1 ABC1231 10.10.50.21', 'AZL-N2 ABC1232 10.10.50.22', 'AZL-N3 ABC1233 10.10.50.23')
        $tags | Should -Match 'ABC1231'
    }

    # Given a list of another cluster, a list of another server of ours, and one that cannot be read; When task 17.3 runs; Then nothing is written
    # over it, and the row says what to do; So that no list is lost; As measured by the file before and after.
    It 'S-DOWN-54: a list that is not the one of this cluster is not written over: <Name>' -ForEach @(
        @{ Name = 'another cluster'; Says = 'is that of the cluster AZL-LAST, and not of AZL-OLD: move the file .* aside'
            Make = { Set-HVDownFile -Cluster @{ name = 'AZL-LAST' } } }
        @{ Name = 'another server'; Says = 'HV-NODE-09'
            Make = { Set-HVDownFile; $path = Get-GuardFilePath -Kind 'takedown'; $text = [System.IO.File]::ReadAllText($path)
                [System.IO.File]::WriteAllText($path, $text.Replace($env:COMPUTERNAME, 'HV-NODE-09')) } }
        @{ Name = 'not to be read'; Says = 'cannot be read|could not be read'
            Make = { [System.IO.File]::WriteAllText((Get-GuardFilePath -Kind 'takedown'), '{ "cluster": { "name": "AZL-O') } }
    ) {
        & $Make
        $before = (Get-HVDownFiles)['takedown.json']
        $before.Length | Should -BeGreaterThan 20
        $row = Invoke-DlRun
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Match $Says
        (Get-HVDownFiles)['takedown.json'] | Should -Be $before
    }

    # Given a list with a release; When task 17.3 comes up; Then it is left out with the reason, and the list stays; So that what was proven before
    # the release is not read again from servers that may be erased; As measured by the row and the file.
    It 'S-DOWN-54: after a release the task is left out' {
        Set-HVDownFile -Nodes 'AZL-N2 ABC1232' -More @{ released = (New-HVDownReleases ([ordered]@{ ABC1232 = 'released' })) }
        $before = (Get-HVDownFiles)['takedown.json']
        $row = Invoke-DlRun
        "$($row.Result) $($row.Detail)" | Should -Be 'SKIP the servers are released already: OLD-N2 (released). The step goes on with task 17.7'
        (Get-HVDownFiles)['takedown.json'] | Should -Be $before
    }
}

Describe 'The list for an old cluster that was deployed from Azure' {
    BeforeEach {
        Initialize-HVDownList -Kind 'azure'
        $old = $global:HVDownOld
        $script:DlPlace = "$old/providers/Microsoft.ExtendedLocation/customLocations/azl-old-cl"
        Add-HVDownThing -Id (Get-HVDownIdOf -Group $old -Kind 'vault' -Name 'azl-old-kv')
        Add-HVDownCluster -Group $old -Name 'AZL-OLD' -Vault 'azl-old-kv' -Witness 'azloldwitness' -Secrets @('AZL-OLD-LocalAdminCredential')
        Add-HVDownThing -Id $script:DlPlace
        Add-HVDownThing -Id "$old/providers/Microsoft.ResourceConnector/appliances/azl-old-arcbridge"
        Add-HVDownThing -Id "$global:HVDownSub/resourceGroups/rg-net/providers/Microsoft.AzureStackHCI/logicalNetworks/azl-old-net" -With @{
            extendedLocation = @{ name = $script:DlPlace } }
        # a record of a VM in its resource group, and the custom location that the record of its instance names
        $script:DlVm = { param($group, $name, $place)
            $id = "$global:HVDownSub/resourceGroups/$group/providers/Microsoft.HybridCompute/machines/$name"
            Add-HVDownThing -Id $id -With @{ kind = 'HCI' }
            $at = "$id/providers/Microsoft.AzureStackHCI/virtualMachineInstances/default"
            if ($place) { Add-HVDownThing -Id $at -With @{ extendedLocation = @{ name = $place } } } }
        & $script:DlVm 'rg-app' 'APP-VM-03' $script:DlPlace
        & $script:DlVm 'rg-azl-old' 'TEST-VM-09' ''
        & $script:DlVm 'rg-app' 'LAB-VM-01' "$global:HVDownLab/resourceGroups/rg-lab/providers/Microsoft.ExtendedLocation/customLocations/lab-cl"
    }

    # Given an old cluster that was deployed from Azure, empty of VMs, with the record of a VM that runs on the new cluster by now and that lies in
    # another resource group; When step 17 runs; Then it ends after task 17.3 with Microsoft Support first, and that record reads KEEP; So that
    # nobody deletes a record to get on; As measured by tasks 17.4 to 17.9 that are not run, no release, no line that says to delete a record of
    # a VM, the bridge or the custom location, the ids of these on the page, and no call that changes anything.
    It 'S-DOWN-15: the step ends with Microsoft Support first, and the record of a VM that moved is kept' {
        $row = Invoke-DlRun -More '17.4', '17.5', '17.6', '17.7', '17.8', '17.9'
        $row.Result | Should -Be 'STOP'
        $row.Detail | Should -Match '\AMicrosoft Support first: .* the step ends here\. .*; the list is there: 25 things; left to you: 24\z'
        @($script:DlRun.Rows | Where-Object { $_.Id -notin '17.1', '17.3' } | ForEach-Object { "$($_.Id) $($_.Result)" }) |
            Should -Be @(4..9 | ForEach-Object { "17.$_ LEFT" })
        @(Get-DownReleases).Count | Should -Be 0
        $all = @(Get-DownEntries)
        @($all | Where-Object { $_.task -or $_.says -notin 'left to you', 'do not delete', 'keep' }) | Should -BeNullOrEmpty
        @($all | Where-Object { $_.says -eq 'left to you' -and $_.why -notlike 'Microsoft Support first: *' }) | Should -BeNullOrEmpty
        $of = { param($kind) @($all | Where-Object { $_.kind -eq $kind } | ForEach-Object { "$($_.name) $($_.where) $($_.says): $($_.why)" } | Sort-Object) }
        $ask = 'Microsoft Support first: nobody knows here what goes with it when it is deleted: Microsoft Support says it'
        & $of 'vm' | Should -Be @('APP-VM-03 rg-app keep: the VM APP-VM-03 was found on the new cluster', "TEST-VM-09 rg-azl-old do not delete: $ask")
        & $of 'bridge' | Should -Be @("azl-old-arcbridge rg-azl-old do not delete: $ask")
        & $of 'location' | Should -Be @("azl-old-cl rg-azl-old do not delete: $ask")
        $page = (Get-HVDownFiles)['takedown.html']
        $net = "$global:HVDownSub/resourceGroups/rg-net/providers/Microsoft.AzureStackHCI/logicalNetworks/azl-old-net"
        foreach ($id in @(@($all | ForEach-Object { $_.id }) + $net)) { $page.Contains($id) | Should -BeTrue -Because $id }
        $said = ($global:HVConsole -join "`n") -replace '(?s)\A.*?(?=What the old cluster left)', ''
        foreach ($text in $page, $said) {
            $text | Should -Match 'Microsoft Support first'
            $text | Should -Not -Match '(?i)(?<!do not |says to |right before you )\bdelete\b'
        }
        @(Get-HVChangeCalls) | Should -BeNullOrEmpty
    }

    # Given the same cluster, and a record of a VM in another resource group of which Azure does not say on which cluster it lies; When task 17.3
    # writes the list; Then that record is named as not checked; So that nobody takes the list for whole; As measured by the entry and the row.
    It 'S-DOWN-15: a record of a VM that Azure does not explain is named' {
        & $script:DlVm 'rg-app' 'LOST-VM-02' ''
        (Invoke-DlRun).Detail | Should -Match 'left to you: 24; NOT CHECKED: 1\z'
        @(Get-DownEntries | Where-Object { $_.says -eq 'not checked' } | ForEach-Object { "$($_.kind) $($_.why)" }) |
            Should -Be @('vm Azure does not say on which cluster these lie: LOST-VM-02 (resource group rg-app)')
    }
}
