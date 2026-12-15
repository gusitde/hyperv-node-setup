# Phase 6 (the migration report). Given the record of the moves holds at least one move; when phase 6 runs; then it writes
# HyperV-Node.migration.html next to the script with one row for each move and where each VM is on this server now, and changes
# nothing; so that the person who ran the migration can hand on a record of what moved; as measured by: every entry of the
# record appears once, a name from outside is written as text, and with no move on record no page is written.
# Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-Page { return (Join-Path (Get-HVFolder) 'HyperV-Node.migration.html') }
    function script:Read-Page { return [System.IO.File]::ReadAllText((Get-Page)) }
    function script:Invoke-P6 { return (Get-HVExit (Invoke-PhaseMigration -Cfg (New-HVP5Cfg))) }
    # A VM on this server that the record says came from the cluster, with its entry.
    function script:Add-Arrived {
        param([string]$Name, [int]$Seconds = 294, [string]$Result = 'moved', [string]$Net = 'not checked', [switch]$Away)
        $vm = New-HVMoveVm -Name $Name -Dir 'V:\Hyper-V' -StartAction 'Nothing'
        if (-not $Away) { $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $vm }
        $entry = @{ Vm = $vm; Way = 'to this server'; Result = $Result; From = 'AZL-N1'; To = "$env:COMPUTERNAME"; Folder = "V:\Hyper-V\$Name"
            FromFolder = "C:\ClusterStorage\Volume1\$Name"; Seconds = $Seconds; Net = $Net; Group = (New-HVMoveGroupEntry -Name $Name) }
        return (New-HVMoveEntry @entry)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Phase 6: the page from the record of the moves' {
    BeforeEach {
        Initialize-HVP5
        $script:Moves = @((Add-Arrived -Name 'APP-WEB01'), (Add-Arrived -Name 'APP-SQL09' -Seconds 3725 -Net 'answered'))
        $null = Set-HVMoveProof -Moves $script:Moves
        $script:Before = Get-HVP5Snapshot
    }

    It 'ends with 0, its three steps are OK, and the page is next to the script' {
        Invoke-P6 | Should -Be 0
        foreach ($step in '6\.1 +The record', '6\.2 +This server now', '6\.3 +Report page') {
            (Get-HVConsoleMatch "^  $step +OK +\d\d:\d\d").Count | Should -Be 1
        }
        (Get-HVLineMatch '^OK checked: 2 move\(s\) of 2 workload VM\(s\) are on record, and 0 entry\(ies\) that do not say moved$').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: 2 of 2 VM\(s\) of the record are on this server now$').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 6 is complete\. Nothing was moved\. Nothing was changed\.$').Count | Should -Be 1
        [System.IO.File]::Exists((Get-Page)) | Should -BeTrue
    }
    It 'the page holds each move once: the VM, from and to, the time away, and where it is now' {
        $null = Invoke-P6
        $page = Read-Page
        foreach ($name in 'APP-WEB01', 'APP-SQL09') { ([regex]::Matches($page, "<td><b>$name</b>")).Count | Should -Be 1 }
        $page | Should -Match 'AZL-N1 &rarr; '
        $page | Should -Match '<td class="num">04:54</td>'
        $page | Should -Match '<td class="num">1:02:05</td>'
        ([regex]::Matches($page, 'on this server, Running')).Count | Should -Be 2
        $page | Should -Match 'its network was not checked \(it answered no ping before the move\)'
        $page | Should -Match 'it does not start by itself when this server restarts'
    }
    It 'changes nothing: no VM, no cluster role, no record, and no changing command' {
        $null = Invoke-P6
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $script:Before
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'a session that cannot ask writes the page too, and the note of the phase' {
        Set-HVCanAsk $false
        Get-HVExit (Invoke-Phase -Number 6 -Cfg (New-HVP5Cfg)) | Should -Be 0
        [System.IO.File]::Exists((Get-Page)) | Should -BeTrue
        (Read-PhaseState)['6'].code | Should -Be 0
    }
    It 'a server with a desktop opens the page through explorer.exe, one without does not' {
        $old = $env:SystemRoot; $env:SystemRoot = 'C:\Windows'
        try {
            Mock Start-Process { Add-HVCall 'Start-Process' }
            $null = Invoke-P6
            Get-HVCallCount 'Start-Process' | Should -Be 0
            $global:HVDesktop = $true
            $null = Invoke-P6
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
                $FilePath -eq 'C:\Windows\explorer.exe' -and $ArgumentList -eq ('"' + (Get-Page) + '"')
            }
        }
        finally { $env:SystemRoot = $old }
    }
}

