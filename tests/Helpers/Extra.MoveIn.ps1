# Helpers for the tests of flow I of phase 5 (Phase5.In*.Tests.ps1): the move from the cluster to this server. They sit on top of the
# stand-in world of the moves (Extra.Move*.ps1) and add nothing to it: a start for every test, a run of the phase with marks and
# answers, and readers for what a test proves (the calls of the changing commands, where a VM is, the record, the end table). ASCII only.
#
# The list of flow I in the world as it is made: 1 APP-SQL01 (AZL-N1, running), 2 APP-WEB01 (AZL-N1, running), 3 APP-DB02 (AZL-N2, off).
# Questions in the order they come: the choice of the flow, the live question (only when a marked VM runs), then for each VM the
# questions of I.2 (only a VM with a role), I.4 and R.1 (only after a move that did not happen).

$global:HVInTables = New-Object System.Collections.ArrayList
$global:HVInChanging = @('Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter', 'Remove-ClusterGroup',
    'Add-ClusterVirtualMachineRole', 'Install-WindowsFeature')

# The start of a test: a finished host, the cluster with the link done, the move world, the record with a proof of the path
# (-Care 'proven' by default, with Hyper-V's answer for the clustered test VM: none), a console that reads keys, and the tables that
# the product writes kept for the test (Get-HVInTable). Returns the settings of the run.
function global:Initialize-HVIn {
    param([string]$Care = 'proven', [string]$CareWhy = '', [switch]$NoProof)
    Initialize-HVMoveTest
    $global:HVInTables = New-Object System.Collections.ArrayList
    Mock Write-Table {
        [void]$global:HVInTables.Add(@($Rows | Where-Object { $null -ne $_ }))
        if (@($Rows).Count -gt 0) { [void]$global:HVConsole.Add((($Rows | Format-Table -Property * -AutoSize -Wrap | Out-String -Width 220).TrimEnd())) }
    }
    $global:HVInHook = @{}
    $global:HVInSeen = @{}
    Install-HVInHooks
    if (-not $NoProof) { $null = Set-HVMoveProof -Care $Care -CareWhy $CareWhy -Clustered @{ ids = @(); error = '' } }
    $global:HVCanReadKey = $true
    $global:HVInCfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    return $global:HVInCfg
}

# Runs phase 5, chooses flow I (the choice is 2 on the page), marks the lines with the keys in -Marks and takes them with Enter, and
# answers the questions that follow with -Answers in their order (y, n, yes for a typed question). The log of the run starts empty.
# Returns the exit code of the phase.
function global:Invoke-HVIn {
    param([string[]]$Marks = @('1'), [string[]]$Answers = @(), [string]$Choice = '2')
    Clear-HVRun
    $global:HVInTables.Clear()
    $global:HVWorld.MoveCalls.Clear()
    $global:HVInSeen = @{}
    Save-HVInStates
    Set-HVKeys (@($Marks) + @('Enter'))
    Set-HVAnswers (@($Choice) + @($Answers))
    $global:HVInExit = Get-HVExit (Invoke-PhaseMove -Cfg $global:HVInCfg)
    return $global:HVInExit
}

# The state of every VM of the world before a run (name -> state): what a refusal must leave as it was.
function global:Save-HVInStates {
    $global:HVInStates = @{}
    foreach ($place in @('host') + @($global:HVWorld.Nodes.Keys)) {
        foreach ($vm in @(Get-HVMoveList -Where $place)) { $global:HVInStates["$($vm.Name)"] = "$($vm.State)" }
    }
}

# How often a command was called in the last run (the changing ones and the reads of the cluster), or its calls with their arguments.
function global:Get-HVInCount { param([string]$Name) return @(Get-HVMoveCalls -Name $Name).Count }
function global:Get-HVInCalls { param([string]$Name) return @(Get-HVMoveCalls -Name $Name) }

# Proves the changing commands of the last run: -Expect names the ones that ran and how often, every other one of the six ran never.
function global:Assert-HVInCalls {
    param([hashtable]$Expect = @{})
    foreach ($name in $global:HVInChanging) {
        $want = 0
        if ($Expect.ContainsKey($name)) { $want = [int]$Expect[$name] }
        (Get-HVInCount $name) | Should -Be $want -Because "$name was called $(Get-HVInCount $name) time(s)"
    }
}

