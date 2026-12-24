# The stand-in for a system that step 14 has just installed (tasks 14.6 to 14.8 of chapter 2): what it answers
# over its remote management, and what the scripts of the tasks change in it. No test reaches a real server: the
# one function that runs something on a new system is replaced, and answers from the world below. Fictional names
# only. ASCII only.

# One disk of the new system. A disk without a number is a drive of the same pool that stayed in another server.
function global:New-HVNewDisk {
    param(
        $Number, [string]$Model = 'EXAMPLE SSD 1600', [string]$Bus = 'SAS', [string]$Style = 'GPT', [int]$Parts = 2,
        [string]$Pool = '', [string]$Id = '', [switch]$System, [switch]$Stale
    )
    if (-not $Id) { $Id = "ID-OF-DRIVE-$Number" }
    $one = @{ Number = $Number; Id = $Id; Model = $Model; Bus = $Bus; GB = 1490; Style = $Style; Parts = $Parts; Pool = $Pool }
    return ($one + @{ Boot = [bool]$System; System = [bool]$System; Offline = $false; ReadOnly = $false; Stale = [bool]$Stale })
}

# The world: the new system of server 1 of the plan (AZN-01, service tag ABC1231), installed on the mirror of its
# boot card, with four data drives that are still in the pool of an old cluster (two more drives of that pool stayed
# in another server of it), a USB drive and a virtual drive.
function global:Set-HVNewSystem {
    $disks = @(0..3 | ForEach-Object { New-HVNewDisk -Number $_ -Pool 'SU1_Pool' })
    $disks += @('A', 'B' | ForEach-Object { New-HVNewDisk -Number $null -Pool 'SU1_Pool' -Id "ID-ELSEWHERE-$_" })
    $disks += (New-HVNewDisk -Number 4 -Model 'DELLBOSS VD' -Bus 'SATA' -Parts 3 -System)
    $disks += (New-HVNewDisk -Number 5 -Model 'Example Flash' -Bus 'USB' -Style 'MBR' -Parts 1)
    $disks += (New-HVNewDisk -Number 6 -Model 'Virtual CD' -Bus 'Virtual' -Style 'MBR' -Parts 1)
    $verify = @{ StartModel = 'DELLBOSS VD'; StartNumber = '4'; Others = @(); Data = 4; CanPool = 4; Ready = $true; Command = 'AzureEdgeBootstrap'
        Broken = @(); Addresses = @('10.10.50.11'); Build = '26100.32230'; Edition = 'Azure Stack HCI' }
    $maker = @{ Provider = 'Example Maker'; Version = '23.0.1.5'; Date = '2026-05-01' }
    $drivers = @{ Devices = @(); Adapters = @(($maker + @{ Name = 'Example 25G Adapter' }), ($maker + @{ Name = 'Example 25G Adapter #2' }))
        Chipset = @(@{ Provider = 'INTEL'; Version = '10.1.19.4'; Date = '2025-08-01'; Count = 31 }) }
    $global:HVNew = @{ Who = @{ Name = 'AZN-01'; Tag = 'ABC1231'; Build = '10.0.26100'; Installed = '2026-12-17 12:00' }; Reaches = $true
        Drivers = $drivers; DriversFail = ''
        Settings = @{ Locked = $false; Basic = 'true'; Plain = 'true'; Peers = ''; Kind = 'NT5DS' }; ClockOff = 0
        Drives = @{ Disks = $disks; Pools = @('SU1_Pool'); Spaces = @('Infrastructure_1', 'UserStorage_1'); Cluster = ''; Service = 'Stopped'
            Start = 'Manual'; Database = $false; Domain = $false }
        PoolStays = ''; ClearFails = $null; OnClear = $null; OnDrives = @{}; PoolReadFails = ''; PoolNames = $null; SpacesFail = ''
        Verify = $verify; Old = $null; Cleared = @(); Calls = [System.Collections.Generic.List[string]]::new(); Users = @(); Asked = 0
        Arc = @{ Status = ''; Parts = @(); Agent = $false; Connected = $false; Version = '' }
        ArcEnds = @{ Status = 'Succeeded'; Connected = $true; Version = '1.64' }
        ArcLooks = 0; ArcAfter = 2; ArcSent = @(); ArcDrops = $false; ArcBreaks = $false
        Listed = ''; ListedAfter = 'Connected'; SignedIn = 'helper@partner.example'
        ArcSays = @('Waiting for bootstrap to complete... Current Status: InProgress', 'the last line of the command'); ArcParts = @(); ArcReadFails = 0
        ArcUpdate = ''; ArcRuns = 0; ArcBuild = '26100.32230'; ArcNewBuild = '26100.34034'
        SignIns = 0; ClearHitsSystem = $false; ShownAt = @() }
}

