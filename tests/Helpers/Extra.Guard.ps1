# The stand-in for what the guard of the servers (AzureLocalCluster/Guard) asks outside this server, and the world of its own
# tests: an old cluster of three nodes, the new cluster, and what each of their servers answers. No test asks a real directory
# or reaches a real server. Fictional names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8 in Chapter2.DryRun.Tests.ps1), which names every command with a changing verb that a part
# of chapter 2 may call. Own: the wizard's own function that opens the directory for a read, and the one that puts the image of an
# install into the notes in memory. May: the list of step 17 is written by one function, and by these two parts alone.
$global:HVGuardOwn = @('New-DirectoryRootEntry', 'Set-InstallImageKept')
$global:HVGuardMay = @{ 'Guard/Guard.ps1' = @('Set-GuardRelease'); 'Guard/Old.ps1' = @('Set-GuardRelease'); 'Guard/Lists.ps1' = @('Add-Member') }

# What every test of steps 13 and 14 needs: a directory that answers and holds no account of the new cluster. The new cluster is
# not formed then, and the guard goes on to the old one.
function global:Install-HVGuardMocks {
    Mock Get-GuardAccounts { @{ Name = 'DC01$'; Group = '516' } }
}

# The nodes of the old cluster AZL-OLD with their service tags, for a test in which the guard reads them: @{ name = tag }.
function global:Install-HVOldNodeMocks {
    param([System.Collections.IDictionary]$Tags)
    $global:HVOldTags = $Tags
    Mock Get-ChapterTwoClusterBase {
        @{ Name = 'AZL-OLD'; Nodes = @($global:HVOldTags.Keys | Sort-Object | ForEach-Object { @{ Name = $_; State = 'Up'; Serial = $global:HVOldTags[$_] } }) }
    }
}

# The world of the guard's own tests. The old cluster AZL-OLD has the nodes OLD-N1 to OLD-N3, which are the servers 1 to 3 of the plan
# (service tags ABC1231 to ABC1233). Step 11 emptied and paused OLD-N1, which is AZN-01 now, the first node of the new cluster
# AZL-NEW. Nodes: what a node says of itself under that name, @{ Cluster; Tag; On }; one that is off stays in the list of its
# cluster. There: the directory holds an account of the new cluster. Directory and Silent: the words with which the directory
# and Azure fail. Azure: what Azure holds as the deployment, $null when this window is not signed in. Asks: how often the guard
# asked the directory, which it does once for each question of a task while the new cluster is not formed; OnAsk: what happens
# right before such a question, by its number.
function global:Set-HVGuard {
    $nodes = [ordered]@{ 'OLD-N1' = @{ Cluster = 'AZL-OLD'; Tag = 'ABC1231'; On = $false }; 'OLD-N2' = @{ Cluster = 'AZL-OLD'; Tag = 'ABC1232'; On = $true }
        'OLD-N3' = @{ Cluster = 'AZL-OLD'; Tag = 'ABC1233'; On = $true }; 'AZN-01' = @{ Cluster = 'AZL-NEW'; Tag = 'ABC1231'; On = $true } }
    $global:HVGuard = @{ Nodes = $nodes; There = $true; Directory = ''; Azure = $null; Silent = ''; Seen = @(); Asks = 0; OnAsk = @{} }
    Set-HVPlanFile -Servers 3
    Set-HVServers
    $global:HVServers['OLD-N3'] = New-HVServer -Number 3
    foreach ($n in 2, 3) { $global:HVServers["OLD-N$n"].Facts.Cluster = 'Running'; $global:HVServers["OLD-N$n"].Facts.Node = 'Up' }
    Set-HVNewPaused
}

# The world before the new cluster is formed: step 11 has paused OLD-N1, and nothing else has happened yet.
function global:Set-HVGuardEarly {
    $global:HVGuard.There = $false
    $global:HVGuard.Nodes.Remove('AZN-01')
    $global:HVGuard.Nodes['OLD-N1'].On = $true
    $global:HVServers['OLD-N1'].Facts.Cluster = 'Running'
    $global:HVServers['OLD-N1'].Facts.Node = 'Paused'
}

