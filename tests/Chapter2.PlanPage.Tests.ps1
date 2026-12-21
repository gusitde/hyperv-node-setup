# Step 10 of chapter 2, task 10.5 for real: the plan page (S-PLAN-1 to S-PLAN-3). The task writes
# HyperV-Node.plan.html: where task 10.3 placed each VM of the old cluster in this run, and in which wave it moves:
# first the VMs that go to the new cluster, then those that go to the loaner, a wave each, the largest first; then
# each domain controller alone, last. Tasks 10.1 and 10.3 run for real on the stand-ins of Helpers/Extra.Plan.ps1 (the
# cluster of Helpers/Extra.Drain.ps1): what they hand to task 10.5 is their own. The directory of the domain is a mock
# of Get-ChapterTwoPlanControllers. No test reaches a real cluster or a real directory. Fictional names only. ASCII
# only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The world of the plan tests afresh, with a directory that names three domain controllers, in its own case and by
    # their full names: DC-1, dc-2 and dc-9 of corp.example.
    function script:Reset-WaveWorld {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoin
        Install-HVJoinMocks
        Set-HVDrain
        Install-HVDrainMocks
        Set-HVPlanFile -Servers 2
        Set-HVPlan
        Install-HVPlanMocks
        $script:DrainStorageTries = 3
        Mock Get-ChapterTwoPlanControllers { @('DC-1.corp.example', 'dc-2.corp.example', 'dc-9.corp.example') }
    }
    # On top of it: two VMs that the directory names as domain controllers, dc-1 on RUN-N2 ($DcGB of memory) and dc-2
    # on RUN-N1 (2 GB), and a loaner with 161 GB of memory free, so that gate B places VMs on both servers: the largest
    # first by memory, each on the server with the most memory left (LOANER 159 GB, RUN-N1 150 GB, 2 GB kept on each).
    function script:Set-WaveWorld {
        param([double]$DcGB = 6)
        $global:HVDrain.Vms += @((New-HVDrainVm -Name 'dc-1' -On 'RUN-N2' -MemoryGB $DcGB), (New-HVDrainVm -Name 'dc-2' -On 'RUN-N1' -MemoryGB 2))
        $global:HVPlan.Vms['dc-1'] = @{ Processors = 2; UsedGB = 60.0 }
        $global:HVPlan.Vms['dc-2'] = @{ Processors = 1; UsedGB = 40.0 }
        $global:HVPlan.Here.FreeMemoryGB = 161.0
    }
    function script:Get-WaveHtml { return [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.plan.html')) }
    function script:Get-WaveRow { param($Run, [string]$Id = '10.5') return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    # The rows of the waves on the page, as "wave|order|VM|now on|goes to|memory|disks": the rows with seven cells.
    function script:Get-WaveTable {
        param([string]$Html)
        return @([regex]::Matches($Html, '<tr>((?:<td>[^<]*</td>){7})</tr>') | ForEach-Object {
                $cells = @([regex]::Matches($_.Groups[1].Value, '<td>([^<]*)</td>') | ForEach-Object { $_.Groups[1].Value })
                [System.Net.WebUtility]::HtmlDecode($cells -join '|') })
    }
    # The lines of the page by their id, as "result|what was found|what sets it right".
    function script:Get-WaveLines {
        param([string]$Html)
        $pattern = '<tr><td class="num">([^<]*)</td><td>[^<]*</td><td><span class="pill [a-z]+">([^<]*)</span></td>'
        $pattern += '<td>([^<]*)</td><td class="small">([^<]*)</td></tr>'
        $lines = @{}
        foreach ($m in [regex]::Matches($Html, $pattern)) {
            $lines[$m.Groups[1].Value] = [System.Net.WebUtility]::HtmlDecode("$($m.Groups[2].Value)|$($m.Groups[3].Value)|$($m.Groups[4].Value)")
        }
        return $lines
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVPlan, HVPlanCtx -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 10, task 10.5: the plan page' {
    BeforeEach {
        Reset-WaveWorld
    }

    # Given task 10.3 (gate B) placing every VM of the old cluster whole in this run, on the loaner or on the first
    # server of the new cluster, a directory that names two of the VMs as domain controllers, and three VMs that are
    # off (they take no memory where they go; two of them hold as much on their disks); When the whole step runs, task
    # 10.5 last; Then it writes HyperV-Node.plan.html with one row per VM (its wave and its place in the wave, its
    # name, where it runs now, where it goes, its memory and disks): wave 1 holds the VMs placed on the new cluster,
    # wave 2 those placed on the loaner, each wave the largest first, by memory, then by what the disks hold, then by
    # name; every domain controller is a wave of its own after them, one at a time; the page reads ready, the row of
    # the task is OK with the VMs, the waves and the lines counted, and nothing is changed; So that the people who own
    # the VMs read one page and know when their VM moves; As measured by the rows, the waves and the order on the
    # page, against a plan written out in the test.
    It 'S-PLAN-1: wave 1 is the new cluster, wave 2 the loaner, each the largest first; each domain controller alone, last' {
        Set-WaveWorld
        $off = @((New-HVDrainVm -Name 'off-z' -On 'RUN-N1' -State 'Off'), (New-HVDrainVm -Name 'off-a' -On 'RUN-N2' -State 'Off'))
        $global:HVDrain.Vms += @($off + @(New-HVDrainVm -Name 'off-b' -On 'RUN-N2' -State 'Off'))
        foreach ($name in 'off-z', 'off-a') { $global:HVPlan.Vms[$name] = @{ Processors = 2; UsedGB = 20.0 } }
        $global:HVPlan.Vms['off-b'] = @{ Processors = 2; UsedGB = 30.0 }
        $run = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK', 'OK')
        (Get-WaveRow $run).Detail | Should -Be 'the plan page is there: 8 VM(s) in 4 wave(s); 10 lines, 10 OK, 0 MISSING, 0 NOT CHECKED'
        $html = Get-WaveHtml
        $html | Should -Match '<h1>The VMs of AZL-RUN: where each goes, and when</h1>'
        $html | Should -Match '<span class="pill ok">ready</span>'
        $new = 'the new cluster (RUN-N1)'
        $old = 'the loaner (LOANER)'
        $plan = @("1|1 of 2|vm-a|RUN-N1|$new|8.09 GB|100 GB", "1|2 of 2|vm-b|RUN-N1|$new|4.05 GB|50 GB",
            "2|1 of 4|vm-c|RUN-N2|$old|16.15 GB|200 GB", "2|2 of 4|off-b|RUN-N2|$old|off|30 GB", "2|3 of 4|off-a|RUN-N2|$old|off|20 GB",
            "2|4 of 4|off-z|RUN-N1|$old|off|20 GB", "3|1 of 1|dc-2 (domain controller)|RUN-N1|$new|2.04 GB|40 GB",
            "4|1 of 1|dc-1 (domain controller)|RUN-N2|$old|6.07 GB|60 GB")
        Get-WaveTable -Html $html | Should -Be $plan
        $lines = Get-WaveLines -Html $html
        $lines['GB-4'] | Should -Be 'OK|each of the 8 VM(s) fits whole: 5 on LOANER, 3 on RUN-N1; 2 GB of memory and 10 GB of disk space stay free on each|'
        $dcs = 'OK|the directory names 3: DC-1.corp.example, dc-2.corp.example, dc-9.corp.example; 2 VM(s) on this page have such a '
        $lines['DC-1'] | Should -Be ($dcs + 'name, and move alone, last: dc-1, dc-2|')
        $lines['V-1'] | Should -Be "OK|wave 1, 1 of 2: from RUN-N1 to $new|"
        $lines['V-3'] | Should -Be "OK|wave 2, 1 of 4: from RUN-N2 to $old|"
        $lines['V-8'] | Should -Be "OK|wave 4, 1 of 1: from RUN-N2 to $old; a domain controller: alone in its wave, after every other VM|"
        @($global:HVDrain.Calls).Count | Should -Be 0
    }

    # Given gate B that did not place every VM in this run: first task 10.3 is not in the run; then a VM has more
    # virtual processors than either server has logical processors, so that it fits nowhere; then the disks of a VM
    # cannot be read, so that it is placed without them and its place is not checked; and then task 10.1 is not in the
    # run either; When task 10.5 runs; Then the page names each VM, NOT CHECKED when task 10.3 did not place it and
    # with the result of line GB-4 else (MISSING, NOT CHECKED), each with what sets it right, gives none a wave, and
    # does not read as ready; the row of task 10.5 says that the page was written, and reads GAPS without task 10.3,
    # while the row of task 10.3 judges its own line; without task 10.1 the task is left out with the reason and
    # writes no page; So that no VM is planned on a guess; As measured by the page verdict, the rows and the row of
    # the task.
    It 'S-PLAN-2: a VM without a place has no wave and says what sets it right; the page then does not read as ready' {
        Set-WaveWorld
        $run = Invoke-HVPlanRun -Ids '10.1', '10.5'
        (Get-WaveRow $run).Result | Should -Be 'GAPS'
        $text = 'the plan page is there: 5 VM(s) in 0 wave(s); 7 lines, 1 OK, 0 MISSING, 6 NOT CHECKED; not read in this run: task 10.3'
        (Get-WaveRow $run).Detail | Should -Be $text
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        @(Get-WaveTable -Html $html).Count | Should -Be 0
        $lines = Get-WaveLines -Html $html
        $do = 'Choose step 10 again, with task 10.3.'
        $lines['GB-0'] | Should -Be "NOT CHECKED|task 10.3 did not place the VMs in this run: it was left out, or it stopped before its sums|$do"
        foreach ($k in 1..5) { $lines["V-$k"] | Should -Be "NOT CHECKED|no wave in this run: task 10.3 did not place the VMs|$do" }
        Reset-WaveWorld
        Set-WaveWorld
        $global:HVPlan.Vms['vm-c'].Processors = 80
        $fit = Invoke-HVPlanRun -Ids '10.1', '10.3', '10.5'
        (Get-WaveRow $fit '10.3').Result | Should -Be 'GAPS'
        (Get-WaveRow $fit).Result | Should -Be 'OK'
        (Get-WaveRow $fit).Detail | Should -Be 'the plan page is there: 5 VM(s) in 0 wave(s); 7 lines, 1 OK, 6 MISSING, 0 NOT CHECKED'
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill warn">not ready</span>'
        $size = 'A VM with more virtual processors than a server has logical processors does not start there: give it fewer, or start on a larger server.'
        $lines = Get-WaveLines -Html $html
        foreach ($k in 1..5) { $lines["V-$k"] | Should -Be "MISSING|no wave in this run: line GB-4 of task 10.3 reads MISSING|$size" }
        Reset-WaveWorld
        Set-WaveWorld
        $global:HVPlan.Vms['vm-b'] = @{ Processors = 2; UsedGB = $null; DiskWhy = 'a parent of its disk is gone' }
        $blind = Invoke-HVPlanRun -Ids '10.1', '10.3', '10.5'
        (Get-WaveRow $blind '10.3').Result | Should -Be 'GAPS'
        (Get-WaveRow $blind).Detail | Should -Be 'the plan page is there: 5 VM(s) in 0 wave(s); 7 lines, 1 OK, 0 MISSING, 6 NOT CHECKED'
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        @(Get-WaveTable -Html $html).Count | Should -Be 0
        $read = 'Read on its node why the disks of each such VM cannot be read (a file or a parent that is gone); then run task 10.1 again.'
        (Get-WaveLines -Html $html)['V-2'] | Should -Be "NOT CHECKED|no wave in this run: line GB-4 of task 10.3 reads NOT CHECKED|$read"
        Reset-WaveWorld
        $none = Invoke-HVPlanRun -Ids '10.5'
        (Get-WaveRow $none).Result | Should -Be 'SKIP'
        (Get-WaveRow $none).Detail | Should -Be 'task 10.1 has not read both sides in this run: the page is made from what it reads'
        [System.IO.File]::Exists((Join-Path (Get-HVFolder) 'HyperV-Node.plan.html')) | Should -BeFalse
    }

    # Given VMs that the directory names as domain controllers, one of them larger than every other VM; and then a
    # directory that does not answer; When task 10.5 runs after tasks 10.1 and 10.3; Then no domain controller is in
    # wave 1 or 2: each is a wave of its own after every other VM, the one that goes to the new cluster first, even
    # when it is the largest VM; and without the directory no VM is taken for a domain controller: their line reads
    # NOT CHECKED with what sets it right, the page does not read as ready, and the row of the task reads GAPS; So that
    # the domain never loses its controllers at once, and no VM is taken for one on a guess; As measured by the waves
    # of the domain controllers on the page, and the row of the task.
    It 'S-PLAN-3: a domain controller is never in wave 1 or 2, even the largest VM; without the directory none is taken for one' {
        Set-WaveWorld -DcGB 32
        $run = Invoke-HVPlanRun -Ids '10.1', '10.3', '10.5'
        (Get-WaveRow $run).Detail | Should -Be 'the plan page is there: 5 VM(s) in 4 wave(s); 7 lines, 7 OK, 0 MISSING, 0 NOT CHECKED'
        $waves = @(Get-WaveTable -Html (Get-WaveHtml) | ForEach-Object { $cells = $_ -split '\|'; "$($cells[0]) $($cells[2])" })
        $waves | Should -Be @('1 vm-c', '1 vm-a', '2 vm-b', '3 dc-2 (domain controller)', '4 dc-1 (domain controller)')
        Reset-WaveWorld
        Set-WaveWorld
        Mock Get-ChapterTwoPlanControllers { throw 'The specified domain either does not exist or could not be contacted.' }
        $blind = Invoke-HVPlanRun -Ids '10.1', '10.3', '10.5'
        (Get-WaveRow $blind).Result | Should -Be 'GAPS'
        $text = 'the plan page is there: 5 VM(s) in 2 wave(s); 7 lines, 6 OK, 0 MISSING, 1 NOT CHECKED; not read: the domain controllers of the domain'
        (Get-WaveRow $blind).Detail | Should -Be $text
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        $found = 'the domain controllers of the domain could not be read (The specified domain either does not exist or could not be contacted.): '
        $do = 'Choose step 10 again where the directory of the domain answers: domain controllers move one at a time, and last.'
        (Get-WaveLines -Html $html)['DC-1'] | Should -Be "NOT CHECKED|$($found)no VM is taken for one|$do"
        $waves = @(Get-WaveTable -Html $html | ForEach-Object { $cells = $_ -split '\|'; "$($cells[0]) $($cells[1]) $($cells[2])" })
        $waves | Should -Be @('1 1 of 3 vm-a', '1 2 of 3 vm-b', '1 3 of 3 dc-2', '2 1 of 2 vm-c', '2 2 of 2 dc-1')
    }
}