# What the new system answers when its drives are read; what the test says happens before that read happens first.
function global:Get-HVNewDrivesAnswer {
    param([string]$Text)
    $w = $global:HVNew
    $w.Calls.Add('drives')
    $at = $w.OnDrives[@($w.Calls | Where-Object { $_ -eq 'drives' }).Count]
    if ($at) { $null = & $at }
    return (Invoke-HVNewStore -Text $Text)
}

# What the new system does with the script of one task, and what it answers. The answer of the registration is not
# held in parentheses: its lines go out one by one, as a command writes them.
function global:Get-HVNewAnswer {
    param($Server, [string]$Text, [object[]]$Arguments)
    $w = $global:HVNew
    $w.Users += "$($Server.Credential.UserName)@$($Server.Address)"
    if (-not $w.Reaches) { throw 'Connecting to remote server failed: WinRM cannot complete the operation.' }
    if ($Text -eq "$script:NewSystemWho") { $w.Calls.Add('who'); return $w.Who }
    if ($Text -eq "$script:NewSettingsRead") { return ($w.Settings + @{ Clock = [DateTime]::UtcNow.AddSeconds($w.ClockOff).ToString('o') }) }
    if ($Text -eq "$script:NewDrivesRead") { return (Get-HVNewDrivesAnswer -Text $Text) }
    if ($Text -eq "$script:NewVerifyRead") { $w.Calls.Add('verify'); return $w.Verify }
    if ($Text -eq "$script:NewDriversRead") {
        $w.Calls.Add('drivers')
        if ($w.DriversFail) { throw "$($w.DriversFail)" }
        return $w.Drivers
    }
    if ($Text -eq "$script:NewSettingsApply") {
        $w.Calls.Add('settings')
        $w.Settings = @{ Locked = $true; Basic = 'false'; Plain = 'false'; Kind = 'NTP'; Peers = (@($Arguments[0] | ForEach-Object { "$_,0x8" }) -join ' ') }
        return
    }
    if ($Text -in "$script:NewArcRead", "$script:NewArcRegister", "$script:NewArcBuildRead") { Get-HVNewArcAnswer -Text $Text -Arguments $Arguments; return }
    if ($Text -ne "$script:NewDrivesClear") { throw 'test guard: a script that the stand-in does not know was sent to the new system' }
    $w.Calls.Add('clear')
    if ($w.OnClear) { $null = & $w.OnClear }
    Invoke-HVNewStore -Text $Text -Arguments $Arguments
}

# How the registration ends, at the look that the test names: as the test says it ends (ArcEnds). With ArcUpdate the
# first run of the command installs Microsoft's update of the system first: 'stops' ends that run there, with the
# registration not begun and no agent of Azure Arc (only a second run registers); 'goes-on' registers in that same
# run; 'no-build' stops there too, but no restart brought the update up (the build stays).
function global:Get-HVNewArcEnd {
    $w = $global:HVNew
    if ($w.ArcUpdate -in 'stops', 'no-build' -and $w.ArcRuns -eq 1) {
        $done = @('update Succeeded', 'update Install Succeeded', 'ArcConfiguration NotStarted', 'ArcRegistration NotStarted')
        return @{ Status = 'Succeeded'; Parts = $done; Agent = $false; Connected = $false; Version = '' }
    }
    $parts = @()
    if ($w.ArcUpdate) { $parts = @('update Succeeded', 'ArcRegistration Succeeded') }
    return @{ Status = $w.ArcEnds.Status; Parts = $parts; Agent = $true; Connected = [bool]$w.ArcEnds.Connected; Version = "$($w.ArcEnds.Version)" }
}

# A run of the command in a world with Microsoft's update (ArcUpdate). The first run installs the update, and the
# restart for it brings a new build up, except in 'no-build'. A later run is the run after r: one look on the server
# times out, the next still reads the state that the first run left (Microsoft says Succeeded of its update, the
# registration not begun, no agent), and the registration then ends.
function global:Set-HVNewArcRun {
    $w = $global:HVNew
    if (-not $w.ArcUpdate) { return }
    if ($w.ArcRuns -eq 1 -and $w.ArcUpdate -ne 'no-build') { $w.ArcBuild = $w.ArcNewBuild }
    if ($w.ArcRuns -lt 2) { return }
    $w.ArcLooks = 0
    $w.ArcAfter = 2
    $w.ArcReadFails = 1
    $w.Arc = @{ Status = 'Succeeded'; Parts = @('update Succeeded', 'ArcRegistration NotStarted'); Agent = $false; Connected = $false; Version = '' }
}