# A refusal changes nothing: none of the six commands ran.
function global:Assert-HVInNoChange { Assert-HVInCalls @{} }

# A VM of the world by name, wherever it is (this server first, then the nodes in order), or $null.
function global:Get-HVInVm {
    param([string]$Name)
    foreach ($place in @('host') + @($global:HVWorld.Nodes.Keys | Sort-Object)) {
        $found = @(Get-HVMoveList -Where $place | Where-Object { $_.Name -eq $Name }) | Select-Object -First 1
        if ($found) { return $found }
    }
    return $null
}

# Where the VM is registered by name: 'host' for this server, else the short name of the node, one text for every place.
function global:Get-HVInWhere {
    param([string]$Name)
    $at = @()
    foreach ($place in @('host') + @($global:HVWorld.Nodes.Keys | Sort-Object)) {
        if (@(Get-HVMoveList -Where $place | Where-Object { $_.Name -eq $Name }).Count -gt 0) { $at += (("$place" -split '\.')[0]) }
    }
    return ($at -join ' ')
}

# The cluster role of the VM in the world (the table of roles by id), or $null.
function global:Get-HVInRole {
    param([string]$Name)
    $vm = Get-HVInVm -Name $Name
    if (-not $vm) { return $null }
    return $global:HVWorld.ClusterRoles["$($vm.VMId)".ToLower()]
}

# The record file as the product wrote it, read back (or $null when there is none), and the entries of one VM in its order.
function global:Get-HVInRecord {
    $path = Get-HVMoveRecordPath
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}
function global:Get-HVInEntries {
    param([string]$Name)
    $record = Get-HVInRecord
    if (-not $record) { return @() }
    return @(@($record.moves) | Where-Object { $_.vm -eq $Name })
}

# The last table that the run wrote and that has this column (Why: the list of the VMs that cannot move); 'Now on': the lines of the
# VMs of the run (Get-HVEndRows).
function global:Get-HVInTable {
    param([string]$Column)
    if ($Column -eq 'Now on') { return @(Get-HVEndRows) }
    $hits = @($global:HVInTables | Where-Object { @($_).Count -gt 0 -and $null -ne @($_)[0].PSObject.Properties[$Column] })
    if ($hits.Count -eq 0) { return @() }
    return @($hits[-1])
}

# The row of one VM in the end table of the run, or $null.
function global:Get-HVInEnd {
    param([string]$Name)
    return (@(Get-HVInTable -Column 'Now on') | Where-Object { $_.VM -eq $Name } | Select-Object -First 1)
}

# The console lines (Write-Line: "STATUS text") that hold a text, the text taken as it is (no pattern).
function global:Get-HVInLines {
    param([string]$Status, [string]$Text)
    return @($global:HVLines | Where-Object { $_.StartsWith("$Status ") -and $_.Contains($Text) })
}

# The questions that the run asked, as the console shows them (the prompts of the answers), and whether the console shows a question text.
function global:Test-HVInAsked {
    param([string]$Text)
    return (@($global:HVConsole | Where-Object { "$_".Contains($Text) }).Count -gt 0)
}

# Takes the VMs of the nodes away, their cluster roles too (the VM of Azure Local itself stays), so that a test works with the VMs
# it makes itself and the marks are the numbers of its own list.
function global:Clear-HVInVms {
    $W = $global:HVWorld
    foreach ($fqdn in @($W.Nodes.Keys)) {
        $gone = @(Get-HVMoveList -Where $fqdn | Where-Object { $_.Name -notlike '*arcbridge*' })
        foreach ($vm in $gone) { $W.ClusterRoles.Remove("$($vm.VMId)".ToLower()) }
        Set-HVMoveList -Where $fqdn -List @(Get-HVMoveList -Where $fqdn | Where-Object { $_.Name -like '*arcbridge*' })
    }
}

