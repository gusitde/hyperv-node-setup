# The entries of the list of step 17 (Down/ListFile.ps1, S-DOWN-50), and whether a thing on it is still there (Down/ListThere.ps1, S-DOWN-51).
# The stand-ins are Helpers/Extra.DownList.ps1 and Extra.DownWorld.ps1: no test asks a real Azure, directory or DNS server. Fictional
# names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:DeKeys = 'key', 'kind', 'name', 'where', 'id', 'sid', 'address', 'node', 'task', 'says', 'why', 'others', 'looked', 'readAt', 'goneAt', 'goneBy'
    # An entry of the old cluster in the world of the test: a machine, the account of AZL-N2, its DNS record ...
    function script:Get-DeEntry {
        param([string]$Kind, [hashtable]$With = @{})
        $id = { param($k, $n) Get-HVDownIdOf -Group $global:HVDownOld -Kind $k -Name $n }
        $machine = & $id 'machine' 'AZL-N2'
        $of = @{ machine = @('machine:AZL-N2', @{ id = $machine }); cluster = @('cluster:AZL-OLD', @{ id = (& $id 'cluster' 'AZL-OLD') })
            witness = @('witness:azloldwitness', @{ id = (& $id 'witness' 'azloldwitness') }); group = @('group:rg-azl-old', @{ id = $global:HVDownOld })
            lock = @('lock:keep', @{ id = "$machine/providers/Microsoft.Authorization/locks/keep" })
            account = @('account:AZL-N2', @{ sid = 'S-1-5-21-1-2-3-3003'; id = 'CN=AZL-N2,OU=Clusters,DC=corp,DC=example' })
            dns = @('dns:AZL-N2@corp.example', @{ where = 'corp.example'; address = '10.10.50.22' })
            app = @('app:AZL-OLD', @{ id = 'dddddddd-0000-0000-0000-0000000000a1' }) }
        $fields = $of[$Kind][1]
        foreach ($key in $With.Keys) { $fields[$key] = $With[$key] }
        return (New-HVDownEntry -Key $of[$Kind][0] -With $fields)
    }
    # How such an entry stands, in one text: 'gone', or 'not checked: <why>'.
    function script:Get-DeState {
        param([string]$Kind, [hashtable]$With = @{})
        $entry = Get-DeEntry -Kind $Kind -With $With
        $now = Get-DownEntryState -Entry $entry
        Test-DownEntry -Entry $entry | Should -Be $now.State
        return "$($now.State)$(if ($now.Why) { ": $($now.Why)" })"
    }
    # The SID of an account in the directory of the test.
    function script:Get-DeSid { param([string]$Name) return @($global:HVDown.Accounts | Where-Object { $_.Name -eq $Name })[0].Sid }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDown, HVDownNames -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The entries of the list' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given a list with one entry, and one with several; When a task reads them and changes fields of one; Then every field of the contract
    # is there, others is a list and looked a number, a time stays the text that was written, only the changed fields differ, and
    # every other section of the file stays; So that the tasks after 17.3 can rely on one shape; As measured by the entries and the file.
    It 'S-DOWN-50: every entry has every field, and a change touches only the fields that it names' {
        Set-HVDownFile -More @{ list = @(New-HVDownEntry 'account:AZL-N2' @{ sid = 'S-1-5-21-1-2-3-3003'; task = '17.8'; others = @('one user') }) }
        $one = @(Get-DownEntries)
        $one.Count | Should -Be 1
        @($one[0].Keys | Sort-Object) | Should -Be @($script:DeKeys | Sort-Object)
        "$($one[0].readAt)|$($one[0].goneAt)|$($one[0].kind)|$($one[0].name)" | Should -Be '2026-12-22T09:00:00Z||account|AZL-N2'
        ($one[0].others -is [array]) | Should -BeTrue
        $one[0].looked | Should -BeOfType [int]
        Set-DownEntry -Key 'account:AZL-N2' -Change @{ goneAt = '2026-12-23T10:00:00Z'; goneBy = 'task 17.8' }
        $after = @(Get-DownEntries)[0]
        "$($after.goneAt) $($after.goneBy) $($after.sid) $($after.task) $($after.others)" |
            Should -Be '2026-12-23T10:00:00Z task 17.8 S-1-5-21-1-2-3-3003 17.8 one user'

        $release = New-HVDownReleases @{ ABC1232 = 'cleared' }
        $three = @('account:AZL-N2', 'account:AZL-N3', 'dns:AZL-N2@corp.example' | ForEach-Object { New-HVDownEntry $_ })
        Set-HVDownFile -More @{ list = $three; released = $release; files = [ordered]@{ unexplained = 0 } }
        $before = Read-GuardFile -Kind 'takedown'
        Set-DownEntry -Key 'account:AZL-N3' -Change @{ says = 'do not delete'; others = @('a', 'b'); looked = 3 }
        $now = Read-GuardFile -Kind 'takedown'
        foreach ($name in 'cluster', 'nodes', 'released', 'files') {
            (ConvertTo-Json $now[$name] -Depth 6) | Should -BeExactly (ConvertTo-Json $before[$name] -Depth 6) -Because $name
        }
        @(Get-DownEntries | ForEach-Object { "$($_.key) $($_.says) $($_.others -join '+') $($_.looked)" }) | Should -Be @(
            'account:AZL-N2 left to you  0', 'account:AZL-N3 do not delete a+b 3', 'dns:AZL-N2@corp.example left to you  0')
    }

    # Given no list, a list without that key, one that holds the key twice, and a file that cannot be read; When a change is asked for, or a
    # field that no entry has, or the key itself; Then it throws and the file is as it was; So that no note is lost without a word; As
    # measured by the errors and the bytes of the file.
    It 'S-DOWN-50: a key, a field or a file that is not right throws, and nothing is written' {
        @(Get-DownEntries).Count | Should -Be 0
        { Set-DownEntry -Key 'account:AZL-N2' -Change @{ goneAt = 'x' } } | Should -Throw '*holds 0 entries with the key account:AZL-N2*'
        Set-HVDownFile
        @(Get-DownEntries).Count | Should -Be 0
        Set-HVDownFile -More @{ list = @((New-HVDownEntry 'account:AZL-N2'), (New-HVDownEntry 'account:AZL-N2'), (New-HVDownEntry 'dns:AZL-N2@corp.example')) }
        $was = Get-HVDownFiles
        { Set-DownEntry -Key 'account:AZL-N2' -Change @{ goneAt = 'x' } } | Should -Throw '*holds 2 entries*'
        { Set-DownEntry -Key 'dns:AZL-N2@corp.example' -Change @{ gone = 'x' } } | Should -Throw '*has no field gone that can be changed*'
        { Set-DownEntry -Key 'dns:AZL-N2@corp.example' -Change @{ key = 'x' } } | Should -Throw '*has no field key that can be changed*'
        (Get-HVDownFiles)['takedown.json'] | Should -BeExactly $was['takedown.json']
        [System.IO.File]::WriteAllText((Get-GuardFilePath -Kind 'takedown'), '{ "list": ')
        { Get-DownEntries } | Should -Throw
        { Set-DownEntry -Key 'account:AZL-N2' -Change @{ goneAt = 'x' } } | Should -Throw
        [System.IO.File]::ReadAllText((Get-GuardFilePath -Kind 'takedown')) | Should -BeExactly '{ "list": '
    }

    # Given what a list held and what a new run found; When the two are joined; Then the new entry takes the place of the old one, an entry that
    # does not show any more stays with its notes, a failed read keeps the id and the SID of the earlier one, and an entry with a
    # question mark goes when its read worked this time; So that a run that saw less never makes the list shorter; As measured by the entries.
    It 'S-DOWN-50: a list that is written again keeps what does not show any more, and what a failed read did not find' {
        $old = @((New-HVDownEntry 'account:AZL-N2' @{ sid = 'S-2'; id = 'CN=AZL-N2'; says = 'remove' }), (New-HVDownEntry 'account:AZL-N3' @{ sid = 'S-3' }),
            (New-HVDownEntry 'lock:?rg-azl-old'), (New-HVDownEntry 'dns:AZL-N3@corp.example' @{ goneAt = '2026-12-22T11:00:00Z' })) |
            ForEach-Object { ConvertTo-DownEntry -From $_ }
        $new = @((New-HVDownEntry 'account:AZL-N2' @{ says = 'not checked'; why = 'the directory did not answer' }), (New-HVDownEntry 'vault:azl-old-kv'))
        $new = @($new | ForEach-Object { ConvertTo-DownEntry -From $_ })
        $all = @(Join-DownEntries -Old $old -New $new)
        @($all | ForEach-Object { $_.key }) | Should -Be @('account:AZL-N2', 'vault:azl-old-kv', 'account:AZL-N3', 'dns:AZL-N3@corp.example')
        "$($all[0].says) $($all[0].sid) $($all[0].id)" | Should -Be 'not checked S-2 CN=AZL-N2'
        $all[3].goneAt | Should -Be '2026-12-22T11:00:00Z'
        @(Join-DownEntries -Old @() -New $new).Count | Should -Be 2
        @(Join-DownEntries -Old $old -New @()).Count | Should -Be 3
    }
}

