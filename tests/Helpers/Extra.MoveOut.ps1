# Helpers of the scenario tests of phase 5, flow O (from this server to the cluster) and the end tables of both flows: the start of a
# test, VMs on this server, one run of the phase with its answers, readers of what the run did, and assertions on the changing commands.
# Works on top of Extra.Move*.ps1 (the stand-in world). ASCII only.

# The VMs that a test moves live on this server under Hyper-V's folder of the settings (V:\Hyper-V), as the test VM does.
$global:HVOutDir = 'V:\Hyper-V'
$global:HVOutChanging = @('Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter', 'Remove-ClusterGroup',
    'Add-ClusterVirtualMachineRole', 'Install-WindowsFeature')

# Write-Table as the harness prints it, and the rows of every table of the run that has rows kept in HVOutTables (the last is the end table).
function global:Install-HVOutTables {
    $global:HVOutTables = New-Object System.Collections.ArrayList
    Mock Write-Table {
        $all = @($Rows | Where-Object { $_ })
        if ($all.Count -eq 0) { return }
        [void]$global:HVOutTables.Add($all)
        [void]$global:HVConsole.Add((($all | Format-Table -Property * -AutoSize -Wrap | Out-String -Width 220).TrimEnd()))
    }
}

# The start of a test of flow O, for BeforeEach: the move world, a record with the proof (care proven unless -Care says otherwise), and
# two VMs on this server: APP-NEW01 (running) and APP-OFF01 (off). -NoVms leaves them out, -NoProof leaves the proof out.
function global:Initialize-HVOut {
    param([string]$Care = 'proven', [switch]$NoVms, [switch]$NoProof)
    Initialize-HVMoveTest
    Install-HVOutTables
    if (-not $NoProof) { $null = Set-HVMoveProof -Care $Care }
    if ($NoVms) { return }
    $null = Add-HVOutVm -Name 'APP-NEW01' -State 'Running' -UsedGB 20
    $null = Add-HVOutVm -Name 'APP-OFF01' -State 'Off' -UsedGB 10
}

# A VM on this server (under V:\Hyper-V). More parameters of New-HVMoveVm go in -More (a hashtable of them).
function global:Add-HVOutVm {
    param([string]$Name, [string]$State = 'Running', [double]$UsedGB = 20, [double]$MemGB = 8, [hashtable]$More = @{})
    $extra = @{ MemGB = $MemGB; DiskGB = 100; UsedGB = $UsedGB; Clustered = $false }
    $splat = @{ Name = $Name; Dir = $global:HVOutDir; State = $State; Extra = $extra }
    foreach ($k in $More.Keys) { $splat[$k] = $More[$k] }
    return (Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm (New-HVMoveVm @splat))
}

# A VM of this server by name.
function global:Get-HVOutVm {
    param([string]$Name)
    return (Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name $Name)
}