# What the new system answers of its registration with Azure Arc. The command is kept without the sign-in that
# it carries, and writes the lines of the world (ArcSays) one after another; the registration reports the parts of
# the world (ArcParts) while it runs, and ends, as the test says it ends, at the look that the test names.
function global:Get-HVNewArcAnswer {
    param([string]$Text, [object[]]$Arguments)
    $w = $global:HVNew
    if ($Text -eq "$script:NewArcRegister") {
        $w.Calls.Add('register')
        $w.ArcRuns++
        $w.ArcSent = @($Arguments[0..3])
        $w.ArcToken = [System.Net.NetworkCredential]::new('', [System.Security.SecureString]$Arguments[4]).Password
        $w.Arc.Status = 'InProgress'
        $w.Arc.Parts = @($w.ArcParts)
        Set-HVNewArcRun
        if ($w.ArcDrops) { throw 'The I/O operation has been aborted because of either a thread exit or an application request.' }
        # one line after the other, as a command writes them: the count of the console lines at each says what was shown before it
        foreach ($line in @($w.ArcSays)) { $w.ShownAt += $global:HVLines.Count; $line }
        if ($w.ArcBreaks) { throw 'The I/O operation has been aborted because of either a thread exit or an application request.' }
        return
    }
    if ($Text -eq "$script:NewArcBuildRead") { return "$($w.ArcBuild)" }
    if ($w.ArcReadFails -gt 0) { $w.ArcReadFails--; throw 'The WinRM client cannot complete the operation within the time specified.' }
    $w.ArcLooks++
    if ($w.Calls -contains 'register' -and $w.ArcLooks -ge $w.ArcAfter) {
        $w.Arc = Get-HVNewArcEnd
        if ($w.Arc.Connected) { $w.Listed = $w.ListedAfter }
    }
    $w.Arc.Build = "$($w.ArcBuild)"
    return $w.Arc
}

# Microsoft's command of the registration, as it stands on a new system: here only to be replaced by a test.
function global:Invoke-AzStackHciArcInitialization {
    [CmdletBinding()] param($TenantId, $SubscriptionID, $ResourceGroup, $Region, $Cloud, $ArmAccessToken)
}

# The mocks: the new system answers from the world, its password is typed by the test, and the old cluster of a
# paused node is what the test says it is. -OldRead: the wizard's own read of that cluster runs, and the test stands in
# for its nodes.
function global:Install-HVNewSystemMocks {
    param([switch]$OldRead)
    Mock Invoke-ChapterTwoOnNewServer { Get-HVNewAnswer -Server $Server -Text "$Script" -Arguments $Arguments }
    Mock Read-GuestSecret { $global:HVNew.Asked++; ConvertTo-SecureString -String 'Pass-word-of-the-test-1' -AsPlainText -Force }
    if (-not $OldRead) { Mock Get-NewDrivesOldCluster { $global:HVNew.Old } }
    Mock Test-InstallAnswers { [bool]$global:HVNew.Reaches }
    Install-HVNewArcMocks
}

# The record of step 11: this wizard holds the node paused in its cluster; with -Found somebody else had paused it.
function global:Set-HVNewPaused {
    param([string]$Node = 'OLD-N1', [string]$Cluster = 'AZL-OLD', [switch]$Found)
    Save-ChapterTwoDrainRecord -Record @{ Cluster = $Cluster; Node = $Node; RecordedAt = '2026-12-20T09:00:00Z'; PausedAt = '2026-12-20T09:05:00Z'
        ResumedAt = ''; InPlacement = $false; Vms = @(); Roles = @(); Found = [bool]$Found }
}

# The mocks of Azure for the registration: the account of this window, its sign-in, its token, and what Azure
# lists of the machine.
function global:Install-HVNewArcMocks {
    Mock Get-ChapterTwoAzureAccount { "$($global:HVNew.SignedIn)" }
    Mock Connect-ChapterTwoAzure { $global:HVNew.SignIns++; $global:HVNew.SignedIn = 'helper@partner.example'; $global:HVNew.SignedIn }
    Mock Get-AzAccessToken { @{ Token = (ConvertTo-SecureString -String 'sign-in-of-the-test' -AsPlainText -Force) } }
    Mock Test-ChapterTwoAzureThere { [bool]"$($global:HVNew.Listed)" }
    Mock Get-ChapterTwoAzureJson { [pscustomobject]@{ properties = [pscustomobject]@{ status = "$($global:HVNew.Listed)" } } }
}
