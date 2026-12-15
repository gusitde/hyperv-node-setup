# The check of rights: what the signed-in account may do, for every phase. It only reads: nothing is
# changed on this server, in Active Directory or on the cluster. Each right is one row with one of
# four results: PASS (it was tested and is there), FAIL (it was tested and is not there), NOT KNOWN
# (it could not be tested, or cannot be tested without a change), NOT NEEDED (nothing here needs it:
# the rights of phase 2 when this server and the cluster run two editions of Windows). NOT KNOWN and
# NOT NEEDED are never read as a yes.

# The rows, in the order of the table: the phases that need each one, and its name. The two
# questions of the first day come first: does the account have the rights in the domain (Write,
# Grant), and do this server and the cluster fit together (Versions, Os)?
$script:RightsNames = [ordered]@{
    Write     = @('2', 'May write the delegation settings of the computer accounts')
    Grant     = @('2', 'Holds the right to set delegation')
    Versions  = @('all', 'This server runs the versions of the cluster''s VMs')
    Os        = @('all', 'The Windows of this server')
    Admin     = @('all', 'Administrator of this server')
    Domain    = @('2 to 5', 'Signed in with an account of the domain')
    Acted     = @('5', 'A server may act for the account')
    Session   = @('2 to 5', 'A Kerberos session to every node')
    NodeAdmin = @('2 to 5', 'Administrator of every node')
    HyperV    = @('3 to 5', 'May read Hyper-V on every node')
    Cluster   = @('5', 'Full control of the cluster')
    Path      = @('5', 'The file path between the two sides')
}

# What to do about the two rights of phase 2: the wizard asks for another account there.
$script:RightsOtherAccount = 'Have a domain administrator at the console for phase 2: step 2.2a asks for the account there. ' +
    'Or let a domain administrator run the commands that phase 2 saves.'

# One row of the table. $Do: what to do when the result is not PASS.
function New-RightsRow {
    param([string]$Key, [string]$Result, [string]$Found, [string]$Do = '')
    $name = $script:RightsNames[$Key]
    return [pscustomobject]@{ Key = $Key; Phase = "$($name[0])"; Right = "$($name[1])"; Result = $Result; Found = $Found; Do = $Do }
}

# The rows of rights that could not be tested, all for one reason.
function Get-RightsUnknownRows {
    param([string[]]$Keys, [string]$Why, [string]$Do)
    return @($Keys | ForEach-Object { New-RightsRow -Key $_ -Result 'NOT KNOWN' -Found $Why -Do $Do })
}

# This session runs as an administrator of this server.
function Get-RightsAdminRow {
    if (Test-IsAdmin) { return (New-RightsRow -Key 'Admin' -Result 'PASS' -Found 'this session runs as an administrator') }
    $do = 'Start PowerShell with "Run as administrator", signed in as a member of the Administrators group of this server.'
    return (New-RightsRow -Key 'Admin' -Result 'FAIL' -Found 'this session does not run as an administrator' -Do $do)
}

# A domain account is signed in, on a server that is in a domain ($Here: Get-ClusterLinkHostDomain).
function Get-RightsDomainRow {
    param($Here)
    if (-not $Here.Error) { return (New-RightsRow -Key 'Domain' -Result 'PASS' -Found "$(Get-CurrentAccount), domain $($Here.Domain)") }
    $do = 'Sign in with a domain account that is an administrator of this server and of the cluster nodes.'
    return (New-RightsRow -Key 'Domain' -Result 'FAIL' -Found "$($Here.Error)" -Do $do)
}

# Active Directory lets a server act for the account (it is not marked sensitive, and not in
# Protected Users). Read as phase 5 reads it (Get-MoveAccountBlock).
function Get-RightsActedRow {
    $block = Get-MoveAccountBlock
    if ($block.Why) {
        $do = 'A move that a server makes in the name of this account cannot sign in. Use an account without that mark for the moves.'
        return (New-RightsRow -Key 'Acted' -Result 'FAIL' -Found "the account $($block.Why)" -Do $do)
    }
    if ($block.Unread) {
        return (New-RightsRow -Key 'Acted' -Result 'NOT KNOWN' -Found "it could not be read ($($block.Unread))" -Do 'Phase 5 reads it again.')
    }
    return (New-RightsRow -Key 'Acted' -Result 'PASS' -Found 'not marked sensitive, not in Protected Users')
}

