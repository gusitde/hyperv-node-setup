# What task 17.3 of chapter 2 never leaves to a task: what belongs to the new cluster, and what could not be read (AzureLocalCluster/Down/List*.ps1;
# S-DOWN-53, -54, -56). The old cluster, Azure, the directory and DNS are stand-ins. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The row of task 17.3 after a run.
    function script:Invoke-DlRun { return @((Invoke-HVEntryRun -Key 17 -Ids '17.1', '17.3').Rows | Where-Object { $_.Id -eq '17.3' })[0] }
    # An entry of the list as one text: its task, what it says, who uses it, and why.
    function script:Get-DlText {
        param([string]$Key)
        $one = @(Get-DownEntries | Where-Object { $_.key -eq $Key })[0]
        return "$($one.task)|$($one.says)|$(@($one.others) -join ' + ')|$($one.why)"
    }
    # The entries of some kinds that a task removes.
    function script:Get-DlRemoved { param([string[]]$Kinds) return @(Get-DownEntries | Where-Object { $_.kind -in $Kinds -and $_.says -eq 'remove' }) }
    # The first server of the new cluster with that name and that address: in the parameters, on the cluster, in the directory and in DNS.
    function script:Set-DlFirst {
        param([string]$Name, [string]$Address)
        $list = @(1..3 | ForEach-Object {
                [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" } })
        $list[0].name = $Name
        $list[0].address = $Address
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $list })
        $global:HVDown.Live = @{ $Name = 'AZL-NEW' }
        $global:HVDown.Dns["$Name.corp.example"] = @($Address)
        $script:DlNodes = @(@{ Name = $Name; State = 'Up'; Serial = 'ABC1231' })
        Mock Get-ChapterTwoClusterBase { @{ Name = 'AZL-NEW'; Domain = 'corp.example'; Nodes = $script:DlNodes } }
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDown -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The list and what belongs to the new cluster' {
    BeforeEach {
        Initialize-HVDownList
        $script:DlFirstId = Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name 'AZL-N1'
    }

    # Given a first server that kept its old name and its old address in the new cluster; When task 17.3 writes the list; Then its machine, its account and
    # its name in DNS read keep, and the name of a role that leads to its address is left to the person; So that the clean-up never takes the new
    # cluster apart; As measured by these entries, and by no entry to remove that bears its name or its address.
    It 'S-DOWN-56: a first server that kept its old name stays' {
        Set-DlFirst -Name 'AZL-N1' -Address '10.10.50.21'
        (Invoke-DlRun).Result | Should -Be 'OK'
        foreach ($key in 'machine:AZL-N1', 'account:AZL-N1', 'dns:AZL-N1@corp.example') {
            Get-DlText $key | Should -Match '\A\|keep\|.*\|AZL-N1 is the name of a server of the new cluster AZL-NEW\z' -Because $key
        }
        Get-DlText 'dns:AZL-FS@corp.example' | Should -Be '|left to you||its address 10.10.50.21 belongs to the new cluster AZL-NEW'
        $mine = Get-DlRemoved 'cluster', 'app', 'machine', 'account', 'dns'
        $mine.Count | Should -BeGreaterThan 10
        @($mine | Where-Object { $_.name -eq 'AZL-N1' -or $_.address -eq '10.10.50.21' -or $_.node -eq 'AZL-N1' }) | Should -BeNullOrEmpty
    }

    # Given a first server with a new name that kept its old address, and that works under its old machine record in Azure; When task 17.3 writes the list;
    # Then the record reads do not delete, the old name in DNS is left to the person, and only its old account goes; So that the new cluster keeps
    # its server in Azure; As measured by the entries, once for a record that is connected, and once for one that the new cluster names.
    It 'S-DOWN-56: a machine record that the new cluster works with stays' {
        Set-DlFirst -Name 'AZN-01' -Address '10.10.50.21'
        $global:HVDown.Things[$script:DlFirstId].properties.status = 'Connected'
        (Invoke-DlRun).Result | Should -Be 'OK'
        Get-DlText 'machine:AZL-N1' | Should -Match '\A\|do not delete\|\|it is connected to Azure while the old cluster has no such server that runs'
        Get-DlText 'dns:AZL-N1@corp.example' | Should -Be '|left to you||its address 10.10.50.21 belongs to the new cluster AZL-NEW'
        Get-DlText 'account:AZL-N1' | Should -Be '17.8|remove||'
        $global:HVDown.Things[$script:DlFirstId].properties.status = 'Disconnected'
        Add-HVDownCluster -Group $global:HVDownNew -Name 'AZL-NEW' -Vault 'azl-new-kv' -Machines @($script:DlFirstId)
        (Invoke-DlRun).Result | Should -Be 'OK'
        Get-DlText 'machine:AZL-N1' | Should -Be '|do not delete|the cluster AZL-NEW (resource group rg-azl-new) has it as one of its servers|'
    }

    # Given a server of the old cluster whose agent names one record in Azure and whose cluster names another one, which is connected as well; When task
    # 17.3 writes the list; Then the second one reads do not delete; and When it is not connected; Then it goes with the first; So that no record goes
    # under which something else works; As measured by both entries.
    It 'S-DOWN-56: a second record of a server stays while something works under it' {
        $its = Get-HVDownIdOf -Group "$global:HVDownSub/resourceGroups/rg-arc" -Kind 'machine' -Name 'AZL-N2'
        Add-HVDownThing -Id $its -With @{ properties = @{ status = 'Connected'; detectedProperties = @{ serialNumber = 'ABC1232' } } }
        $global:HVDown.Servers['AZL-N2'].Arc.Id = $its
        $second = "machine:AZL-N2#$(Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name 'AZL-N2')"
        (Invoke-DlRun).Result | Should -Be 'OK'
        Get-DlText 'machine:AZL-N2' | Should -Be '17.7|remove||'
        Get-DlText $second | Should -Match '\A\|do not delete\|\|it is connected to Azure, and the agent of AZL-N2 names another one: something works under'
        $global:HVDown.Things[(Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name 'AZL-N2')].properties.status = 'Expired'
        (Invoke-DlRun).Result | Should -Be 'OK'
        Get-DlText $second | Should -Be '17.7|remove||'
    }

    # Given a new cluster of which no server answers; When task 17.3 writes the list; Then no machine, account or name in DNS is left to a task; and When it
    # answers in the next run; Then they are; So that nothing goes of which nobody could say whose it is; As measured by the entries of both runs.
    It 'S-DOWN-56: while the new cluster cannot be read, no task removes what it could use' {
        $global:HVDown.Live = @{}
        $row = Invoke-DlRun
        $row.Result | Should -Be 'GAPS'
        Get-DlRemoved 'machine', 'account', 'dns' | Should -BeNullOrEmpty
        Get-DlText 'account:AZL-N2' | Should -Match '\A\|not checked\|\|whether the new cluster AZL-NEW uses it is not known: it could not be read \('
        @(Get-DlRemoved 'cluster', 'app').Count | Should -Be 2
        $global:HVDown.Live = @{ 'AZN-01' = 'AZL-NEW' }
        (Invoke-DlRun).Result | Should -Be 'OK'
        @(Get-DlRemoved 'machine', 'account', 'dns').Count | Should -Be 17
    }
}

Describe 'The list and what could not be read' {
    BeforeEach { Initialize-HVDownList }

    # Given a directory and a DNS server that do not answer, a server of the old cluster that does not either and whose service tag nobody knows, and a
    # record of the cluster that shows a part only; When task 17.3 writes the list; Then each of these stands there as not checked with the
    # reason, and no task removes it; So that a gap is seen before the servers are erased; As measured by the entries and the row.
    It 'S-DOWN-53: what could not be read is not checked, and a later run reads it' {
        $arc = "$(Get-HVDownIdOf -Group $global:HVDownOld -Kind 'cluster' -Name 'AZL-OLD')/arcSettings/default"
        $global:HVDown.DirectoryFails = 'The server is not operational.'
        $global:HVDown.DnsFails = 'The DNS server does not answer.'
        $global:HVDown.Fail[$arc] = 403
        $global:HVDown.Run.Nodes[2].Tag = ''
        $third = $global:HVDown.Servers['AZL-N3']
        $global:HVDown.Servers.Remove('AZL-N3')
        $row = Invoke-DlRun
        # without DNS nobody can say which addresses the new cluster has: no machine is left to a task either
        "$($row.Result): $($row.Detail)" | Should -Be ('GAPS: the list is there: 19 things; for tasks 17.5: 1; left to you: 2; NOT CHECKED: 16; ' +
            'no service tag is known of AZL-N3, so task 17.6 releases nothing')
        Get-DlRemoved 'machine', 'account', 'dns' | Should -BeNullOrEmpty
        Get-DlText 'account:AZL-OLD' | Should -Be '|not checked||The server is not operational'
        Get-DlText 'dns:AZL-N2@corp.example' | Should -Be '|not checked||The DNS server does not answer'
        Get-DlText 'app:?AZL-OLD' | Should -Match '\A\|not checked\|\|with which applications AZL-OLD signs in to Azure could not be read \('
        Get-DlText 'machine:AZL-N3' | Should -Match '\A\|do not delete\|\|only its name says that it is AZL-N3: no service tag proves it'
        Get-DlText 'group:rg-azl-old' | Should -Match '\A\|do not delete\|it holds AZL-N3 \(Microsoft\.HybridCompute/machines\)\|'
        $global:HVDown.DirectoryFails = ''
        $global:HVDown.DnsFails = ''
        $global:HVDown.Fail = @{}
        $global:HVDown.Servers['AZL-N3'] = $third
        $row = Invoke-DlRun
        "$($row.Result): $($row.Detail)" | Should -Be 'OK: the list is there: 21 things; for tasks 17.5, 17.7, 17.8: 19; left to you: 2'
    }

    # Given an old cluster that does not say its names; When task 17.3 runs; Then it fails and writes no list; So that no list is taken for whole that
    # was made without the cluster; As measured by the row and the file.
    It 'S-DOWN-53: without the cluster itself there is no list' {
        $global:HVDown.Says.NamesFail = 'The cluster service is not running.'
        $row = Invoke-DlRun
        "$($row.Result): $($row.Detail)" | Should -Match '\AFAIL: .*The cluster service is not running'
        (Get-HVDownFiles)['takedown.json'] | Should -Be ''
    }
}