# A VM on a node: -Vm are the parameters of New-HVMoveVm (State, Extra, Disks, Cards, Dir, Ip, StartAction, Status, OpStatus ...), -Role
# those of Add-HVMoveRole (Priority, Preferred, ExtraTypes, State, AntiAffinity ...); -NoRole: the VM has no cluster role.
function global:Add-HVInVm {
    param([string]$Name, [string]$Node = 'azl-n1', [hashtable]$Vm = @{}, [hashtable]$Role = @{}, [switch]$NoRole)
    $made = New-HVMoveVm -Name $Name @Vm
    $null = Add-HVMoveVm -W $global:HVWorld -Where $Node -Vm $made -NoRole
    if (-not $NoRole) { Add-HVMoveRole -W $global:HVWorld -Vm $made -Node $Node @Role }
    return $made
}

# The position of the first console line that holds a text (-1 when none does), and whether the texts come in this order on the console.
function global:Get-HVInAt {
    param([string]$Text, [int]$From = 0)
    for ($i = $From; $i -lt $global:HVConsole.Count; $i++) { if ("$($global:HVConsole[$i])".Contains($Text)) { return $i } }
    return -1
}
function global:Test-HVInOrder {
    param([string[]]$Texts)
    $at = -1
    foreach ($text in $Texts) {
        $at = Get-HVInAt -Text $text -From ($at + 1)
        if ($at -lt 0) { return $false }
    }
    return $true
}

# The places in the call log of one command (Compare-VM, Move-VM ...), in the order of the calls.
function global:Get-HVInCallAt {
    param([string]$Name)
    $at = @()
    for ($i = 0; $i -lt $global:HVCalls.Count; $i++) { if ($global:HVCalls[$i] -eq $Name) { $at += $i } }
    return $at
}

# The VM went to this server: it is registered there alone, has no cluster role, and runs or is off as before.
function global:Assert-HVInArrived {
    param([string]$Name = 'X', [string]$State = 'Running')
    (Get-HVInWhere $Name) | Should -Be 'host'
    (Get-HVInRole $Name) | Should -BeNullOrEmpty
    (Get-HVInVm $Name).State | Should -Be $State
    (Get-HVInVm $Name).IsClustered | Should -BeFalse
}

# The VM is where it was (-On, one node) with its cluster role (unless -NoRole) and its state, and the record has no entry for it
# unless -Entries says how many.
function global:Assert-HVInStays {
    param([string]$Name = 'X', [string]$On = 'azl-n1', [string]$State = '', [switch]$NoRole, [int]$Entries = 0)
    if (-not $State) { $State = "$($global:HVInStates[$Name])" }
    (Get-HVInWhere $Name) | Should -Be $On
    (Get-HVInVm $Name).State | Should -Be $State
    if (-not $NoRole) { (Get-HVInRole $Name) | Should -Not -BeNullOrEmpty }
    @(Get-HVInEntries $Name).Count | Should -Be $Entries
}

# A refusal: the run ended with the exit code, the sentence was shown (a FAIL line or the Why column of the list of VMs that cannot
# move), nothing was changed, and the VM is where it was. -Check: the sentence stopped the VM at its check, so the end table says it.
function global:Assert-HVInRefused {
    param([string]$Text, [string]$Name = 'X', [int]$Exit = 1, [switch]$Check, [switch]$NoRole, [string]$State = '')
    $global:HVInExit | Should -Be $Exit
    $listed = @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq $Name -and "$($_.Why)".Contains($Text) }).Count
    $failed = @(Get-HVInLines -Status 'FAIL' -Text $Text).Count
    ($listed + $failed) | Should -BeGreaterThan 0 -Because "the sentence '$Text' was not shown"
    if ($Check) { (Get-HVInEnd $Name).Result | Should -BeLike "not moved: *$Text*" }
    Test-HVInAsked "Take $Name out of the cluster's care?" | Should -BeFalse -Because 'a refused VM is not asked to leave the cluster'
    Test-HVInAsked "Move $Name now?" | Should -BeFalse -Because 'a refused VM is not asked to move'
    Assert-HVInNoChange
    Assert-HVInStays -Name $Name -NoRole:$NoRole -State $State
}