# Steps 13 and 14 are chosen for server $Number of the plan: its iDRAC, its power, and the system that an install puts on it.
function global:Set-HVGuardServer {
    param([int]$Number, [switch]$Off)
    Set-HVIdrac -Number $Number
    Set-HVInstall
    Set-HVNewSystem
    $global:HVInstall.SignHost = "AZN-0$Number"
    $global:HVNew.Who.Name = "AZN-0$Number"
    $global:HVNew.Who.Tag = "ABC123$Number"
    if (-not $Off) { return }
    $global:HVIdrac.Power = 'Off'
    foreach ($name in "OLD-N$Number", "AZN-0$Number") { if ($global:HVGuard.Nodes.Contains($name)) { $global:HVGuard.Nodes[$name].On = $false } }
}

# The list as step 17 writes it: the old cluster, its nodes, and the state of each release, @{ service tag = state }. $Hours: how
# long ago the released servers were last read without a VM.
function global:Set-HVRelease {
    param([System.Collections.IDictionary]$States, [double]$Hours = 1)
    $list = [ordered]@{}
    $at = [DateTime]::UtcNow.AddHours(-$Hours).ToString('yyyy-MM-ddTHH:mm:ssZ')
    foreach ($tag in @($States.Keys | Sort-Object)) { $list[$tag] = [ordered]@{ name = "OLD-N$($tag[-1])"; state = $States[$tag]; readAt = $at } }
    $nodes = @(1..3 | ForEach-Object { [ordered]@{ name = "OLD-N$_"; tag = "ABC123$_" } })
    $sections = [ordered]@{ cluster = [ordered]@{ name = 'AZL-OLD' }; nodes = $nodes; released = $list }
    Save-ChapterTwoFile -Path (Get-GuardFilePath -Kind 'takedown') -What 'the list of the test' -Note 'written by a test' -Sections $sections
}

# The record as step 16 writes it: the server with that service tag, and how far its join is (shown, started, done).
function global:Set-HVJoinNote {
    param([string]$Tag, [string]$State)
    $joins = [ordered]@{ $Tag = [ordered]@{ name = "AZN-0$($Tag[-1])"; cluster = 'AZL-NEW'; state = $State } }
    $sections = [ordered]@{ joins = $joins }
    Save-ChapterTwoFile -Path (Get-GuardFilePath -Kind 'join') -What 'the record of the test' -Note 'written by a test' -Sections $sections
}

# The mocks of that world, after those of steps 13 and 14. The old system of the server whose iDRAC is asked answers only while
# the server is on and no install has begun on it.
function global:Install-HVGuardWorld {
    Mock Get-GuardAccounts {
        $global:HVGuard.Asks++
        $now = $global:HVGuard.OnAsk[$global:HVGuard.Asks]
        if ($now) { $null = & $now }
        if ($global:HVGuard.Directory) { throw "$($global:HVGuard.Directory)" }
        @{ Name = 'DC01$'; Group = '516' }
        if ($global:HVGuard.There) { @{ Name = "$Cluster`$"; Group = '515' } }
    }
    Mock Test-ChapterTwoAzureWindow { [bool]($global:HVGuard.Azure -or $global:HVGuard.Silent) }
    Mock Get-FormSettings { if ($global:HVGuard.Silent) { throw "$($global:HVGuard.Silent)" }; $global:HVGuard.Azure }
    Mock Get-ChapterTwoClusterOf { $one = $global:HVGuard.Nodes[$Server]; if ($one.On) { $one.Cluster } else { '' } }
    Mock Get-ChapterTwoClusterBase {
        $all = $global:HVGuard.Nodes
        $state = @{ $true = 'Up'; $false = 'Down' }
        $names = @($all.Keys | Where-Object { $all[$_].Cluster -eq $all[$Node].Cluster })
        @{ Name = $all[$Node].Cluster; Nodes = @($names | ForEach-Object { @{ Name = $_; State = $state[$all[$_].On]; Serial = $all[$_].Tag } }) }
    }
    Mock Get-ChapterTwoClusterNames { @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' } }
    Mock Get-ChapterTwoClusterNodeGuesses { @('OLD-N1', 'OLD-N2', 'OLD-N3') }
    Mock Get-ChapterTwoServerFacts {
        $global:HVServerReads.Add("facts $Server")
        $here = $global:HVServers[$Server].Facts
        $gone = $here -and $here.Tag -eq $global:HVIdrac.Tag -and ($global:HVIdrac.Power -ne 'On' -or $global:HVInstall.Minute -gt 0)
        if (-not $here -or $gone) { throw "Connecting to remote server $Server failed: WinRM cannot complete the operation." }
        return $here
    }
}