Describe 'Phase 6: what the page says when the record and this server differ' {
    BeforeEach { Initialize-HVP5 }

    It 'a VM that the record says came here and that is not here gets a warning in its row' {
        $null = Set-HVMoveProof -Moves @((Add-Arrived -Name 'APP-GONE01' -Away))
        Invoke-P6 | Should -Be 0
        Read-Page | Should -Match '<span class="pill warn">NOT on this server now, although the record says it came here: look for it</span>'
        (Get-HVLineMatch '^OK checked: 0 of 1 VM\(s\) of the record are on this server now$').Count | Should -Be 1
    }
    It 'a VM that went to the cluster is said to be there by the record, and that server is not asked' {
        $vm = New-HVMoveVm -Name 'APP-BACK01'
        $back = @{ Vm = $vm; Way = 'to the cluster'; Result = 'role made'; From = "$env:COMPUTERNAME"; To = 'AZL-N1'
            Folder = 'C:\ClusterStorage\Volume1\APP-BACK01' }
        $null = Set-HVMoveProof -Moves @((New-HVMoveEntry @back))
        Invoke-P6 | Should -Be 0
        Read-Page | Should -Match 'not on this server: the record says it went to AZL-N1 \(that server was not asked\)'
    }
    It 'an entry that does not say moved is listed apart, with what the record says' {
        $null = Set-HVMoveProof -Moves @((Add-Arrived -Name 'APP-HALF01' -Result 'not moved: the copy failed' -Away), (Add-Arrived -Name 'APP-WEB01'))
        Invoke-P6 | Should -Be 0
        $page = Read-Page
        $page | Should -Match 'Not moved, or left half done</h2><table>'
        $page | Should -Match '<td>not moved: the copy failed</td>'
        (Get-HVLineMatch '^OK checked: 1 move\(s\) of 1 workload VM\(s\) are on record, and 1 entry\(ies\) that do not say moved$').Count | Should -Be 1
    }
    It 'the test VM that the proof of the path made is no workload: its move is listed with the proof' {
        $made = Add-Arrived -Name 'VM01-path'
        $made['test'] = $true
        $null = Set-HVMoveProof -Moves @((Add-Arrived -Name 'APP-WEB01'), $made)
        Invoke-P6 | Should -Be 0
        (Get-HVLineMatch '^OK checked: 1 move\(s\) of 1 workload VM\(s\) are on record, and 0 entry\(ies\) that do not say moved$').Count | Should -Be 1
        $page = Read-Page
        $at = $page.IndexOf('The moves of the test VM (the proof of the path)')
        $at | Should -BeGreaterThan 0
        $page.IndexOf('<b>VM01-path</b>') | Should -BeGreaterThan $at
        $page.IndexOf('<b>APP-WEB01</b>') | Should -BeLessThan $at
        (ConvertTo-MoveEntry -Entry $made).test | Should -BeTrue
        (ConvertTo-MoveEntry -Entry (Add-Arrived -Name 'APP-SQL09')).test | Should -BeFalse
    }
    It 'only the last move of a VM says where it is now' {
        $first = Add-Arrived -Name 'APP-TWICE1'
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'APP-TWICE1'
        $second = New-HVMoveEntry -Vm $vm -Way 'to this server' -From 'AZL-N2' -To "$env:COMPUTERNAME" -Folder 'V:\Hyper-V\APP-TWICE1' -At '2026-12-08 11:45'
        $null = Set-HVMoveProof -Moves @($first, $second)
        Invoke-P6 | Should -Be 0
        $page = Read-Page
        ([regex]::Matches($page, 'moved again later: see its last row')).Count | Should -Be 1
        ([regex]::Matches($page, 'on this server, Running')).Count | Should -Be 1
    }
    It 'a name with HTML in it is written as text, never as a part of the page' {
        $null = Set-HVMoveProof -Moves @((Add-Arrived -Name '<script>x</script>&"'))
        Invoke-P6 | Should -Be 0
        $page = Read-Page
        $page | Should -Not -Match '<script'
        $page | Should -Match '<td><b>&lt;script&gt;x&lt;/script&gt;&amp;&quot;</b>'
    }
    It 'this server cannot be read: step 6.2 fails, the page is written and says so, and the phase ends with 1' {
        $null = Set-HVMoveProof -Moves @((Add-Arrived -Name 'APP-WEB01'))
        Mock Get-VM { throw 'the Hyper-V service does not answer' }
        Invoke-P6 | Should -Be 1
        (Get-HVLineMatch '^FAIL Step 6\.2 This server now failed: .*this server could not be read \(the Hyper-V service does not answer\)').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 6 wrote the page, but this server could not be read').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 6 is complete').Count | Should -Be 0
        Read-Page | Should -Match 'this server could not be read \(the Hyper-V service does not answer\)'
    }
}

