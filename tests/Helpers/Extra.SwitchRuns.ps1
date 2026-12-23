# The runs of task 13.7 in the tests: the plan with two servers and storage through switches, what the ports of the
# server hear from the two switches of Helpers/Extra.SwitchPorts.ps1, the mocks, one run of step 13, and what was
# typed to a switch. Fictional names only. ASCII only.

# The plan: two servers start the cluster, storage through switches, VLAN 713 and VLAN 714.
function global:Set-HVSwitchPlan {
    Set-HVPlanFile
    $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
    $text = [System.IO.File]::ReadAllText($path) -replace '"serversAtStart":\s*1', '"serversAtStart": 2'
    $text = $text -replace '"prefixLength":\s*24', '"prefixLength": 24, "storageThroughSwitches": true, "storageVlans": [713, 714]'
    [System.IO.File]::WriteAllText($path, $text)
}

# What a storage port of the server hears by LLDP from its switch port, from the world as it is now: the frame size
# (1532 until one is set), the VLANs that the port allows (a range is not named), priority flow control and the shares
# once the port has its policies, and what the switch says it is.
function global:Get-HVSwitchHeard {
    param([string]$Name, [string]$Port)
    $unit = $global:HVSwitches.Units[$Name]
    $lines = @($unit.Ports[$Port])
    $mtu = [int](@($lines | Where-Object { $_ -like 'mtu *' } | ForEach-Object { ($_ -split ' ')[1] }) + @(1532))[0]
    $trunk = @($lines | Where-Object { $_ -like 'switchport trunk allowed vlan *' })
    $allowed = @($trunk | ForEach-Object { ($_ -split '\s+')[-1] -split ',' } | Where-Object { $_ -notlike '*-*' } | ForEach-Object { [int]$_ })
    $about = ($unit.Says -replace "`n", ' ') -replace 'OS Version', 'Version'
    $heard = @{ Name = $unit.Name; Port = $Port; FrameSize = $mtu; Vlan = 1; Vlans = $allowed; About = $about; Chassis = @(2, 0, 0, 0, 10, $unit.Last) }
    if ($lines -contains 'priority-flow-control mode on' -and $lines -contains 'service-policy input type network-qos pfc') { $heard.PfcBits = 8 }
    if ($lines -contains 'service-policy output type queuing ets') { $heard.Shares = @(10, 10, 10, 50, 10, 5, 4, 1) }
    return (New-HVHeardSwitch @heard)
}

# The ports of the server as the world has them now: NIC1 hears tor-a and NIC2 hears tor-b on their storage ports, or
# what More says for them and for further ports; and one 1 Gb port hears a switch that is no part of the task. From its
# second read on, a port named in Moved hears another port of its switch.
function global:Sync-HVSwitchCables {
    param([string]$Server)
    $w = $global:HVSwitches
    $w.Reads++
    $where = [ordered]@{ NIC1 = @('tor-a', 'ethernet1/1/5'); NIC2 = @('tor-b', 'ethernet1/1/3') }
    foreach ($nic in @($w.More.Keys)) { $where[$nic] = $w.More[$nic] }
    $ports = @()
    foreach ($nic in $where.Keys) {
        $parts = Get-HVSwitchHeard -Name $where[$nic][0] -Port $where[$nic][1]
        if ($w.Moved -eq $nic -and $w.Reads -gt 1) { $parts = New-HVHeardSwitch -Name $where[$nic][0] -Port 'ethernet1/1/40' -Chassis 2, 0, 0, 0, 10, 1 }
        $ports += New-HVCablePort -Name $nic -Parts $parts
    }
    if (-not $w.More.Contains('SLOT 1 Port 1')) { $ports += New-HVCablePort -Name 'SLOT 1 Port 1' -Speed '1 Gbps' -Parts (New-HVHeardSwitch -Port 'port7') }
    $global:HVCables[$Server].Ports = $ports
}

