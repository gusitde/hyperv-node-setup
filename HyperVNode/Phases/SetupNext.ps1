# Step 1, the section NEXT: what is really left after this pass, read from the server and from the
# notes of the steps. Each line names what the wizard itself does for it, by its entry of the first
# page; nothing here is a command to type, and nothing is named that is done already.

# The entry of the wizard that clears a FAIL of the readiness list, in words.
function Get-ReadinessFixText {
    param($Row, $Cfg, $State)
    $check = "$($Row.Check)"
    if ($check -like 'All files on *') { return 'choose step 1 again: its task 1.8 moves the files of the test VM to the data volume' }
    if ($check -eq 'No ISO attached' -and $State.GuestDue) { return 'choose step 1 again: its task 1.9 installs the system and takes the ISO out' }
    if ($check -eq 'No ISO attached') { return 'choose "Prepare the test VM for a move" on the first page: the ISO leaves the VM' }
    if ($check -eq 'Sign-in' -or $check -like 'Node *') { return 'step 2 links this host with the cluster and checks its nodes' }
    return 'its line in the list READY TO MOVE? says what it needs'
}

# The lines about the test VM: its system, and every FAIL of the readiness list with what clears it.
function Get-SetupNextVM {
    param($Cfg, $State)
    $lines = @()
    $facts = $State.Guest
    if ($facts -and $facts.Name) {
        $lines += "The test VM runs $($facts.System) as $($facts.Name), address $(@(Get-GuestRealAddresses -Facts $facts) -join ', ')."
    }
    elseif ($State.GuestDue) { $lines += "The test VM $($Cfg.VMName) has no operating system yet: choose step 1 again and say yes to its task 1.9." }
    foreach ($row in @($State.Ready | Where-Object { $_.Result -eq 'FAIL' })) {
        $lines += "Check $($row.No) ($($row.Check)) fails: $(Get-ReadinessFixText -Row $row -Cfg $Cfg -State $State)."
    }
    return $lines
}

# The lines about the steps: a scan and a report that count with the old place for the VMs, then
# the first step that is not done.
function Get-SetupNextPhases {
    param($State)
    $lines = @()
    $notes = Read-PhaseState
    $stale = @(3, 4 | Where-Object { $notes["$_"] })
    if ($State.StorageMade -and $stale.Count -gt 0) {
        $lines += 'The place for the VMs is new: the scan and the report of before count with the old one. Choose step 3, then step 4, again.'
    }
    $open = @(2..4 | Where-Object { -not $notes["$_"] -or [int]$notes["$_"].code -ne 0 }) | Select-Object -First 1
    if ($open) {
        $title = "$(@($script:Phases | Where-Object { $_.Number -eq $open })[0].Title)"
        $lines += "Next: step $open - $title (number $open on the first page)."
    }
    else { $lines += 'The steps 1 to 4 are done. Step 5 moves VMs between the cluster and this server: its number (5) is typed on the first page.' }
    return $lines
}

# Prints the section.
function Write-NextSteps {
    param($Cfg, $State)
    Write-Section 'NEXT'
    foreach ($line in @(Get-SetupNextVM -Cfg $Cfg -State $State) + @(Get-SetupNextPhases -State $State)) { Write-Line 'INFO' $line }
}
