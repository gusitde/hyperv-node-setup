# The stand-in world of the catch-up (letter C of the first page): a cluster that was built without this wizard. The plan says the
# cluster AZL-NEW with the servers AZN-01 to AZN-03. Step 11 took AZL-N2 (service tag ABC1231) out of the old cluster AZL-OLD, and then
# somebody built the cluster AZL-REAL on it by hand, with the name REAL-01 and another address. AZL-N1 still runs two VMs, and one more
# waits on this server. The old cluster is that of step 16 (Extra.Across.ps1), the new one that of task 18.1 (Extra.AddNode.ps1).
# Fictional names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8 in Chapter2.DryRun.Tests.ps1): the wizard's own functions of the catch-up that carry a changing
# verb and change nothing on a server themselves.
$global:HVAcrossOwn = @($global:HVAcrossOwn) + @('Invoke-CatchUp')

# The world afresh. Old: the service tag of each server of the old cluster. Roles: its cluster roles; one of a VM knows the VM by its Id, or
# by its name when a test gives no Id; RolesFail: they cannot be read. More: what the new cluster says on top of task 18.1. Address: the
# management address of a server of the new cluster. Memory: the free memory of a server, in GB.
function global:Set-HVCatchUp {
    Set-HVAcross
    Set-HVJoin
    $global:HVCatchUp = @{ Old = [ordered]@{ 'AZL-N1' = 'ABC1232'; 'AZL-N2' = 'ABC1231' }; Roles = @(); Address = @{ 'REAL-01' = '10.10.50.81' }
        More = @{ Witness = ''; Address = '10.10.50.90'; TimeType = 'AllSync'; TimeList = 'time.example,0x8 dc-01.corp.example,0x8' }; MoreFails = ''
        OldFails = ''; RolesFail = ''; Memory = 64; MemoryFails = ''; Reads = [System.Collections.Generic.List[string]]::new() }
    Set-HVCatchUpOld
    Set-HVCatchUpNew
    Set-HVPlanFile -Servers 3
    Set-HVNewPaused -Node 'AZL-N2' -Cluster 'AZL-OLD'
    Set-HVCatchUpMoves
}