# The mocks: the connection answers from the world, the OpenSSH client counts as there, nobody has to press Enter after a
# sign-in that failed, and every read of LLDP gives what the ports hear from the world as it is at that moment.
function global:Install-HVSwitchMocks {
    Mock Get-ChapterTwoSwitchClient { 'C:\Windows\System32\OpenSSH\ssh.exe' }
    Mock Wait-SwitchEnter { }
    Mock Open-ChapterTwoSwitchWire { Open-HVSwitchWire -Address $Address }
    Mock Write-ChapterTwoSwitchWire { Write-HVSwitchWire -Wire $Wire -Text $Text }
    Mock Read-ChapterTwoSwitchWire { Read-HVSwitchWire -Wire $Wire }
    Mock Close-ChapterTwoSwitchWire { $Wire.Ended = $true; [int]$Wire.Exit }
    Mock Get-ChapterTwoPortNeighbours { $global:HVCables.Asked.Add("$Server"); Sync-HVSwitchCables -Server $Server; return $global:HVCables[$Server] }
}

# The world of the tests of task 13.7, afresh: the servers, their cables, the two switches, and the plan.
function global:Reset-HVSwitchWorld {
    Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
    Set-HVServers; Install-HVServerMocks; Set-HVCables; Install-HVCablesMocks
    Set-HVSwitches; Install-HVSwitchMocks
    Mock Read-GuestSecret { throw 'test guard: the wizard asked for a password itself' }
    Set-HVSwitchPlan
}

# Step 13 for the second server, after the first was named: its tasks 13.1, 13.5 and 13.7. $More: what is answered in
# task 13.7 after its yes, the two ports, and the address and the account of each switch.
function global:Invoke-HVSwitchRun {
    param([string[]]$More = @(), [string]$SecondAddress = '10.10.50.252')
    $null = Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers @('1', 'OLD-N1')
    $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVPrompts.Clear(); $global:HVSwitches.Reads = 0
    $answers = @('2', 'OLD-N2', 'y', 'y', '1', '1', '10.10.50.251', '', $SecondAddress, '') + $More
    return (Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.5', '13.7' -Answers $answers)
}

# The rows of task 13.7 for the port of NIC1, from one read of tor-a as the world has it now.
function global:Read-HVSwitchRows {
    $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
    $switch = @{ Name = 'tor-a'; Key = 'k' }
    Set-SwitchRead -Switch $switch -Read (Read-SwitchNow -Talk $talk -Ports 'ethernet1/1/5')
    $null = Close-SwitchTalk -Talk $talk
    $target = @{ Port = 'NIC1'; Speed = '25 Gbps'; Index = 0; Key = 'k'; SwitchPort = 'ethernet1/1/5' }
    return @(Get-SwitchReadRows -File (Read-ChapterTwoParameters) -Targets @($target) -Switches @{ k = $switch })
}

# The results of rows, in their order, as one text.
function global:Get-HVSwitchResults { param([object[]]$Rows) return (@($Rows | ForEach-Object { "$($_.Result)" }) -join ',') }

# Everything that the run wrote and asked, as one text.
function global:Get-HVSwitchText { return (((@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join ' ') -replace '\s+', ' ') }

# The lines typed to one switch in its configuration, without the "end" that leaves it. $At: with the place of each.
function global:Get-HVSwitchSent {
    param([string]$Name, [switch]$At)
    foreach ($typed in @($global:HVSwitches.Typed)) {
        if ($typed -notmatch "\A$Name\(([^)]*)\)# (.*)\z" -or $Matches[2] -eq 'end') { continue }
        @($Matches[2], "$($Matches[1]): $($Matches[2])")[[int][bool]$At]
    }
}

# The lines typed to any switch that are no show command and no "exit" outside a configuration.
function global:Get-HVSwitchNotShown {
    return @($global:HVSwitches.Typed | Where-Object { $_ -notmatch '\Ator-[ab]# (show \S.* \| no-more|exit)\z' })
}

# A file that task 13.7 wrote next to the script, by the start of its name: its text, or '' when there is none.
function global:Get-HVSwitchFile {
    param([string]$Like)
    $file = @(Get-ChildItem -LiteralPath (Get-HVFolder) -Filter "HyperV-Node.switch-$Like")
    if ($file.Count -ne 1) { return "$($file.Count) files" }
    return [System.IO.File]::ReadAllText($file[0].FullName)
}
