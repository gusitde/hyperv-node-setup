# What tasks 7.6 and 8.7 read on a server and on the old cluster: who is in the group Administrators of a server,
# who may manage the cluster, and which groups of the directory an account is in. Every script here only reads. A
# read that fails throws: nothing is taken as read.

# The members of the group Administrators of a server, by security identifier, read on the server itself. The
# group is found by its own identifier (S-1-5-32-544), whatever it is called in the language of that Windows, and
# its members are read through the directory interface of Windows, which also names a member whose account is gone.
$script:ServerAdminsScript = {
    $builtin = New-Object System.Security.Principal.SecurityIdentifier 'S-1-5-32-544'
    $name = ("$($builtin.Translate([System.Security.Principal.NTAccount]).Value)" -split '\\')[-1]
    $group = [ADSI]"WinNT://$env:COMPUTERNAME/$name,group"
    $sids = @()
    foreach ($member in @($group.Invoke('Members'))) {
        $bytes = $member.GetType().InvokeMember('objectSid', 'GetProperty', $null, $member, $null)
        $sids += (New-Object System.Security.Principal.SecurityIdentifier ($bytes, 0)).Value
    }
    @{ Name = "$env:COMPUTERNAME"; Group = $name; Sids = $sids }
}

# The members of the group Administrators of a server: of this server when no server is named, else through a
# remote session. Returns @{ Name; Group; Sids }.
function Get-ChapterTwoServerAdmins {
    param([string]$Server = '')
    if (-not $Server) { return (& $script:ServerAdminsScript) }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $script:ServerAdminsScript 3>$null 4>$null)
}

# Who may manage a cluster, as one of its nodes says it: each entry with the name it has there, its security
# identifier ('' when the name cannot be resolved on the node), what it may do (Full or Read) and whether the entry
# allows or refuses.
$script:ClusterAccessScript = {
    $list = @()
    foreach ($entry in @(Get-ClusterAccess -ErrorAction Stop)) {
        $sid = ''
        try {
            $account = New-Object System.Security.Principal.NTAccount "$($entry.IdentityReference)"
            $sid = "$($account.Translate([System.Security.Principal.SecurityIdentifier]).Value)"
        }
        catch { $sid = '' }
        $list += @{ Name = "$($entry.IdentityReference)"; Sid = $sid; Rights = "$($entry.ClusterRights)"; Type = "$($entry.AccessControlType)" }
    }
    $list
}

# The entries of the access list of a cluster, read on one of its nodes.
function Get-ChapterTwoClusterAccess {
    param([string]$Node)
    return @(Invoke-ChapterTwoOnServer -Server $Node -Script $script:ClusterAccessScript 3>$null 4>$null)
}

# The groups of the directory that an account is in, with the groups those are in, by security identifier: what
# the directory itself works out for the account (tokenGroups).
function Get-ChapterTwoDirectoryGroups {
    param([string]$Sid)
    $user = Get-ADUser -Identity $Sid -Properties tokenGroups -ErrorAction Stop
    return @($user.tokenGroups | ForEach-Object { "$($_.Value)" } | Where-Object { $_ })
}

# The identifiers under which every server of the domain knows an account: its own, those of its groups of the
# directory, and the two that every account of a domain has (Everyone and Authenticated Users). For the account that
# runs the wizard the groups come from this session; for another account from the directory. A group that belongs
# to one computer is left out: the built-in groups (S-1-5-32-...) have the same identifier on every computer and
# other members on each, so the group Administrators of this server, or of the domain controllers, says nothing
# about another server. Whether the account is in that group of a server is read on the server itself.
function Get-ChapterTwoAccountSids {
    param([string]$Sid)
    $groups = @()
    if ($Sid -and $Sid -eq (Get-ChapterTwoRunningSid)) { $groups = @(Get-ChapterTwoRunningGroups) }
    else { $groups = @(Get-ChapterTwoDirectoryGroups -Sid $Sid) }
    return @($Sid) + @($groups | Where-Object { "$_" -like 'S-1-5-21-*' }) + @('S-1-1-0', 'S-1-5-11')
}