# The old cluster and this server: AZL-N2 is down, the VMs are on AZL-N1, and this server has a VM that step 5 brought, one of its own,
# and the test VM of step 1.
function global:Set-HVCatchUpOld {
    $global:HVAcross.Clusters.Remove('AZL-NEW')
    $global:HVAcross.Clusters['AZL-OLD'].Nodes[1].State = 'Down'
    foreach ($row in $global:HVAcross.Rows) { $row.computer = 'AZL-N1' }
    $here = @((New-HVAcrossRow -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333' -On 'HV-NODE-01' -UsedGB 40 -Clustered $false),
        (New-HVAcrossRow -Name 'LOCAL-VM-1' -Id '44444444-4444-4444-8444-444444444444' -On 'HV-NODE-01' -UsedGB 10 -Clustered $false),
        (New-HVAcrossRow -Name 'VM01' -Id '55555555-5555-4555-8555-555555555555' -On 'HV-NODE-01' -UsedGB 5 -Clustered $false))
    $global:HVAcross.Rows = @($global:HVAcross.Rows) + $here
}

# The new cluster as its server answers: one server, one network for management and the VMs, no storage network yet.
function global:Set-HVCatchUpNew {
    $global:HVJoin.Known = @(@{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' },
        @{ Name = 'AZL-REAL'; Place = 'OU=AZL-REAL,OU=Clusters,DC=corp,DC=example' })
    $global:HVJoin.Guesses = @('AZL-N1', 'REAL-01')
    $global:HVJoin.Of = @{ 'AZL-N1' = 'AZL-OLD'; 'REAL-01' = 'AZL-REAL' }
    $global:HVJoin.Base = @{ Name = 'AZL-REAL'; Domain = 'corp.example'; Witness = @{ Kind = ''; State = '' }; Windows = 'Azure Stack HCI 24H2'
        Build = '26100.1000'; Nodes = @(@{ Name = 'REAL-01'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1231' }) }
    $global:HVJoin.System = @{ Version = '12.2611.1004.13'; Switchless = '' }
    $global:HVJoin.Azure.ResourceGroup = 'rg-azl-real'
    $global:HVJoin.Azure.Tenant = 'aaaaaaaa-0000-0000-0000-000000000001'
    $global:HVJoin.Network.Intents = @($global:HVJoin.Network.Intents[0])
}

# The record of step 5: APP-VM-03 came from the server that was taken out.
function global:Set-HVCatchUpMoves {
    param([object[]]$More = @())
    $one = New-HVCatchUpMove -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333'
    $null = Set-HVMoveProof -NoProof -Moves (@($one) + @($More))
}

# One entry of that record, as step 5 writes it for a VM that came to this server.
function global:New-HVCatchUpMove {
    param([string]$Name, [string]$Id, [string]$From = 'AZL-N2', [string]$Way = 'to this server', [string]$Result = 'moved', [bool]$Test = $false)
    $to = 'HV-NODE-01'
    if ($Way -ne 'to this server') { $to = $From; $From = 'HV-NODE-01' }
    $role = [ordered]@{ name = $Name; priority = 3000; preferred = @('AZL-N1', 'AZL-N2'); antiAffinity = @('web'); failoverThreshold = '1'
        failoverPeriod = '6'; autoFailback = 'Prevent' }
    return [ordered]@{ at = '2026-12-20 10:30'; vm = $Name; id = $Id; way = $Way; from = $From; to = $to; folder = "V:\VMs\$Name"
        fromFolder = "C:\ClusterStorage\UserStorage_1\$Name"; state = 'Running'; startAction = 'StartIfRunning'; live = ''; group = $role; cards = @()
        result = $Result; note = ''; seconds = 60; net = ''; care = ''; careWhy = ''; clustered = $null; test = $Test }
}

# The mocks: the two clusters, their servers and this one answer from the world. A computer that is in no cluster cannot be reached.
function global:Install-HVCatchUpMocks {
    Install-HVAcrossReads
    Install-HVAcrossFind
    Install-HVAcrossPlace
    Install-HVAcrossChanges
    Install-HVJoinMocks
    Install-HVCatchUpReads
}

function global:Install-HVCatchUpReads {
    Mock Get-ChapterTwoClusterBase {
        $global:HVCatchUp.Reads.Add("Base $Node")
        $of = "$($global:HVJoin.Of[$Node])"
        if ($of -eq "$($global:HVJoin.Base.Name)") { return $global:HVJoin.Base }
        if ($of -ne 'AZL-OLD' -or $global:HVCatchUp.OldFails) { throw "Connecting to remote server $Node failed: WinRM cannot complete the operation." }
        $states = @{}
        foreach ($one in @($global:HVAcross.Clusters['AZL-OLD'].Nodes)) { $states["$($one.Name)"] = "$($one.State)" }
        $list = @($global:HVCatchUp.Old.Keys | ForEach-Object { @{ Name = $_; State = $states[$_]; Model = 'Server R1'; Serial = $global:HVCatchUp.Old[$_] } })
        $none = @{ Kind = ''; State = '' }
        return @{ Name = 'AZL-OLD'; Domain = 'corp.example'; Nodes = $list; Witness = $none; Windows = 'Azure Stack HCI'; Build = '25398.1' }
    }
    Mock Get-ChapterTwoClusterNetwork {
        $facts = @{} + (Get-HVJoinPart -Part 'Network' -Node $Node)
        $facts.Address = "$($global:HVCatchUp.Address[$Node])"
        return $facts
    }
    Install-HVCatchUpRoles
    Mock Get-CatchUpMore { if ($global:HVCatchUp.MoreFails) { throw "$($global:HVCatchUp.MoreFails)" }; $global:HVCatchUp.More }
    Mock Get-NodeFreeMemoryGB {
        if ($global:HVCatchUp.MemoryFails) { return @{ GB = $null; Why = "$($global:HVCatchUp.MemoryFails)" } }
        @{ GB = $global:HVCatchUp.Memory; Why = '' }
    }
}

# The roles of the VMs in the old cluster. A role without an Id in the world knows the VM of its name, or one that nobody shows.
function global:Install-HVCatchUpRoles {
    Mock Get-CatchUpRoleVms {
        if ($global:HVCatchUp.RolesFail) { throw "$($global:HVCatchUp.RolesFail)" }
        foreach ($role in @($global:HVCatchUp.Roles | Where-Object { $_ -and "$($_.Kind)" -eq 'VirtualMachine' })) {
            $of = @($global:HVAcross.Rows | Where-Object { "$($_.name)" -eq "$($role.Name)" -and "$($_.computer)" -like 'AZL-*' })[0]
            $id = @("$($role.Id)", "$($of.id)", "$([guid]::NewGuid())" | Where-Object { $_ })[0]
            @{ Role = "$($role.Name)"; State = "$($role.State)"; Owner = "$($role.Owner)"; Id = $id }
        }
    }
}

# One run of the catch-up with the answers of the person: the number of the new cluster, Enter for the old one that is proposed, and the
# yes. The cluster of the settings is one that a person typed, not one of the command line, unless -Given. Returns its exit code.
function global:Invoke-HVCatchUp {
    param([string[]]$Answers = @('1', '', 'y'), [hashtable]$Settings = @{ ClusterName = 'AZL-OLD' }, [switch]$Given)
    $global:HVAnswers.Clear(); $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVPrompts.Clear()
    Set-HVAnswers $Answers
    $cfg = New-HVCfg -Extra $Settings
    if (-not $Given) { $cfg | Add-Member -NotePropertyName FromSaved -NotePropertyValue @('ClusterName') -Force }
    return [int]@(Invoke-CatchUp -Cfg $cfg)[-1]
}

# What the run said: its lines as one text, and its console as one text with single spaces.
function global:Get-HVCatchUpText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
function global:Get-HVCatchUpConsole { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }

# What the run said in the lines that begin with one of these words (K-1, What comes next ...): each line whole.
function global:Get-HVCatchUpSaid {
    param([string[]]$Id)
    $out = @(); $on = $false
    foreach ($line in @($global:HVLines | ForEach-Object { ("$_" -replace '\s+', ' ').Trim() })) {
        if ($line -match '^(OK|WARN|FAIL|INFO) ') { $on = $line -match "^\S+ ($($Id -join '|'))\b" }
        if ($on) { $out += $line }
    }
    return ($out -join ' ')
}

# What a run knows after its task CU.1, and after CU.2 with the new cluster of this world; then what CU.3 and CU.4 read.
function global:Get-HVCatchUpOwn {
    param([hashtable]$Settings = @{ ClusterName = 'AZL-SET' })
    return (Get-CatchUpOwn -Cfg (New-HVCfg -Extra $Settings))
}
function global:New-HVCatchUpContext {
    param($Own = (Get-HVCatchUpOwn))
    $ctx = @{ Cfg = (New-HVCfg); CatchUp = @{ Own = $Own; New = $null; Old = $null; Here = $null; Room = @{}; Changes = @(); Taken = $false
            LeftOut = ''; Lines = @() } }
    $new = Get-ChapterTwoClusterFacts -Name 'AZL-REAL' -Node 'REAL-01'
    Read-CatchUpExtra -Cluster $new -Choice @{ Name = 'AZL-REAL'; Place = 'OU=AZL-REAL,OU=Clusters,DC=corp,DC=example' }
    $ctx.CatchUp.New = $new
    return $ctx
}
function global:Set-HVCatchUpReadOld {
    param($Ctx)
    $Ctx.CatchUp.Old = Get-CatchUpOld -Seen $Ctx.CatchUp -Choice @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' }
}
function global:Set-HVCatchUpReadHere { param($Ctx) $Ctx.CatchUp.Here = Get-CatchUpHere -Ctx $Ctx }

# A line of the catch-up in short: its id, its result, and what it found.
function global:Get-HVCatchUpLine {
    param($Ctx, [string]$Id)
    $seen = $Ctx.CatchUp
    if ($Id -eq 'K-1') { $line = Get-CatchUpServersLine -Seen $seen -Old $seen.Old }
    if ($Id -eq 'K-2') { $line = Get-CatchUpVmsLine -Old $seen.Old }
    if ($Id -eq 'K-3') { $line = Get-CatchUpHereLine -Here $seen.Here -Record $seen.Own.Moves }
    if ($Id -in 'K-4', 'K-5') { $line = @(Get-CatchUpRoomLines -Seen $seen | Where-Object { $_.Id -eq $Id })[0] }
    return "$($line.Id) $($line.Result): $($line.Found)"
}

# The rows of the list of what is left, as the page has them: work | how much | state | step. None when no page was written.
function global:Get-HVCatchUpPieces {
    $path = Join-Path (Get-HVFolder) 'HyperV-Node.catchup.html'
    if (-not [System.IO.File]::Exists($path)) { return }
    $table = [regex]::Match([System.IO.File]::ReadAllText($path), '(?s)<tr><th>WORK</th>.*?</table>').Value
    $rows = @([regex]::Matches($table, '<tr><td>(.*?)</td></tr>') | ForEach-Object { $_.Groups[1].Value -replace '</td><td>', ' | ' })
    foreach ($row in $rows) { [System.Net.WebUtility]::HtmlDecode($row) }
}

# The files next to the script that the catch-up may write, by their names: the text of each, '' when it is not there.
function global:Get-HVCatchUpFiles {
    $out = [ordered]@{}
    foreach ($name in 'HyperV-Node.newcluster.json', 'HyperV-Node.phases.json', 'HyperV-Node.drain.json', 'HyperV-Node.moves.json') {
        $path = Join-Path (Get-HVFolder) $name
        $out[$name] = ''
        if ([System.IO.File]::Exists($path)) { $out[$name] = [System.IO.File]::ReadAllText($path) }
    }
    return $out
}
