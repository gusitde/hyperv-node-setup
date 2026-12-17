# Helpers of the end-to-end scenario (Scenario.EndToEnd.Tests.ps1): the console text of a run in a fixed form,
# what was typed at each question, and the stored runs that the page DRY-RUN.html is built from. ASCII only.

# The folder of the stored runs (source/dryrun/runs) and the name that the temp folder gets in the text.
function global:Get-HVE2ERunsFolder { return [System.IO.Path]::Combine("$global:HVRoot", 'source', 'dryrun', 'runs') }
function global:Get-HVE2EShownFolder { return 'C:\Program Files\HyperV-Node-Setup' }

# A session that remembers what was typed: after Install-HVMocks the answers are put on the console, one line
# "  TYPED <text>" after the question ("<Enter>" when nothing was typed). The marked lists take keys, not text.
function global:Install-HVE2EMocks {
    Mock Read-Answer {
        Add-HVCall 'Read-Answer'
        $answer = Get-HVNextAnswer -Prompt $Prompt
        $shown = $(if ("$answer".Trim()) { "$answer" } else { '<Enter>' })
        [void]$global:HVConsole.Add("  TYPED $shown")
        return $answer
    }
}

# The temp folder of the test becomes C:\Program Files\HyperV-Node-Setup, with the rest of the path in Windows form.
function global:Convert-HVE2EPaths {
    param([string]$Text)
    $shown = Get-HVE2EShownFolder
    foreach ($folder in @($global:HVTempFolder, ($global:HVTempFolder -replace '\\', '/'))) {
        $pattern = [regex]::Escape($folder) + '([/\\][^\s''"]*)?'
        $Text = [regex]::Replace($Text, $pattern, { param($m) $shown + ($m.Groups[1].Value -replace '/', '\') })
    }
    return $Text
}

# The time column of a results table: every task took no time (a stand-in value), a task not run keeps its "-".
function global:Convert-HVE2ETimes {
    param([string]$Text)
    $row = '(?m)^(  \S+ +.{1,48} +(?:OK|FAIL|SKIP|STOP) +)\d\d:\d\d$'
    return ([regex]::Replace($Text, $row, '${1}00:00'))
}

# What differs from machine to machine or from minute to minute is a stand-in value: the version of PowerShell that runs
# the stand-in server (Windows PowerShell 5.1, whose third number is the build of its Windows, as the run shows it) and the
# time of the notes of the steps (with its zone, when it has one).
function global:Convert-HVE2EFixed {
    param([string]$Text)
    $build = '20348'
    if ($Text -match '\(build (\d+)\)') { $build = $Matches[1] }
    $Text = $Text -replace '\(PowerShell \d+(\.\d+)*\)', "(PowerShell 5.1.$build.2849)"
    return ($Text -replace '\d{4}-\d\d-\d\d \d\d:\d\d( UTC[+-]\d\d:\d\d)?', '2026-12-08 09:00')
}

# The console text of the run as it is stored: one text, lines ended by LF, the same on every run.
function global:Get-HVE2EText {
    $text = (($global:HVConsole -join "`n") + "`n").Replace("`r`n", "`n")
    return (Convert-HVE2EFixed (Convert-HVE2ETimes (Convert-HVE2EPaths $text)))
}

# With HV_SCENARIO_OUT set the run is written to that folder; without it the run is compared with the stored file.
# Returns an empty text when the run is as stored (or was written), else a plain message that says what to do.
function global:Save-HVE2ERun {
    param([string]$Name)
    $text = Get-HVE2EText
    if ($env:HV_SCENARIO_OUT) {
        $null = [System.IO.Directory]::CreateDirectory($env:HV_SCENARIO_OUT)
        [System.IO.File]::WriteAllText((Join-Path $env:HV_SCENARIO_OUT $Name), $text, (New-Object System.Text.UTF8Encoding($false)))
        return ''
    }
    $stored = [System.IO.Path]::Combine((Get-HVE2ERunsFolder), $Name)
    if (-not [System.IO.File]::Exists($stored)) { return "The stored run $Name is missing. $(Get-HVE2EHowTo)" }
    $old = [System.IO.File]::ReadAllText($stored, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
    if ($old -ceq $text) { return '' }
    return "The code prints something else than the stored run $Name. $(Get-HVE2EHowTo)"
}

function global:Get-HVE2EHowTo {
    return 'To capture the runs again set HV_SCENARIO_OUT to the folder source/dryrun/runs and run this file, then build DRY-RUN.html again.'
}

# The task ids (1.1 ... 4.4, M.1 ... M.3, C.1, T.1 ... R.1) that a run showed with a task head ("TASK n/m  1.2  Storage").
function global:Get-HVE2EShownSteps {
    $heads = @($global:HVConsole | Where-Object { $_ -match '^  TASK \d+/\d+ +\S+ ' })
    return @($heads | ForEach-Object { ($_ -split '\s+')[3] })
}

# The results table of the run: Id, Name, Result of each row ("  1.2   Storage   OK     00:00").
function global:Get-HVE2ETableRows {
    $rows = @($global:HVConsole | Where-Object { $_ -match '^  (\d|[MCTIOR])\.\d+[a-c]? +.{1,48} +(OK|DONE|FAIL|SKIP|STOP|LEFT) +(\d\d:\d\d|-)$' })
    return @($rows | ForEach-Object { $_ -replace '^  (\S+) +.{1,48} +(\S+) +(\S+)$', '$1 $2' })
}

# The two ports of the stand-in server of the page: 25 Gbps cards, still under their Windows names (Ethernet 1 and 2),
# so that task 1.1 renames them. The world's own default shows 10 Gbps in the port list and 25 Gbps to the scan;
# on the page a reader sees both, so here they agree.
function global:Set-HVE2EPorts {
    $W = $global:HVWorld
    $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel E810-XXV #1' -Mac '00-11-22-33-44-01'),
        (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel E810-XXV #2' -Mac '00-11-22-33-44-02'))
    foreach ($nic in $W.Adapters) { $nic.LinkSpeed = '25 Gbps' }
    foreach ($row in $W.HwInfo) { $row.InterfaceDescription = "$($row.InterfaceDescription)" -replace 'X710', 'E810-XXV' }
}

# The cluster AZL-OLD with its three nodes and four VMs, as the scenario of the steps builds it.
function global:Add-HVE2ECluster {
    param($W)
    Add-HVCluster -W $W
    $W.Nodes['azl-n1.corp.example'].VMs = @((New-HVClusterVm -Name 'APP-SQL01' -Cpu 16 -MemGB 128 -DiskGB 1200 -UsedGB 820 -Vlan 210),
        (New-HVClusterVm -Name 'DC01' -Cpu 2 -MemGB 8 -DiskGB 127 -UsedGB 38))
    $W.Nodes['azl-n2.corp.example'].VMs = @((New-HVClusterVm -Name 'BI-RPT01' -Cpu 8 -MemGB 32 -DiskGB 400 -UsedGB 205 `
        -Dynamic $true -MaxGB 64 -AssignedGB 38))
    $W.Nodes['azl-n3.corp.example'].VMs = @((New-HVClusterVm -Name 'FS01' -Cpu 4 -MemGB 16 -DiskGB 2400 -UsedGB 1730 -Snaps 2))
}

# The rows of the results table against what is expected: Expected is a hashtable of task id to result. Every id is
# in the table once with that result, and nothing else is in it; the task heads of the run are those tasks that ran.
function global:Test-HVE2ERows {
    param([hashtable]$Expected, [string[]]$Heads)
    $rows = @(Get-HVE2ETableRows)
    $rows.Count | Should -Be $Expected.Count -Because 'each task of the step is in the results table once'
    foreach ($id in $Expected.Keys) {
        @($rows | Where-Object { $_ -ceq "$id $($Expected[$id])" }).Count | Should -Be 1 -Because "task $id is $($Expected[$id])"
    }
    @(Get-HVE2EShownSteps) -join ',' | Should -Be ($Heads -join ',') -Because 'the tasks that were announced, asked and done'
}

# The expected rows of a step: the task ids, all with one result (a later id may be given another result).
function global:New-HVE2EExpected {
    param([string[]]$Ids, [string]$Result, [hashtable]$Other = @{})
    $map = @{}
    foreach ($id in $Ids) { $map[$id] = $Result }
    foreach ($id in $Other.Keys) { $map[$id] = $Other[$id] }
    return $map
}