# The entry of the record that says a VM of this server came from the cluster (way 'to this server', moved), as phase 5 wrote it then.
# -Group: the cluster role it had (New-HVMoveGroupEntry); -WasSwitch: the switch of its first card on the cluster; -StartAction: what it
# was there. Returns the entry; Set-HVOutOrigins puts entries into the record.
function global:New-HVOutOrigin {
    param([string]$Name, [string]$From = 'AZL-N1', [string]$FromFolder = '', $Group = $null, [string]$WasSwitch = '', [string]$StartAction = '')
    $vm = Get-HVOutVm -Name $Name
    if (-not $FromFolder) { $FromFolder = "C:\ClusterStorage\Volume1\$Name" }
    $entry = New-HVMoveEntry -Vm $vm -Way 'to this server' -Result 'moved' -From $From -To "$env:COMPUTERNAME" -Folder "$($vm.Path)" `
        -FromFolder $FromFolder -Group $Group -Net 'answered'
    if ($WasSwitch) { $entry.cards[0].was = $WasSwitch }
    if ($StartAction) { $entry.startAction = $StartAction }
    return $entry
}

# The record with the proof and these entries (the care of the proof: -Care).
function global:Set-HVOutOrigins {
    param([object[]]$Entries, [string]$Care = 'proven')
    return (Set-HVMoveProof -Care $Care -Moves @($Entries))
}

# One run of phase 5 up to its end. -Pick is the first answer (3 = flow O, 2 = flow I); -Keys the keys of the marking list; -Answers the
# typed answers after the pick (place, live question, steps). Returns the exit code. The console and the calls stay in the world.
function global:Invoke-HVOutRun {
    param([string[]]$Answers = @(), [string[]]$Keys = @('1', 'Enter'), [string]$Pick = '3')
    $global:HVCanReadKey = $true
    Set-HVKeys $Keys
    Set-HVAnswers (@($Pick) + @($Answers))
    $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
    return (Get-HVExit (Invoke-PhaseMove -Cfg $cfg))
}

# The number of calls of each changing command of phase 5 (Move-VM, Connect and Disconnect-VMNetworkAdapter, Remove-ClusterGroup,
# Add-ClusterVirtualMachineRole, Install-WindowsFeature), by name.
function global:Get-HVOutCounts {
    $counts = [ordered]@{}
    foreach ($n in $global:HVOutChanging) { $counts[$n] = @(Get-HVMoveCalls -Name $n).Count }
    return $counts
}

# Says what the changing commands were: -Expect is a table command -> count; a command that is not named must not have run at all.
function global:Assert-HVOutChanges {
    param([hashtable]$Expect = @{})
    $counts = Get-HVOutCounts
    foreach ($name in @($counts.Keys)) {
        $want = 0
        if ($Expect.ContainsKey($name)) { $want = [int]$Expect[$name] }
        $counts[$name] | Should -Be $want -Because "$name was called $($counts[$name]) time(s), the test expects $want"
    }
    @(Get-HVChangeCalls | Where-Object { $global:HVOutChanging -notcontains $_ }).Count | Should -Be 0 -Because 'no other changing command ran'
}

# Where a VM of the world is: 'host', the full name of a node, 'nowhere', or several places joined with '+' (a twin).
function global:Get-HVOutWhere {
    param([string]$Name)
    $found = @()
    foreach ($vm in @(Get-HVMoveList -Where 'host')) { if ($vm.Name -eq $Name) { $found += 'host' } }
    foreach ($fqdn in @($global:HVWorld.Nodes.Keys | Sort-Object)) {
        foreach ($vm in @(Get-HVMoveList -Where $fqdn)) { if ($vm.Name -eq $Name) { $found += $fqdn } }
    }
    if ($found.Count -eq 0) { return 'nowhere' }
    return ($found -join '+')
}

# Says where VMs are: -Expect is a table VM name -> 'host' or a node's full name; every VM is on that one computer and nowhere else.
function global:Assert-HVOutWhere {
    param([hashtable]$Expect)
    foreach ($name in @($Expect.Keys)) { Get-HVOutWhere -Name $name | Should -Be $Expect[$name] -Because "where $name is" }
}

# The record read back from its file ($null when there is none), and the entries of one VM in it, in order.
function global:Read-HVOutRecord {
    $path = Get-HVMoveRecordPath
    if (-not [System.IO.File]::Exists($path)) { return $null }
    return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}
function global:Get-HVOutEntries {
    param([string]$Name)
    $r = Read-HVOutRecord
    return @(@($r.moves) | Where-Object { $_ -and "$($_.vm)" -eq $Name })
}

# The text of the record file as it is now ('' without a file): a test that nothing was written compares it before and after.
function global:Get-HVOutRecordText {
    $path = Get-HVMoveRecordPath
    if (-not [System.IO.File]::Exists($path)) { return '' }
    return (Get-Content -LiteralPath $path -Raw)
}

# The rows of the last table of the run (the end table of a flow).
function global:Get-HVOutEndRows { return @(Get-HVEndRows) }

# The rows of the last THE VMS OF THIS RUN of the console: one INFO line for each VM, "<VM> (now on <where>, <words> <t>): <result>"
# ("<VM> (now on <where>): <result>" without a time), as objects with VM, Result, Time ('-' for none), Took (the words) and Now on.
function global:Get-HVEndRows {
    $lines = @($global:HVConsole)
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ("$($lines[$i])" -like '==== THE VMS OF THIS RUN *') { $start = $i } }
    if ($start -lt 0) { return @() }
    $rows = @()
    for ($i = $start + 1; $i -lt $lines.Count -and "$($lines[$i])" -notlike '==== *'; $i++) {
        $took = '(?<took>off for|copied and registered in|moved in|time)'
        if ("$($lines[$i])" -notmatch "^  INFO  (?<vm>.+?) \(now on (?<on>[^,)]*)(, $took (?<time>[^)]*))?\): (?<result>.*)$") { continue }
        $time = '-'
        if ($Matches.time) { $time = $Matches.time }
        $rows += [pscustomobject][ordered]@{ VM = $Matches.vm; Result = $Matches.result; Time = $time; Took = "$($Matches.took)"; 'Now on' = $Matches.on }
    }
    return $rows
}

# True when the first console line that matches each pattern comes after the one of the pattern before it (the order of the questions).
function global:Test-HVOutOrder {
    param([string[]]$Patterns)
    $lines = @($global:HVConsole)
    $prev = -1
    foreach ($p in $Patterns) {
        $at = -1
        for ($i = $prev + 1; $i -lt $lines.Count; $i++) { if ("$($lines[$i])" -match $p) { $at = $i; break } }
        if ($at -lt 0) { return $false }
        $prev = $at
    }
    return $true
}

# A node that stops being usable between two steps: Get-ClusterNode shows the node as it is until it was read -After times, and as -State
# and -Drain say from then on. Call it inside the test (it makes a mock); the world's own reads do the rest.
function global:Set-HVOutNodeFlip {
    param([int]$After, [string]$Node = 'AZL-N1', [string]$State = 'Down', [string]$Drain = '')
    $global:HVOutFlip = @{ After = $After; Node = $Node; State = $State; Drain = $Drain; Reads = 0 }
    Mock Get-ClusterNode {
        Add-HVMoveCall 'Get-ClusterNode' @{ Cluster = $Cluster; Name = "$Name" }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterNode'
        $f = $global:HVOutFlip
        $f.Reads = [int]$f.Reads + 1
        if ($f.Reads -gt $f.After) { $global:HVWorld.NodeNow[$f.Node] = @{ State = $f.State; Drain = $f.Drain } }
        Get-HVMoveClusterNodes -Name $Name
    }
}

# How many lines of the console match a pattern (any text of the run), and how many status lines (Write-Line: "STATUS text") match.
function global:Get-HVOutSeen { param([string]$Pattern) return @(Get-HVConsoleMatch $Pattern).Count }
function global:Get-HVOutSaid { param([string]$Pattern) return @(Get-HVLineMatch $Pattern).Count }

# The volumes of the world as Get-ClusterSharedVolume lists them, less what the moves so far took from each: HVOutUse is a table VM name ->
# GB that the move of that VM takes from the volume whose path its destination folder lies under.
function global:Get-HVOutVolumesNow {
    $moved = @(Get-HVMoveCalls -Name 'Move-VM')
    foreach ($v in @($global:HVWorld.ClusterVolumes)) {
        $copy = $v.Clone()
        $into = @($moved | Where-Object { "$($_.Args.DestinationStoragePath)".StartsWith("$($v.Path)\") })
        foreach ($m in $into) { $copy.FreeGB = [double]$copy.FreeGB - [double]$global:HVOutUse["$($m.Args.VM)"] }
        New-HVMoveVolumeObject -V $copy
    }
}

# The free space of a shared volume shrinks when a VM was moved into it (the world does not model that): -Use is the table of
# Get-HVOutVolumesNow. Call it inside the test (it makes a mock).
function global:Set-HVOutVolumeUse {
    param([hashtable]$Use)
    $global:HVOutUse = $Use
    Mock Get-ClusterSharedVolume {
        Add-HVMoveCall 'Get-ClusterSharedVolume' @{ Cluster = $Cluster }
        Assert-HVMoveCluster -Cluster $Cluster -Command 'Get-ClusterSharedVolume' -Read
        Get-HVOutVolumesNow
    }
}

# A refusal of flow O for one VM: exit 1, one FAIL line that says why, the steps after the check left out, no changing command at all, the
# VM still on this server, the record file as it was (-Before: its text before the run), and the end table row "not moved: <why>".
function global:Assert-HVOutRefusal {
    param([int]$Code, [string]$Reason, [string]$Name = 'APP-NEW01', [string]$Before = '')
    $Code | Should -Be 1
    Get-HVOutSaid ('^FAIL ' + [regex]::Escape($Reason) + '$') | Should -Be 1
    Get-HVOutSaid '^INFO O\.2 Move: not done, the check found what stops the move\. Nothing was changed by this step\.$' | Should -Be 1
    Assert-HVOutChanges @{}
    Assert-HVOutWhere @{ $Name = 'host' }
    if ($Before) { Get-HVOutRecordText | Should -Be $Before }
    $row = @(Get-HVOutEndRows | Where-Object { $_.VM -eq $Name })[0]
    $row.Result | Should -Be "not moved: $Reason"
    $row.'Now on' | Should -Be 'this server'
}

# Empties what a run printed and called, the commands of phase 5 that the world recorded and the tables of the run, so that a second run in
# the same test starts clean. The world, the record file and the answer queues stay as they are.
function global:Clear-HVOutRun {
    Clear-HVRun
    $global:HVWorld.MoveCalls = New-Object System.Collections.ArrayList
    $global:HVOutTables.Clear()
}

# Something happens in the world right after the marking (the Enter of the list): -Action is a script block. Call it inside the test.
function global:Set-HVOutAfterMarking {
    param([scriptblock]$Action)
    $global:HVOutMarked = $Action
    Mock Read-Key {
        Add-HVCall 'Read-Key'
        $key = $global:HVKeys.Dequeue()
        if ("$($key.Key)" -eq 'Enter') { & $global:HVOutMarked }
        $key
    }
}

# Something happens in the world right after Move-VM moved a VM (the world's own move is done first): -Action is a script block.
function global:Set-HVOutAfterMove {
    param([scriptblock]$Action)
    $global:HVOutMoved = $Action
    Mock Move-VM {
        $p = @{ Vm = $VM; DestinationHost = $DestinationHost; Storage = [bool]$IncludeStorage; Folder = $DestinationStoragePath }
        Add-HVMoveCall 'Move-VM' (Get-HVMoveArgs @p -Report $CompatibilityReport)
        $report = $CompatibilityReport
        if (-not $report) { $report = New-HVMoveReport @p }
        Invoke-HVMoveExecute -Report $report
        & $global:HVOutMoved
        if ($PassThru) { $report.VM }
    }
}