Describe 'Whether a thing on the list is still there' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVDownWorld
        Install-HVDownMocks
    }

    # Given things in Azure that are there, that are gone, that Azure refuses to show, and a subscription or a new cluster that does not show
    # either; When it is asked whether each is still there; Then gone comes only with the answer 404 and a control read that found the
    # subscription and a server of the new cluster; every other answer is not checked, with its reason; So that a missing right or a
    # sign-in to another tenant never reads as a clean-up; As measured by the answers.
    It 'S-DOWN-51: a thing in Azure is gone only when Azure shows what must be there' {
        foreach ($kind in 'machine', 'cluster', 'witness', 'group') { Get-DeState $kind | Should -Be 'there' -Because $kind }
        Get-DeState 'lock' | Should -Be 'gone'
        $machine = (Get-DeEntry 'machine').id
        $global:HVDown.Things.Remove($machine)
        Get-DeState 'machine' | Should -Be 'gone'
        $global:HVDown.Fail[$machine] = 403
        Get-DeState 'machine' | Should -Be 'not checked: Azure answered 403 to a read of AZL-N2'
        $global:HVDown.Fail[$machine] = 'The request timed out.'
        Get-DeState 'machine' | Should -Be 'not checked: The request timed out'
        $global:HVDown.Fail.Clear()
        $new = Get-HVDownIdOf -Group $global:HVDownNew -Kind 'machine' -Name 'AZN-01'
        $kept = $global:HVDown.Things[$new]
        $global:HVDown.Things.Remove($new)
        Get-DeState 'machine' | Should -Be 'not checked: Azure shows no server of the new cluster AZL-NEW either: the read proves nothing'
        $global:HVDown.Things[$new] = $kept
        $other = "/subscriptions/99999999-9999-9999-9999-999999999999/resourceGroups/rg-azl-old/providers/Microsoft.HybridCompute/machines/AZL-N2"
        Get-DeState 'machine' @{ id = $other } |
            Should -Be 'not checked: Azure does not show the subscription 99999999-9999-9999-9999-999999999999 to your account'
        Get-DeState 'machine' @{ id = '' } | Should -Be 'not checked: the list holds no id of it in Azure'
        $global:HVDown.Things.Remove($global:HVDownOld)
        Get-DeState 'group' | Should -Be 'gone'
    }

    # Given an account that is there, one that was removed, one that was made again with the same name, a directory that does not answer or shows
    # nothing, and a domain that still knows the old SID; When it is asked; Then the SID decides and not the name, and an account that is hidden
    # from you is not checked; So that nobody signs off an account that can still sign in; As measured by the answers.
    It 'S-DOWN-51: an account is found by its SID, and gone only when the domain does not know it any more' {
        $sid = Get-DeSid 'AZL-N2'
        Get-DeState 'account' @{ sid = $sid } | Should -Be 'there'
        $mine = @($global:HVDown.Accounts | Where-Object { $_.Name -eq 'AZL-N2' })[0]
        $mine.Hidden = $true
        Get-DeState 'account' @{ sid = $sid } | Should -BeLike 'not checked: the domain still knows the name AZL-N2 with its old SID*'
        $mine.Sid = 'S-1-5-21-1-2-3-9999'
        Get-DeState 'account' @{ sid = $sid } | Should -Be 'gone' -Because 'the name belongs to another account now'
        $global:HVDown.Accounts = @($global:HVDown.Accounts | Where-Object { $_.Name -ne 'AZL-N2' })
        Get-DeState 'account' @{ sid = $sid } | Should -Be 'gone'
        Get-DeState 'account' @{ sid = '' } | Should -Be 'gone'
        $global:HVDown.Accounts = @($global:HVDown.Accounts | Where-Object { $_.Name -notlike 'AZN-*' })
        Get-DeState 'account' @{ sid = $sid } |
            Should -Be 'not checked: the directory shows no account of a server of the new cluster either: the read proves nothing'
        $global:HVDown.DirectoryFails = 'Unable to contact the server.'
        Get-DeState 'account' @{ sid = $sid } | Should -Be 'not checked: Unable to contact the server'
    }

    # Given a name in DNS that leads to the old address, to another one, to both, or to none, and a DNS server that does not answer or shows no
    # server of the new cluster; When it is asked; Then the old record is there as long as the old address shows, and a name without an old
    # address on the list stays open while it leads anywhere; So that the record of a new server is never taken for the old one; As
    # measured by the answers and by the server that was asked.
    It 'S-DOWN-51: a DNS record is there as long as the name leads to the old address' {
        Get-DeState 'dns' | Should -Be 'there'
        $name = 'AZL-N2.corp.example'
        $global:HVDown.Dns[$name] = @('10.10.50.12')
        Get-DeState 'dns' | Should -Be 'gone'
        $global:HVDown.Dns[$name] = @('10.10.50.12', '10.10.50.22')
        Get-DeState 'dns' | Should -Be 'there'
        Get-DeState 'dns' @{ address = '' } |
            Should -Be 'not checked: AZL-N2 leads to 10.10.50.12, 10.10.50.22, and the list does not say which address was the old one'
        $global:HVDown.Dns.Remove($name)
        Get-DeState 'dns' | Should -Be 'gone'
        Get-DeState 'dns' @{ address = '' } | Should -Be 'gone'
        Should -Invoke Resolve-DnsName -ParameterFilter { $Type -eq 'A' -and $Server -ne 'dc-01.corp.example' } -Times 0 -Exactly
        $global:HVDown.Dns.Remove('AZN-01.corp.example')
        Get-DeState 'dns' | Should -Be 'not checked: DNS shows no server of the new cluster either: the read proves nothing'
        $global:HVDown.DnsFails = 'This operation returned because the timeout period expired.'
        Get-DeState 'dns' | Should -Be 'not checked: This operation returned because the timeout period expired'
    }

    # Given the registration app, a witness on a file share, and an entry that stands for a list that could not be read; When it is asked; Then
    # the app is gone only when Entra ID shows another one, the folder of the old cluster decides about the share, and such an entry is gone with
    # the thing that its list was of, and never there; So that every kind of entry has an answer that is true; As measured by the answers.
    It 'S-DOWN-51: an app, a file share and an entry that could not be read have their own proof' {
        $global:HVDown.Apps = @(@{ Id = 'dddddddd-0000-0000-0000-0000000000a1'; Name = 'AZL-OLD' }
            @{ Id = 'dddddddd-0000-0000-0000-0000000000b2'; Name = 'Other' })
        Get-DeState 'app' | Should -Be 'there'
        $global:HVDown.Apps = @($global:HVDown.Apps[1])
        Get-DeState 'app' | Should -Be 'gone'
        $global:HVDown.Apps = @()
        Get-DeState 'app' | Should -Be 'not checked: Entra ID shows your account no application at all: the read proves nothing'

        $folder = Join-Path (Get-HVFolder) 'witness'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder $global:HVDownId))
        @(Get-DownListShareNames -Path $folder) | Should -Be @($global:HVDownId)
        Mock Get-DownListShareNames { if ($Path -ne '\\fs-01\witness') { throw "The network path $Path was not found." }; @($global:HVDownNames) }
        $global:HVDownNames = @('other', $global:HVDownId)
        $mine = @{ id = "\\fs-01\witness\$global:HVDownId" }
        Get-DeState 'witness' $mine | Should -Be 'not checked: which folder on the share is that of the old cluster is not known'
        Set-HVDownFile -Cluster @{ uniqueId = "{$global:HVDownId}" }
        Get-DeState 'witness' $mine | Should -Be 'there'
        $global:HVDownNames = @('other')
        Get-DeState 'witness' $mine | Should -Be 'gone'
        Get-DeState 'witness' @{ id = '\\fs-01\witness' } |
            Should -Be 'not checked: which folder on the share is that of the old cluster is not known'
        Get-DeState 'witness' @{ id = "\\fs-02\witness\$global:HVDownId" } |
            Should -Be 'not checked: The network path \\fs-02\witness was not found'
    }

    # Given an entry that stands for a list that could not be read (the locks of a group, the roles of a server, the watch over it); When it is
    # asked; Then it is never there: gone when the group or the machine itself is gone, and not checked otherwise; the roles stay open, for
    # Azure keeps them; So that a read that failed once is not taken for a clean answer later; As measured by the answers.
    It 'S-DOWN-51: an entry for a list that could not be read is gone only with the thing that the list was of' {
        $machine = (Get-DeEntry 'machine').id
        $state = { param($key, $id) $now = Get-DownEntryState -Entry (New-HVDownEntry $key @{ id = $id }); "$($now.State)$(if ($now.Why) { ": $($now.Why)" })" }
        $open = 'not checked: it could not be read when the list was written'
        & $state 'lock:?rg-azl-old' $global:HVDownOld | Should -Be $open
        & $state 'monitor:?AZL-N2' $machine | Should -Be $open
        $global:HVDown.Things.Remove($machine)
        $global:HVDown.Things.Remove($global:HVDownOld)
        & $state 'lock:?rg-azl-old' $global:HVDownOld | Should -Be 'gone'
        & $state 'monitor:?AZL-N2' $machine | Should -Be 'gone'
        & $state 'role:?AZL-N2' $machine | Should -Be $open
        & $state 'app:?AZL-OLD' '' | Should -Be $open
    }
}
