# Step 10 of chapter 2, task 10.5 for real: the plan page (S-PLAN-1 to S-PLAN-5). The task writes
# HyperV-Node.plan.html: where task 10.3 placed each VM of the old cluster in this run, and in which wave it moves.
# Tasks 10.1 to 10.4 run for real on the stand-ins of Helpers/Extra.Plan.ps1 (the cluster of Helpers/Extra.Drain.ps1);
# the directory of the domain is a mock of Get-ChapterTwoPlanControllers. Every expected plan is written out here, by
# hand from the rule of gate B (the largest first by memory, each VM on the server with the most memory left; LOANER
# takes its free memory less 2 GB, RUN-N1 150 GB). No test reaches a real cluster. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The world of the plan tests afresh (vm-a 8 GB and vm-b 4 GB on RUN-N1, vm-c 16 GB on RUN-N2), with a directory
    # that names three domain controllers, in its own case, by their full names and in no order.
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
        Mock Get-ChapterTwoPlanControllers { @('dc-9.corp.example', 'DC-1.corp.example', 'dc-2.corp.example') }
    }
    function script:Add-WaveVm {
        param([string]$Name, [string]$On, [double]$MemoryGB = 8, [double]$DiskGB = 20, [int]$Cpu = 2, [string]$State = 'Running')
        $global:HVDrain.Vms += @(New-HVDrainVm -Name $Name -On $On -MemoryGB $MemoryGB -State $State)
        $global:HVPlan.Vms[$Name] = @{ Processors = $Cpu; UsedGB = $DiskGB }
    }
    # On top of it: two VMs that the directory names as domain controllers, dc-1 on RUN-N2 (60 GB of disks) and dc-2 on
    # RUN-N1 (40 GB), and the free memory of the loaner.
    function script:Set-WaveWorld {
        param([double]$Dc1GB = 6, [double]$Dc2GB = 2, [string]$Dc2Name = 'dc-2', [double]$LoanerGB = 161)
        Add-WaveVm -Name 'dc-1' -On 'RUN-N2' -MemoryGB $Dc1GB -DiskGB 60
        Add-WaveVm -Name $Dc2Name -On 'RUN-N1' -MemoryGB $Dc2GB -DiskGB 40 -Cpu 1
        $global:HVPlan.Here.FreeMemoryGB = $LoanerGB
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
    $script:New = 'the new cluster (RUN-N1)'
    $script:Old = 'the loaner (LOANER)'
    $script:See = '; then choose step 10 again.'
    $script:No = 'NOT CHECKED|no wave in this run: '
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
    # server of the new cluster: VMs whose order by memory is not their order by disks, VMs that are off (one with
    # more memory at its start than any VM that runs, five with equal disks and names that a language of Windows
    # sorts in its own way: a hyphen, capitals, an underscore), and two that the directory names as domain
    # controllers; then VMs that only the order by disk space places; then a first server too small for any VM; When
    # the step runs, task 10.5 last; Then it writes HyperV-Node.plan.html with one row per VM (its wave and its place
    # in the wave, its name, where it runs now, where it goes, its memory and disks): wave 1 holds the VMs placed on
    # the new cluster, wave 2 those placed on the loaner (a wave without a VM is said), each wave the largest first
    # (the memory that a VM takes there, none while it is off; then its disks; then its name by its characters);
    # every domain controller is a wave of its own after them; the page reads ready, the row of the task is OK with
    # the VMs, the waves and the lines counted, and nothing is changed; So that the people who own the VMs read one
    # page and know when their VM moves; As measured by the rows, the waves and the order on the page, against a plan
    # written out in the test.
    It 'S-PLAN-1: wave 1 is the new cluster, wave 2 the loaner, each the largest first; each domain controller alone, last' {
        Set-WaveWorld
        $global:HVPlan.Vms['vm-b'].UsedGB = 300.0
        Add-WaveVm -Name 'off-big' -On 'RUN-N2' -MemoryGB 32 -DiskGB 30 -State 'Off'
        foreach ($name in 'Coop', 'co-op', 'COOP') { Add-WaveVm -Name $name -On 'RUN-N2' -State 'Off' }
        foreach ($name in 'off_a', 'off1a') { Add-WaveVm -Name $name -On 'RUN-N1' -State 'Off' }
        $run = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK', 'OK')
        (Get-WaveRow $run).Detail | Should -Be 'the plan page is there: 11 VM(s) in 4 wave(s); 19 lines, 19 OK, 0 MISSING, 0 NOT CHECKED'
        $html = Get-WaveHtml
        $html | Should -Match '<h1>The plan of the move from AZL-RUN: where each VM goes, and when</h1>'
        $html | Should -Match '<span class="pill ok">ready</span>'
        $rule = 'Wave 1 holds the VMs that go to the new cluster \(RUN-N1\), wave 2 the VMs that go to the loaner \(LOANER\), each wave the '
        $html | Should -Match ($rule + 'largest first \(by the memory that a VM takes there, none while it is off; then by what its disks hold\)')
        $html | Should -Not -Match 'No VM is in wave'
        $html | Should -Match 'Made on \d{4}-\d\d-\d\d \d\d:\d\d by Setup-HyperVNode \d+\.\d+\.\d+, from what step 10 read and placed in this run\.'
        $plan = @("1|1 of 2|vm-a|RUN-N1|$script:New|8.09 GB|100 GB", "1|2 of 2|vm-b|RUN-N1|$script:New|4.05 GB|300 GB",
            "2|1 of 7|vm-c|RUN-N2|$script:Old|16.15 GB|200 GB", "2|2 of 7|off-big|RUN-N2|$script:Old|off|30 GB",
            "2|3 of 7|co-op|RUN-N2|$script:Old|off|20 GB", "2|4 of 7|COOP|RUN-N2|$script:Old|off|20 GB",
            "2|5 of 7|Coop|RUN-N2|$script:Old|off|20 GB", "2|6 of 7|off1a|RUN-N1|$script:Old|off|20 GB",
            "2|7 of 7|off_a|RUN-N1|$script:Old|off|20 GB",
            "3|1 of 1|dc-2 (domain controller)|RUN-N1|$script:New|2.04 GB|40 GB", "4|1 of 1|dc-1 (domain controller)|RUN-N2|$script:Old|6.07 GB|60 GB")
        Get-WaveTable -Html $html | Should -BeExactly $plan
        # the last key, capitals as they are, decides alone, whichever name comes first (Should -Be would not see capitals)
        $pair = @('Coop', 'COOP' | ForEach-Object { @{ Row = [pscustomobject]@{ name = $_; running = $false; cpu = 2; usedGB = 20.0 } } })
        foreach ($i in @(0, 1), @(1, 0)) { @(Get-PlanLargestFirst -Entries $pair[$i] | ForEach-Object { $_.Row.name }) | Should -BeExactly @('COOP', 'Coop') }
        $lines = Get-WaveLines -Html $html
        $lines['GB-4'] | Should -Be 'OK|each of the 11 VM(s) fits whole: 8 on LOANER, 3 on RUN-N1; 2 GB of memory and 10 GB of disk space stay free on each|'
        $dcs = 'OK|the directory names 3: DC-1.corp.example, dc-2.corp.example, dc-9.corp.example; VMs with such a name, each alone in a wave of '
        $dcs += 'its own, last: dc-1, dc-2; no VM has the name of dc-9.corp.example (a VM that runs one of them under another name is not told: '
        $lines['DC-1'] | Should -Be ($dcs + 'move it alone and last all the same)|')
        $lines['V-1'] | Should -Be "OK|wave 1, 1 of 2: to $script:New; it runs on RUN-N1 now|"
        $lines['V-11'] | Should -Be "OK|wave 4, 1 of 1: to $script:Old; it runs on RUN-N2 now; a domain controller: alone in its wave, after every other VM|"
        @($global:HVDrain.Calls).Count | Should -Be 0
        Reset-WaveWorld
        $global:HVDrain.Vms = @((New-HVDrainVm -Name 'vm-a' -On 'RUN-N2' -MemoryGB 44), (New-HVDrainVm -Name 'vm-b' -On 'RUN-N2' -State 'Off'))
        $global:HVPlan.Vms = @{ 'vm-a' = @{ Processors = 4; UsedGB = 400.0 }; 'vm-b' = @{ Processors = 2; UsedGB = 900.0 } }
        $global:HVPlan.Here.FreeMemoryGB = 60.0; $global:HVPlan.Here.CpuNow = 0; $global:HVPlan.Here.Volume.FreeGB = 1010.0
        $global:HVDrain.Nodes['RUN-N1'].TotalGB = 58
        $global:HVPlan.Drives['RUN-N1'] = @((New-HVPlanDrive -GB 820), (New-HVPlanDrive -GB 820))
        $null = Invoke-HVPlanRun -Ids '10.1', '10.3', '10.5'
        Get-WaveTable -Html (Get-WaveHtml) | Should -Be @("1|1 of 1|vm-a|RUN-N2|$script:New|44.37 GB|400 GB", "2|1 of 1|vm-b|RUN-N2|$script:Old|off|900 GB")
        Reset-WaveWorld
        $global:HVDrain.Nodes['RUN-N1'].TotalGB = 11
        $null = Invoke-HVPlanRun -Ids '10.1', '10.3', '10.5'
        $html = Get-WaveHtml
        $html | Should -Match 'No VM is in wave 1 in this plan\.'
        @(Get-WaveTable -Html $html | ForEach-Object { ($_ -split '\|')[0, 2] -join ' ' }) | Should -Be @('2 vm-c', '2 vm-a', '2 vm-b')
    }

    # Given gate B that did not place every VM in this run: first task 10.3 is not in the run; then a VM has more
    # virtual processors than either server has logical processors, so that it fits nowhere; then the disks of a VM
    # cannot be read, so that its place is not checked; then a node and the first server do not answer (the line of the
    # domain controllers then reads NOT CHECKED too: one may run there); and then task 10.1 is not in the run; When task 10.5
    # runs; Then the page names each VM as NOT CHECKED, with why no VM has a wave and what to do, gives none a wave,
    # and does not read as ready; the row of task 10.5 says that the page was written, and reads GAPS
    # without task 10.3, while the row of task 10.3 judges its own line; without task 10.1 the task is left out with
    # the reason and writes no page; So that no VM is planned on a guess; As measured by the page verdict, the rows of
    # the page and the row of the task.
    It 'S-PLAN-2: without a place for every VM no VM has a wave, each says what sets it right, and the page does not read as ready' {
        Set-WaveWorld
        $run = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.4', '10.5'
        (Get-WaveRow $run).Result | Should -Be 'GAPS'
        $text = 'the plan page is there: 5 VM(s) in 0 wave(s); 10 lines, 4 OK, 0 MISSING, 6 NOT CHECKED; not read in this run: task 10.3'
        (Get-WaveRow $run).Detail | Should -Be $text
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        $html | Should -Match 'No VM has a wave in this run: task 10\.3 did not place the VMs\. Set right what line T-10\.3 says; then choose step 10'
        @(Get-WaveTable -Html $html).Count | Should -Be 0
        $lines = Get-WaveLines -Html $html
        $lines['T-10.3'] | Should -Be 'NOT CHECKED|it did not read in this run|Choose step 10 again, with task 10.3.'
        $want = "$($script:No)task 10.3 did not place the VMs|Set right what line T-10.3 says$script:See"
        foreach ($k in 1..5) { $lines["V-$k"] | Should -Be $want }
        Reset-WaveWorld
        Set-WaveWorld
        $global:HVPlan.Vms['vm-c'].Processors = 80
        $fit = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $fit '10.3').Result | Should -Be 'GAPS'
        (Get-WaveRow $fit).Result | Should -Be 'OK'
        (Get-WaveRow $fit).Detail | Should -Be 'the plan page is there: 5 VM(s) in 0 wave(s); 13 lines, 7 OK, 1 MISSING, 5 NOT CHECKED'
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill warn">not ready</span>'
        $lines = Get-WaveLines -Html $html
        $lines['GB-4'] | Should -Match '^MISSING\|no server has room for vm-c .*\|A VM with more virtual processors than a server has logical processors'
        $want = "$($script:No)line GB-4 of task 10.3 reads MISSING|Set right what line GB-4 says$script:See"
        foreach ($k in 1..5) { $lines["V-$k"] | Should -Be $want }
        Reset-WaveWorld
        Set-WaveWorld
        $global:HVPlan.Vms['vm-b'] = @{ Processors = 2; UsedGB = $null; DiskWhy = 'a parent of its disk is gone' }
        $blind = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $blind '10.3').Result | Should -Be 'GAPS'
        (Get-WaveRow $blind).Result | Should -Be 'OK'
        (Get-WaveRow $blind).Detail | Should -Be 'the plan page is there: 5 VM(s) in 0 wave(s); 13 lines, 6 OK, 0 MISSING, 7 NOT CHECKED'
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        @(Get-WaveTable -Html $html).Count | Should -Be 0
        $want = "$($script:No)line GB-4 of task 10.3 reads NOT CHECKED|Set right what line GB-4 says$script:See"
        (Get-WaveLines -Html $html)['V-2'] | Should -Be $want
        Reset-WaveWorld
        Set-WaveWorld
        Set-HVPlanOtherServer
        foreach ($name in 'RUN-N2', 'OLD-N1') { $global:HVPlan.Unread[$name] = "$name does not answer" }
        $half = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $half).Detail | Should -Be 'the plan page is there: 3 VM(s) in 0 wave(s); 11 lines, 0 OK, 0 MISSING, 11 NOT CHECKED'
        $dcs = 'NOT CHECKED|the directory names 3: DC-1.corp.example, dc-2.corp.example, dc-9.corp.example; VMs with such a name, each alone in a '
        $dcs += 'wave of its own, last: dc-2; the VMs of OLD-N1, RUN-N2 were not read: a domain controller may be among them|Run step 10 again when '
        (Get-WaveLines -Html (Get-WaveHtml))['DC-1'] | Should -Be ($dcs + 'every server of the plan is read: a domain controller may run on one that was not.')
        Reset-WaveWorld
        $none = Invoke-HVPlanRun -Ids '10.5'
        (Get-WaveRow $none).Result | Should -Be 'SKIP'
        (Get-WaveRow $none).Detail | Should -Be 'task 10.1 has not read both sides in this run: the page is made from what it reads'
        [System.IO.File]::Exists((Join-Path (Get-HVFolder) 'HyperV-Node.plan.html')) | Should -BeFalse
    }

    # Given two VMs that the directory names as domain controllers, one by its full name and one in another case, the
    # first of them the largest VM of all and the second the smallest, and a loaner so short of memory that gate B
    # places every VM on the new cluster; When the step runs; Then no domain controller is in wave 1 or 2: each is a
    # wave of its own after every other VM, from wave 3 on, the largest first, although both go to the same server and
    # wave 2 holds no VM; So that the domain never loses its controllers at once; As measured by the waves of the
    # domain controllers on the page.
    It 'S-PLAN-3: a domain controller is never in wave 1 or 2: each is a wave of its own, from wave 3 on, even on one server' {
        Set-WaveWorld -Dc1GB 2 -Dc2GB 32 -Dc2Name 'dc-2.corp.example' -LoanerGB 3
        $run = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $run).Result | Should -Be 'OK'
        (Get-WaveRow $run).Detail | Should -Be 'the plan page is there: 5 VM(s) in 3 wave(s); 13 lines, 13 OK, 0 MISSING, 0 NOT CHECKED'
        $html = Get-WaveHtml
        $plan = @("1|1 of 3|vm-c|RUN-N2|$script:New|16.15 GB|200 GB", "1|2 of 3|vm-a|RUN-N1|$script:New|8.09 GB|100 GB",
            "1|3 of 3|vm-b|RUN-N1|$script:New|4.05 GB|50 GB", "3|1 of 1|dc-2.corp.example (domain controller)|RUN-N1|$script:New|32.27 GB|40 GB",
            "4|1 of 1|dc-1 (domain controller)|RUN-N2|$script:New|2.04 GB|60 GB")
        Get-WaveTable -Html $html | Should -BeExactly $plan
        $html | Should -Match 'From wave 3 on, each domain controller alone, one at a time, last\.'
        $html | Should -Match 'No VM is in wave 2 in this plan\.'
        $html | Should -Match '<span class="pill ok">ready</span>'
        $named = 'each alone in a wave of its own, last: dc-1, dc-2\.corp\.example; no VM has the name of dc-9\.corp\.example '
        (Get-WaveLines -Html $html)['DC-1'] | Should -Match $named
    }

    # Given a directory that does not answer, and then one that names no domain controller; When the step runs; Then
    # no VM is taken for a domain controller and none gets a wave: the line of the domain controllers reads NOT
    # CHECKED with what sets it right, each VM reads NOT CHECKED and points to that line, the page does not read as
    # ready, and the row of the task reads GAPS, because no other row says it; So that no domain controller is moved
    # among the other VMs on a guess; As measured by the lines, the page verdict and the row of the task.
    It 'S-PLAN-4: while the domain controllers are not known no VM has a wave, and the row of the task reads GAPS' {
        Set-WaveWorld
        Mock Get-ChapterTwoPlanControllers { throw 'The specified domain either does not exist or could not be contacted.' }
        $run = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $run).Result | Should -Be 'GAPS'
        $text = 'the plan page is there: 5 VM(s) in 0 wave(s); 13 lines, 7 OK, 0 MISSING, 6 NOT CHECKED; not read: the domain controllers of the domain'
        (Get-WaveRow $run).Detail | Should -Be $text
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        $html | Should -Match 'No VM has a wave in this run: the domain controllers are not known \(line DC-1\)\.'
        @(Get-WaveTable -Html $html).Count | Should -Be 0
        $lines = Get-WaveLines -Html $html
        $found = 'the domain controllers of the domain could not be read (The specified domain either does not exist or could not be contacted.): '
        $do = 'Choose step 10 again where the directory of the domain answers: domain controllers move one at a time, and last.'
        $lines['DC-1'] | Should -Be "NOT CHECKED|$($found)no VM is taken for one, and none gets a wave|$do"
        $want = "$($script:No)the domain controllers are not known (line DC-1)|Set right what line DC-1 says$script:See"
        foreach ($k in 1..5) { $lines["V-$k"] | Should -Be $want }
        Reset-WaveWorld
        Set-WaveWorld
        Mock Get-ChapterTwoPlanControllers { }
        $empty = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $empty).Detail | Should -Be $text
        $none = '^NOT CHECKED\|the domain controllers of the domain could not be read \(the directory named no domain controller\): '
        (Get-WaveLines -Html (Get-WaveHtml))['DC-1'] | Should -Match $none
    }

    # Given a run in which the step read less than the plan stands on: first gate A reads MISSING (the node that is
    # freed first cannot be emptied) while gate B places every VM; then tasks 10.2 and 10.4 are not in the run; then
    # task 10.3 reads OK but kept no place for the VMs; When task 10.5 runs; Then the page carries every line that
    # tasks 10.2 to 10.4 read, and one line NOT CHECKED for a task that did not read; it never reads as ready on a line
    # that is not OK; a line that another task read is judged in the row of that task, and the row of task 10.5 reads
    # GAPS for what no other row says (a task that did not read, places that were not kept); and without a place kept
    # for every VM no VM has a wave; So that the page never says more than the step read; As measured by the lines,
    # the page verdict, the waves and the rows.
    It 'S-PLAN-5: the page carries every line of tasks 10.2 to 10.4, and never reads as ready on less than the step' {
        Set-WaveWorld
        $global:HVDrain.Nodes['RUN-N2'].FreeGB = 10.0
        $run = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $run '10.2').Result | Should -Be 'GAPS'
        (Get-WaveRow $run).Result | Should -Be 'OK'
        (Get-WaveRow $run).Detail | Should -Be 'the plan page is there: 5 VM(s) in 4 wave(s); 13 lines, 12 OK, 1 MISSING, 0 NOT CHECKED'
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill warn">not ready</span>'
        (Get-WaveLines -Html $html)['GA-1'] | Should -Match '^MISSING\|'
        $waves = @(Get-WaveTable -Html $html | ForEach-Object { ($_ -split '\|')[0, 2] -join ' ' })
        $waves | Should -Be @('1 vm-a', '1 vm-b', '2 vm-c', '3 dc-2 (domain controller)', '4 dc-1 (domain controller)')
        Reset-WaveWorld
        Set-WaveWorld
        $part = Invoke-HVPlanRun -Ids '10.1', '10.3', '10.5'
        (Get-WaveRow $part).Result | Should -Be 'GAPS'
        $text = 'the plan page is there: 5 VM(s) in 4 wave(s); 12 lines, 10 OK, 0 MISSING, 2 NOT CHECKED; not read in this run: task 10.2, 10.4'
        (Get-WaveRow $part).Detail | Should -Be $text
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        (Get-WaveLines -Html $html)['T-10.4'] | Should -Be 'NOT CHECKED|it did not read in this run|Choose step 10 again, with task 10.4.'
        Reset-WaveWorld
        Set-WaveWorld
        Mock Get-PlanPlacedVms { }
        $lost = Invoke-HVPlanRun -Ids '10.1', '10.2', '10.3', '10.4', '10.5'
        (Get-WaveRow $lost '10.3').Result | Should -Be 'OK'
        (Get-WaveRow $lost).Result | Should -Be 'GAPS'
        $text = 'the plan page is there: 5 VM(s) in 0 wave(s); 13 lines, 8 OK, 0 MISSING, 5 NOT CHECKED; not read: the places that task 10.3 kept'
        (Get-WaveRow $lost).Detail | Should -Be $text
        $html = Get-WaveHtml
        $html | Should -Match '<span class="pill info">open</span>'
        (Get-WaveLines -Html $html)['V-1'] | Should -Be 'NOT CHECKED|no wave in this run: task 10.3 kept a place for 0 of the 5 VM(s)|Choose step 10 again.'
    }
}
