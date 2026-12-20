# The stand-in for tasks 7.6 and 8.7 of chapter 2: who is in the group Administrators of this server and of each
# node of the old cluster, who may manage that cluster, and the groups of an account in the directory. The reads
# answer from it; the changes of task 8.7 change it and are noted in HVAdmins.Changes: a test counts there what was
# changed. The cluster is the AZL-RUN of Helpers/Extra.Drain.ps1. No test reaches a server. Fictional names only.
# ASCII only.

# Sets the world up afresh: the group Administrators of this server and of both nodes holds the administrators of
# the domain only; the cluster gives full control to the administrators of its nodes; the account of the helper
# (SID-helper) is in the group of the domain's users only (S-1-5-21-1-2-3-513).
function global:Set-HVAdmins {
    $global:HVAdmins = @{
        Here = @('SID-domain-admins')
        Nodes = @{ 'RUN-N1' = @('SID-domain-admins'); 'RUN-N2' = @('SID-domain-admins') }
        Access = @(@{ Name = 'BUILTIN\Administrators'; Sid = 'S-1-5-32-544'; Rights = 'Full'; Type = 'Allow' })
        Groups = @{ 'SID-helper' = @('S-1-5-21-1-2-3-513') }
        Fails = @{}
        GainAfter = @{}
        LoseAfter = @{}
        Reads = [System.Collections.Generic.List[string]]::new()
        Changes = [System.Collections.Generic.List[string]]::new()
    }
}

# Another administrator gives the helper the group Administrators of a node in the meantime (GainAfter), or takes
# it away (LoseAfter): each names the node and how many reads of it come first.
function global:Step-HVAdminsGain {
    param([string]$Key)
    $w = $global:HVAdmins
    if (-not $Key) { return }
    $reads = @($w.Reads | Where-Object { $_ -eq "admins $Key" }).Count
    if ($w.GainAfter.ContainsKey($Key) -and $reads -ge [int]$w.GainAfter[$Key]) { $w.Nodes[$Key] += 'SID-helper'; $w.GainAfter.Remove($Key) }
    if ($w.LoseAfter.ContainsKey($Key) -and $reads -ge [int]$w.LoseAfter[$Key]) {
        $w.Nodes[$Key] = @($w.Nodes[$Key] | Where-Object { $_ -ne 'SID-helper' })
        $w.LoseAfter.Remove($Key)
    }
}

# The mocks of the three reads.
function global:Install-HVAdminsMocks {
    Mock Get-ChapterTwoServerAdmins {
        $w = $global:HVAdmins
        $key = "$Server"
        Step-HVAdminsGain -Key $key
        $w.Reads.Add("admins $key".Trim())
        if ($w.Fails[$key]) { throw "$($w.Fails[$key])" }
        if (-not $key) { return @{ Name = 'LOANER'; Group = 'Administrators'; Sids = @($w.Here) } }
        return @{ Name = $key; Group = 'Administrators'; Sids = @($w.Nodes[$key]) }
    }
    Mock Get-ChapterTwoClusterAccess {
        $global:HVAdmins.Reads.Add("access $Node")
        if ($global:HVAdmins.Fails['access']) { throw "$($global:HVAdmins.Fails['access'])" }
        return @($global:HVAdmins.Access)
    }
    Mock Get-ChapterTwoDirectoryGroups { return @($global:HVAdmins.Groups[$Sid]) }
}

# The mocks of the two changes of task 8.7: the stand-in makes each in its lists, so that the reads after it see it,
# and notes it in HVAdmins.Changes. A change that is refused (Fails['add <server>'], 'add' for this server, or
# Fails['grant']) throws the reason and changes nothing.
function global:Install-HVAdminsChangeMocks {
    Mock Add-ChapterTwoServerAdmin {
        $w = $global:HVAdmins
        $key = "add $Server".Trim()
        if ($w.Fails[$key]) { throw "$($w.Fails[$key])" }
        if (-not $Server) { $w.Changes.Add("admin $Sid on LOANER"); $w.Here += $Sid; return }
        $w.Changes.Add("admin $Sid on $Server")
        $w.Nodes[$Server] += $Sid
    }
    Mock Grant-ChapterTwoClusterFull {
        $w = $global:HVAdmins
        if ($w.Fails['grant']) { throw "$($w.Fails['grant'])" }
        $w.Changes.Add("full $Account via $Node")
        $w.Access += @{ Name = $Account; Sid = 'SID-' + ($Account -replace '\A.*\\', ''); Rights = 'Full'; Type = 'Allow' }
    }
}

# Task 7.6 with the answer of the person: the second cluster of the list.
function global:Invoke-HVServersRun { param([string[]]$Answers = @('2')) return (Invoke-HVEntryRun -Key 7 -Ids '7.6' -Answers $Answers) }
function global:Get-HVServersLines {
    $lines = @{}
    foreach ($line in @($global:HVLines)) { if ("$line" -match '^(OK|FAIL|WARN) (SV-\d) ') { $lines[$Matches[2]] = "$line" } }
    return $lines
}
# The helper is put into the group Administrators of this server and of both nodes: itself, or as a group.
function global:Add-HVServersMember {
    param([string]$Sid = 'SID-helper')
    $global:HVAdmins.Here += $Sid
    foreach ($node in 'RUN-N1', 'RUN-N2') { $global:HVAdmins.Nodes[$node] += $Sid }
}
