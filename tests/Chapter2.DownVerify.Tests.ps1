# Task 17.9 of chapter 2 as a whole (AzureLocalCluster/Down/Verify*.ps1; S-DOWN-12, S-DOWN-59): the last look at the list, the page, and the end of
# the old cluster in the files. The list is written by task 17.3 in the same test world. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:DvList = ''
    # The world with the list that task 17.3 wrote: made once, and the same for every test.
    function script:Initialize-DvWorld {
        Initialize-HVDownList
        $path = Get-GuardFilePath -Kind 'takedown'
        if (-not $script:DvList) {
            $null = Invoke-HVEntryRun -Key 17 -Ids '17.1', '17.3'
            $script:DvList = [System.IO.File]::ReadAllText($path)
        }
        [System.IO.File]::WriteAllText($path, $script:DvList)
        $global:HVConsole.Clear()
    }
    # The row of task 17.9 after a run, as 'result: what it says'.
    function script:Invoke-DvRun { $row = @((Invoke-HVEntryRun -Key 17 -Ids '17.9').Rows)[0]; return "$($row.Result): $($row.Detail)" }
    # The page as a person reads it: its texts, without its marks.
    function script:Get-DvPage {
        $html = (Get-HVDownFiles)['takedown.html'] -replace '(?s)<style>.*?</style>', ''
        return ([System.Net.WebUtility]::HtmlDecode(($html -replace '(?s)<[^>]+>', '|')) -replace '\s+', ' ' -replace '(\s*\|\s*)+', '|')
    }
    # The part of the page below one of its headings, up to the next heading. '' without that heading.
    function script:Get-DvPart {
        param([string]$Title)
        $html = (Get-HVDownFiles)['takedown.html']
        $part = [regex]::Match($html, "(?s)<h2>$([regex]::Escape($Title))</h2>(.*?)(?=<h2>)").Groups[1].Value
        return ([System.Net.WebUtility]::HtmlDecode(($part -replace '(?s)<[^>]+>', '|')) -replace '\s+', ' ' -replace '(\s*\|\s*)+', '|')
    }
    # A thing of the old cluster that is not in Azure any more.
    function script:Remove-DvThing {
        param([string]$Kind, [string]$Name, [string]$Group = $global:HVDownOld)
        $global:HVDown.Things.Remove((Get-HVDownIdOf -Group $Group -Kind $Kind -Name $Name))
    }
    # A note of a task in the list: the thing was gone when it removed it.
    function script:Set-DvNote { param([string]$Key, [string]$By) Set-DownEntry -Key $Key -Change @{ goneAt = '2026-12-22T11:00:00Z'; goneBy = $By } }
    # The releases that task 17.6 wrote, with what steps 13 and 14 noted in them.
    function script:Set-DvReleases {
        param([string]$Second, [string]$Third)
        Save-DownSections -Sections ([ordered]@{ released = (New-HVDownReleases ([ordered]@{ ABC1232 = $Second; ABC1233 = $Third })) })
    }
    function script:Get-DvEntry { param([string]$Key) return @(Get-DownEntries | Where-Object { $_.key -eq $Key })[0] }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDown -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The last look at the list' {
    BeforeEach {
        Initialize-DvWorld
        Save-ChapterTwoDrainRecord -Record @{ Cluster = 'AZL-OLD'; Node = 'AZL-N1'; RecordedAt = '2026-12-20T09:00:00Z'; PausedAt = '2026-12-20T09:05:00Z'
            ResumedAt = ''; InPlacement = $false; Vms = @(); Roles = @(); Found = $false }
    }

    # Given a list, a directory that does not answer, and an Azure that shows neither the old things nor a machine of the new cluster; When task 17.9
    # writes the page; Then these things read not checked and not gone, and the page says that the take-down is not finished; So that nobody signs
    # off a clean-up that was not seen; As measured by the counts, the part Gone, no sentence that nothing was changed, the row, and the
    # record of the pause and the note of task 17.7, which stay as they were.
    It 'S-DOWN-12: what could not be read is never gone, and the page says that the work is not finished' {
        Set-DvNote 'machine:AZL-N2' 'task 17.7'
        foreach ($name in 'AZL-N2', 'AZL-N3') { Remove-DvThing 'machine' $name }
        Remove-DvThing 'cluster' 'AZL-OLD'
        Remove-DvThing 'machine' 'AZN-01' $global:HVDownNew
        $global:HVDown.DirectoryFails = 'The server is not operational.'
        $global:HVDown.Dns.Remove('AZL-N2.corp.example')
        $before = Get-HVDownFiles
        Invoke-DvRun | Should -Be ('GAPS: gone: 1 of 21; still there for a task of step 17: 9; NOT CHECKED: 9; left to you: 2; ' +
            'not cleared: AZL-N2, AZL-N3')
        $page = Get-DvPage
        $page | Should -Match '\|GONE\|1\|of 21 on the list\|STILL THERE\|9\|for a task of step 17\|NOT CHECKED\|9\|never counted as gone\|LEFT TO YOU\|2\|'
        $page | Should -Match '\|THE TAKE-DOWN IS NOT FINISHED\.\|AZL-N2: it is not released\.\|AZL-N3: it is not released\.\|'
        $page | Should -Match '\|9 thing\(s\) were not checked\.\|'
        $page | Should -Not -Match '(?i)nothing (was|is) changed|changed nothing|nobody else|no one else'
        Get-DvPart 'Gone' | Should -Match ('\|FOUND GONE\|DNS record AZL-N2 \(10\.10\.50\.22\)\|zone corp\.example\|no task noted it\|' +
            '20\d\d-\d\d-\d\d \d\d:\d\d UTC\|\z')
        $open = Get-DvPart 'Not checked'
        foreach ($thing in 'Cluster record AZL-OLD', 'Machine record AZL-N2', 'Machine record AZL-N3', 'Computer account AZL-FS$') {
            $open.Contains($thing) | Should -BeTrue -Because $thing
        }
        $open | Should -Match 'Azure shows no server of the new cluster AZL-NEW either: the read proves nothing'
        $open | Should -Match 'The server is not operational'
        "$((Get-DvEntry 'machine:AZL-N2').goneBy)|$((Get-DvEntry 'machine:AZL-N3').goneAt)|$((Get-DvEntry 'account:AZL-N3').goneAt)" | Should -Be 'task 17.7||'
        (Get-HVDownFiles)['drain.json'] | Should -Be $before['drain.json']
        @(Get-HVChangeCalls) | Should -BeNullOrEmpty
    }

    # Given an old cluster of which one server is cleared and the other one is being installed; When task 17.9 runs; Then the record of the pause of step 11
    # stays open; and When the other one is cleared too; Then it is closed with the time, and the list with it; So that the guard of step 11 ends with
    # the old cluster and not before; As measured by both files, by the row, and by a third run that changes nothing in them.
    It 'S-DOWN-12: the pause of step 11 and the list are closed when every old server is cleared, and not before' {
        Set-DvReleases 'cleared' 'install begun'
        $before = (Get-HVDownFiles)['drain.json']
        Invoke-DvRun | Should -Match '; not cleared: AZL-N3\z'
        Get-DvPage | Should -Match "\|AZL-N3: its release says 'install begun', not yet cleared\.\|"
        (Get-HVDownFiles)['drain.json'] | Should -Be $before
        "$((Read-GuardFile -Kind 'takedown')['cluster'].takenDownAt)" | Should -Be ''
        Set-DvReleases 'cleared' 'cleared'
        Invoke-DvRun | Should -Match '\AGAPS: .*; every old server is cleared\z'
        (Read-ChapterTwoDrainRecord -Cluster 'AZL-OLD').TakenDownAt | Should -Match '\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z'
        $of = (Read-GuardFile -Kind 'takedown')['cluster']
        "$(ConvertTo-DrainTime $of.takenDownAt) $($of.takenDownBy)" | Should -Match '\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ task 17\.9\z'
        Get-DvPage | Should -Match 'The record of the pause of step 11 is closed, and steps 13 and 14 do not count this cluster any more\.'
        $closed = (Get-HVDownFiles)['drain.json']
        $null = Invoke-DvRun
        (Get-HVDownFiles)['drain.json'] | Should -Be $closed
        ConvertTo-DrainTime (Read-GuardFile -Kind 'takedown')['cluster'].takenDownAt | Should -Be (ConvertTo-DrainTime $of.takenDownAt)
    }
}