Describe 'Phase 6: no page without a record to report' {
    BeforeEach { Initialize-HVP5 }

    It 'no record: an INFO line, exit 1, no page, no step' {
        if ([System.IO.File]::Exists((Get-HVMoveRecordPath))) { Remove-Item -LiteralPath (Get-HVMoveRecordPath) }
        Invoke-P6 | Should -Be 1
        $said = '^INFO No move is on record yet \(.+HyperV-Node\.moves\.json\): phase 5 moves VMs first\. No page was written\.$'
        (Get-HVLineMatch $said).Count | Should -Be 1
        [System.IO.File]::Exists((Get-Page)) | Should -BeFalse
        (Get-HVConsoleMatch 'STEP 1/3').Count | Should -Be 0
    }
    It 'a record with a proof and no move: the same' {
        $null = Set-HVMoveProof
        Invoke-P6 | Should -Be 1
        (Get-HVLineMatch '^INFO No move is on record yet').Count | Should -Be 1
        [System.IO.File]::Exists((Get-Page)) | Should -BeFalse
    }
    It 'a record that cannot be read: a FAIL line names the file, exit 1, no page, and the record is not touched' {
        $path = Set-HVMoveRecord -Text '{ cut'
        Invoke-P6 | Should -Be 1
        $said = '^FAIL Phase 6: the record of the moves .+HyperV-Node\.moves\.json cannot be read \(.+\)\. No page was written\.$'
        (Get-HVLineMatch $said).Count | Should -Be 1
        [System.IO.File]::Exists((Get-Page)) | Should -BeFalse
        [System.IO.File]::ReadAllText($path) | Should -Be '{ cut'
    }
    It 'a record that another computer wrote: a FAIL line names that computer, exit 1, no page' {
        $null = Set-HVMoveProof -Computer 'HV-NODE-77' -Moves @((Add-Arrived -Name 'APP-WEB01'))
        Invoke-P6 | Should -Be 1
        $said = '^FAIL Phase 6: the record of the moves .+ was written on HV-NODE-77: it is not this server''s record\. No page was written\.$'
        (Get-HVLineMatch $said).Count | Should -Be 1
        [System.IO.File]::Exists((Get-Page)) | Should -BeFalse
    }
}