# What Active Directory lets the signed-in account write, for the changes that phase 2 still makes.
# It is the test of step 2.2a itself (Get-LinkWriteGaps), so the two never disagree: only an account
# that still gets a change is tested, and only for what that change writes (the list, the flag). A
# node that could not be asked gets nothing written until it answers: what it will need is NOT KNOWN.
function Get-RightsWriteRow {
    param($Link)
    $gaps = Get-LinkWriteGaps -Ctx @{ Link = $Link; Writer = $null }
    if (@($gaps.Refused).Count -gt 0) {
        $found = "Active Directory does not let it change: $($gaps.Refused -join ', ')"
        return (New-RightsRow -Key 'Write' -Result 'FAIL' -Found $found -Do $script:RightsOtherAccount)
    }
    $open = @()
    if (@($gaps.Unread).Count -gt 0) { $open += "it could not be read for: $($gaps.Unread -join ', ')" }
    $left = @(Get-LinkLeftOut -Link $Link | ForEach-Object { "$($_.Name)" })
    if ($left.Count -gt 0) { $open += "what is written for $($left -join ', ') is not known until it answers" }
    if ($open.Count -gt 0) { return (New-RightsRow -Key 'Write' -Result 'NOT KNOWN' -Found ($open -join '; ') -Do $script:RightsOtherAccount) }
    $names = @($Link.Changes | ForEach-Object { "$($_.Account)" }) -join ', '
    return (New-RightsRow -Key 'Write' -Result 'PASS' -Found "on every account that phase 2 still changes: $names")
}

# The right "Enable computer and user accounts to be trusted for delegation". A policy on the domain
# controllers gives it, and the check does not read that policy: it is a PASS for a member of the
# groups that hold it by default, and NOT KNOWN for every other account.
function Get-RightsGrantRow {
    param($Link)
    $admin = Get-DirectoryDelegationAdmin -Account (Get-CurrentAccount) -Domain $Link.Domain -Server $Link.Server
    if ($admin -eq 'yes') {
        return (New-RightsRow -Key 'Grant' -Result 'PASS' -Found "a member of the domain's Administrators, Domain Admins or Enterprise Admins")
    }
    $found = "not a member of the domain's Administrators, Domain Admins or Enterprise Admins"
    if ($admin -ne 'no') { $found = 'its groups could not be read from Active Directory' }
    $found += '; a policy on the domain controllers gives this right, and the check does not read that policy'
    return (New-RightsRow -Key 'Grant' -Result 'NOT KNOWN' -Found $found -Do $script:RightsOtherAccount)
}

# The two rows of phase 2. When nothing is left to write, no right is needed for it. When this server
# and every node run two editions of Windows, VMs move by copy and phase 2 is not needed at all: both
# rows are NOT NEEDED, which claims no right that the account may lack (Move/Pair.ps1). When that
# holds for every node that was read and a node was not read, it is not known for that node: both
# rows are NOT KNOWN, and no right is called missing that the nodes that answered do not need.
function Get-RightsDirectoryRows {
    param($Link)
    if (@($Link.Changes).Count -eq 0 -and @(Get-LinkLeftOut -Link $Link).Count -eq 0) {
        $set = 'nothing is left to write: the delegation is set both ways'
        return @((New-RightsRow -Key 'Write' -Result 'PASS' -Found $set), (New-RightsRow -Key 'Grant' -Result 'PASS' -Found $set))
    }
    if (Test-ClusterLinkTwoEditions -Link $Link) {
        $why = "$($script:MoveEditionsNoLink), so this right is not needed"
        return @((New-RightsRow -Key 'Write' -Result 'NOT NEEDED' -Found $why), (New-RightsRow -Key 'Grant' -Result 'NOT NEEDED' -Found $why))
    }
    $read = @($Link.Nodes | Where-Object { $_ -and $_.Facts.Known })
    $unread = @($Link.Nodes | Where-Object { $_ -and -not $_.Facts.Known } | ForEach-Object { "$($_.Name)" })
    if ($read.Count -gt 0 -and $unread.Count -gt 0 -and @($read | Where-Object { -not $_.TwoEditions }).Count -eq 0) {
        $why = 'VMs move by copy between this server and the nodes that were read (two editions of Windows), so it is not needed for them; ' +
            "not read: $($unread -join ', ')"
        return @(Get-RightsUnknownRows -Keys @('Write', 'Grant') -Why $why -Do 'Validate again when every node answers.')
    }
    return @((Get-RightsWriteRow -Link $Link), (Get-RightsGrantRow -Link $Link))
}