Describe 'The page of the take-down' {
    BeforeEach { Initialize-DvWorld }

    # Given a list of which task 17.7 removed a machine, somebody else an account, Azure shows another machine for ten seconds more, and a name in DNS that
    # task 17.8 removed is there again; When task 17.9 runs; Then the page says who and when, what is left to the person with its exact id, and that the
    # name is there again; So that the page can be signed; As measured by the page, the list, and the reads: up to four, five seconds apart.
    It 'S-DOWN-59: the page says who removed what and when, what is left, and what came back' {
        Set-DvNote 'machine:AZL-N2' 'task 17.7'
        Remove-DvThing 'machine' 'AZL-N2'
        Set-DvNote 'dns:AZL-N3@corp.example' 'task 17.8'
        $global:HVDown.Accounts = @($global:HVDown.Accounts | Where-Object { $_.Name -ne 'AZL-FS' })
        $global:HVDown.Slept = 0
        Mock Start-Sleep { $global:HVDown.Slept += $Seconds; if ($global:HVDown.Slept -eq 10) { Remove-DvThing 'machine' 'AZL-N3' } }
        Invoke-DvRun | Should -Be 'GAPS: gone: 3 of 21; still there for a task of step 17: 15; left to you: 3; not cleared: AZL-N2, AZL-N3'
        $global:HVDown.Slept | Should -Be 15
        $gone = Get-DvPart 'Gone'
        $gone | Should -Match '\|Machine record AZL-N2\|resource group rg-azl-old\|task 17\.7\|2026-12-22 11:00 UTC\|'
        $gone | Should -Match '\|Machine record AZL-N3\|resource group rg-azl-old\|no task noted it\|20\d\d-'
        $gone | Should -Match '\|Computer account AZL-FS\$\|OU=Clusters,DC=corp,DC=example\|no task noted it\|20\d\d-'
        $again = 'it was gone on 2026-12-22 11:00 UTC \(task 17\.8\), and is there again: something made it anew, or its delete did not end'
        Get-DvPart 'Do not delete, ask' | Should -Match "\|DNS record AZL-N3 \(10\.10\.50\.23\)\|zone corp\.example\|10\.10\.50\.23\|$again\|"
        $id = Get-HVDownIdOf -Group $global:HVDownOld -Kind 'witness' -Name 'azloldwitness'
        $row = "|Witness azloldwitness|resource group rg-azl-old|$id|no other user found in the 3 subscription(s)"
        (Get-DvPart 'Left to you').Contains($row) | Should -BeTrue
        Get-DvPart 'Still there, for a task of step 17' | Should -Match '\|Cluster record AZL-OLD\|resource group rg-azl-old\|[^|]+/clusters/AZL-OLD\|17\.5\|'
        $one = Get-DvEntry 'dns:AZL-N3@corp.example'
        "$($one.task)|$($one.says)|$($one.goneAt)|$($one.goneBy)|$($one.why)" | Should -Match "\A\|do not delete\|\|\|$again\z"
        "$((Get-DvEntry 'machine:AZL-N3').goneBy)|$((Get-DvEntry 'account:AZL-FS').goneBy)" | Should -Be 'no task noted it|no task noted it'
        @($global:HVDown.Shown).Count | Should -Be 1
    }

    # Given a list of which the tasks removed everything that was theirs, and old servers that are all cleared; When task 17.9 runs; Then the page says that
    # nothing is left for a task, and names what is left to the person; and When a thing that had to stay is gone; Then it says that instead; So that the
    # end is said as plainly as a gap; As measured by the page and the row.
    It 'S-DOWN-59: when everything is done the page says so, and a loss of the new cluster is no success' {
        Set-DvReleases 'cleared' 'cleared'
        foreach ($n in 1..3) { Remove-DvThing 'machine' "AZL-N$n" }
        Remove-DvThing 'cluster' 'AZL-OLD'
        $global:HVDown.Apps = @($global:HVDown.Apps | Where-Object { $_.Name -ne 'AZL-OLD' })
        $global:HVDown.Accounts = @($global:HVDown.Accounts | Where-Object { $_.Name -in 'AZL-NEW', 'AZN-01' })
        foreach ($name in @($global:HVDown.Dns.Keys | Where-Object { $_ -notmatch '\A(AZL-NEW|AZN-01)\.' })) { $global:HVDown.Dns.Remove($name) }
        Invoke-DvRun | Should -Be 'OK: gone: 19 of 21; left to you: 2; every old server is cleared'
        $page = Get-DvPage
        $page | Should -Match '\|Every old server is cleared, and nothing on the list is left for a task of step 17\. 2 thing\(s\) are left to you\.\|'
        $page | Should -Not -Match 'NOT FINISHED'
        Set-DownEntry -Key 'machine:AZL-N1' -Change @{ says = 'keep'; task = ''; why = 'AZL-N1 is the name of a server of the new cluster AZL-NEW' }
        Invoke-DvRun | Should -Be 'GAPS: gone: 18 of 21; GONE, AND IT HAD TO STAY: 1; left to you: 2; every old server is cleared'
        Get-DvPage | Should -Match '\|THE TAKE-DOWN IS NOT FINISHED\.\|1 thing\(s\) of the new cluster are gone, and had to stay\.\|'
        Get-DvPart 'Gone, and it had to stay' | Should -Match '\|Machine record AZL-N1\|[^|]+\|[^|]+/machines/AZL-N1\|AZL-N1 is the name of a server of the new'
    }

    # Given no list, then a list that cannot be read, then a window that cannot sign in to Azure; When task 17.9 comes up; Then it is left out in the first
    # case, and in the others the page says what was not checked; So that a gap is said at the end of every run; As measured by the row, the page
    # and the file, which stays as it was.
    It 'S-DOWN-59: without a list the task is left out, and a list that cannot be read is said' {
        $path = Get-GuardFilePath -Kind 'takedown'
        [System.IO.File]::Delete($path)
        Invoke-DvRun | Should -Be 'SKIP: there is no list yet: task 17.3 writes it'
        (Get-HVDownFiles)['takedown.html'] | Should -Be ''
        [System.IO.File]::WriteAllText($path, '{ "cluster": { "name": "AZL-O')
        Invoke-DvRun | Should -Match '\AGAPS: NOT CHECKED: .+'
        Get-DvPage | Should -Match '\|THE TAKE-DOWN IS NOT FINISHED\.\|Not checked: .+\|'
        [System.IO.File]::ReadAllText($path) | Should -Be '{ "cluster": { "name": "AZL-O'
        [System.IO.File]::WriteAllText($path, $script:DvList)
        Mock Open-FormAzure { throw 'the sign-in was not finished' }
        Invoke-DvRun | Should -Be 'GAPS: gone: 0 of 21; still there for a task of step 17: 14; NOT CHECKED: 7; left to you: 0; not cleared: AZL-N2, AZL-N3'
        Get-DvPart 'Not checked' | Should -Match 'this window is not signed in to Azure \(the sign-in was not finished\)'
    }
}
