# What step 5 needs to know before it offers anything: which nodes it may use, which of them can
# take a VM from here, the processors on both sides, whether this server's Windows is older than the
# cluster's, whether Azure Local's cloud layer runs on the cluster, and whether Active Directory
# lets a server act for the signed-in account. Read only.

# Why step 5 does not use a node of the link, or '' for a usable node. Usable: the cluster shows
# it Up, it said itself that it is a node of the cluster, the delegation is set both ways (step
# 2), its settings could be read, live migration is on there, and it signs in with Kerberos (tested
# on its own: any other value, an empty one too, is a reason). A node that makes a pair of two
# editions with this server (TwoEditions: its facts were read) needs neither the delegation nor
# live migration: VMs move there by copy (Move/Pair.ps1).
function Get-NodeUnusableWhy {
    param($Cfg, $Node, [bool]$HostFlag)
    if ("$($Node.State)" -ne 'Up') { return "the cluster shows it as $($Node.State)" }
    if ("$($Node.Unasked)" -or $Node.LeftOut) { return "it did not confirm that it is a node of the cluster ($($Node.Unasked))" }
    if ($Node.TwoEditions) { return '' }
    $missing = @(Get-NodeLinkNeeds -Node $Node -HostFlag $HostFlag | ForEach-Object { "$($_.Short)" })
    if ($missing.Count -gt 0) { return ($missing -join '; ') }
    if (-not $Node.Facts.Known) { return "its settings could not be read ($($Node.Facts.Error))" }
    $fails = @(Get-NodeSettingNeeds -Cfg $Cfg -Node $Node | Where-Object { $_.Level -eq 'FAIL' } | ForEach-Object { "$($_.Short)" })
    if ($fails.Count -gt 0) { return ($fails -join '; ') }
    $auth = "$($Node.Facts.Auth)"
    if ($auth -eq 'Kerberos') { return '' }
    if (-not $auth) { $auth = 'no method that it names' }
    return "it signs in to live migration with $auth, not with Kerberos: a move that is started here cannot sign in there"
}

# The nodes of a link that step 5 may use, and the others with the reason. Returns
# @{ Usable; Others }: Usable holds the node rows of the link, Others @{ Name; Why } each. Step 5
# never talks to a node that is not usable.
function Get-UsableNodes {
    param($Cfg, $Link)
    $out = @{ Usable = @(); Others = @() }
    foreach ($node in @($Link.Nodes | Where-Object { $_ })) {
        $why = Get-NodeUnusableWhy -Cfg $Cfg -Node $node -HostFlag ([bool]$Link.HostFlag)
        if ($why) { $out.Others += @{ Name = "$($node.Name)"; Why = $why } }
        else { $out.Usable += $node }
    }
    return $out
}

# Why a usable node cannot take a VM from here, or '': its ports of a move (TCP 6600 for live
# migration, TCP 445 for the files) must have answered from this server when the link was read. A
# pair of two editions moves by copy, and a copy needs TCP 445 alone (Cluster/NodeNeeds.ps1).
function Get-NodeDestinationWhy {
    param($Node)
    $shut = @()
    if (-not $Node.Port6600 -and -not $Node.TwoEditions) { $shut += '6600' }
    if (-not $Node.Port445) { $shut += '445' }
    if ($shut.Count -eq 0) { return '' }
    return "it does not answer on TCP $($shut -join ' and ') from this server: it cannot take a VM from here"
}

# The processor of a computer ('' = this server): @{ Vendor; Id; Why } (Win32_Processor:
# Manufacturer, Description). Why holds the first line of the error when it could not be read, and
# says so when Windows named no maker or no description: a processor that is not known never passes.
function Get-MoveProcessor {
    param([string]$Fqdn)
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    try { $cpu = @(Get-CimInstance @where -ClassName Win32_Processor -ErrorAction Stop) | Select-Object -First 1 }
    catch { return @{ Vendor = ''; Id = ''; Why = (Get-MoveErrorLine $_) } }
    if (-not $cpu) { return @{ Vendor = ''; Id = ''; Why = 'Windows named no processor' } }
    $out = @{ Vendor = "$($cpu.Manufacturer)".Trim(); Id = "$($cpu.Description)".Trim(); Why = '' }
    if (-not $out.Vendor -or -not $out.Id) { $out.Why = 'Windows named no maker or no description of its processor' }
    return $out
}

# What identifies the model of a processor in its description: the text without the stepping at its
# end ('Intel64 Family 6 Model 85 Stepping 7' gives 'Intel64 Family 6 Model 85'). Servers bought at
# different times often carry one model in two steppings; Hyper-V does not refuse a live move for
# that. Where the features of two steppings do differ, Hyper-V's own check (Compare-VM, asked in the
# same check) says so.
function Get-MoveCpuModel {
    param([string]$Id)
    return ("$Id".Trim() -replace '(?i)\s+Stepping\s+\d+\z', '')
}

# The Windows build of this server, or '' when it cannot be read.
function Get-MoveHostBuild {
    try { return "$((@(Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop) | Select-Object -First 1).BuildNumber)" }
    catch { return '' }
}

# Whether this server's Windows is older than the cluster's: $null when it is not, else
# @{ Here; Node; Build } for the usable node with the highest build above this server's. A build
# of this server that cannot be read is taken as older (Here 'not read'): Microsoft warns that
# older cluster commands may not manage a newer cluster.
function Get-MoveBuildGap {
    param([object[]]$Nodes)
    $here = Get-MoveHostBuild
    $top = $null
    foreach ($node in @($Nodes | Where-Object { "$($_.Facts.Build)" -match '\A\d{1,9}\z' })) {
        if (-not $top -or [int]"$($node.Facts.Build)" -gt [int]"$($top.Facts.Build)") { $top = $node }
    }
    if (-not $top) { return $null }
    if ($here -notmatch '\A\d{1,9}\z') { return @{ Here = 'not read'; Node = "$($top.Name)"; Build = "$($top.Facts.Build)" } }
    if ([int]$here -ge [int]"$($top.Facts.Build)") { return $null }
    return @{ Here = $here; Node = "$($top.Name)"; Build = "$($top.Facts.Build)" }
}

# Whether Azure Local's cloud layer (MOC) runs on the cluster: its node agent wssdagent on a usable
# node. Returns @{ State; Yes; Unread }: State yes (Yes names the nodes), else unread when a node's
# services could not be read (Unread: '<node>: <first line>'), else no. Unread counts as the sign.
function Get-MoveCloudSign {
    param([object[]]$Nodes)
    $out = @{ State = 'no'; Yes = @(); Unread = @() }
    foreach ($node in @($Nodes | Where-Object { $_ })) {
        $agent = Get-NodeArcAgent -Fqdn "$($node.Fqdn)"
        if ($agent.State -eq 'yes') { $out.Yes += "$($node.Name)" }
        if ($agent.State -eq 'unread') { $out.Unread += "$($node.Name): $($agent.Why)" }
    }
    if ($out.Yes.Count -gt 0) { $out.State = 'yes' }
    elseif ($out.Unread.Count -gt 0) { $out.State = 'unread' }
    return $out
}

# The SIDs of every group in the token of the signed-in account, nested groups included. A function
# of its own so that the tests can stand in for Windows. Throws when the token cannot be read.
function Get-MoveTokenSids {
    return @([Security.Principal.WindowsIdentity]::GetCurrent().Groups | ForEach-Object { "$($_.Value)" })
}

# True when the signed-in account is marked "Account is sensitive and cannot be delegated" (bit
# 0x100000 of its userAccountControl in Active Directory). Throws when it cannot be read: the
# account is not found, or the directory does not answer.
function Get-MoveAccountFlag {
    $name = ("$(Get-CurrentAccount)" -split '\\')[-1]
    if (-not $name) { throw 'the signed-in account could not be named' }
    $searcher = New-Object System.DirectoryServices.DirectorySearcher
    $searcher.Filter = "(&(objectCategory=person)(sAMAccountName=$(ConvertTo-LdapValue $name)))"
    $null = $searcher.PropertiesToLoad.Add('useraccountcontrol')
    $found = $searcher.FindOne()
    if (-not $found) { throw "the account $name was not found in Active Directory" }
    $uac = [int64]@($found.Properties['useraccountcontrol'])[0]
    return (($uac -band 0x100000) -ne 0)
}

# True when one of these SIDs is the group Protected Users of a domain (it ends in -525).
function Test-MoveProtectedSid {
    param([object[]]$Sids)
    return (@($Sids | Where-Object { "$_" -match '\AS-1-5-21-\d+-\d+-\d+-525\z' }).Count -gt 0)
}

# Why Active Directory never lets a server act for the signed-in account. Returns @{ Why; Unread }:
# Why is 'is a member of the group Protected Users' (a group SID that ends in -525 in its token) or
# "is marked 'sensitive and cannot be delegated'", else ''. Unread holds the first line when one
# of the two could not be read and nothing was found.
function Get-MoveAccountBlock {
    $out = @{ Why = ''; Unread = '' }
    $sids = @()
    try { $sids = @(Get-MoveTokenSids) } catch { $out.Unread = Get-MoveErrorLine $_ }
    if (Test-MoveProtectedSid -Sids $sids) {
        return @{ Why = 'is a member of the group Protected Users'; Unread = '' }
    }
    try { if (Get-MoveAccountFlag) { return @{ Why = "is marked 'sensitive and cannot be delegated'"; Unread = '' } } }
    catch { if (-not $out.Unread) { $out.Unread = Get-MoveErrorLine $_ } }
    return $out
}

# What is said under the question about an account whose sign-in ends while a copy may still run.
$script:MoveSignInWords = @('A copy that still runs at that time breaks off. This session can then neither start the VM again nor clean up: the VM',
    'stays off until somebody signs in anew and chooses this step again.',
    'Another administrator account that is not in that group has no such end: sign in with it, and choose this step again.',
    'A yes is for small VMs alone: the copy of each has to end within four hours of the sign-in. A no moves nothing.')

# Why a run that moves by copy does not begin, or '' to go on: the signed-in account is in the group Protected Users, and nobody said yes to
# that. Windows ends the sign-in of such an account at other servers after four hours (Microsoft: 240 minutes, not to be changed) and keeps
# nothing to get a new one with; a file server then refuses the next read. Asked once, before the first VM. A live move that fails leaves its
# VM running, so it is not asked there.
function Get-MoveSignInStop {
    if (-not (Test-MoveProtectedSid -Sids @(Get-MoveTokenSids))) { return '' }
    $who = "$(Get-CurrentAccount)"
    Write-Line 'WARN' ("Your account $who is a member of the group Protected Users: Windows ends its sign-in at other servers after four hours, " +
        'and gives it no new one.')
    if (Read-YesNo -Question 'Move VMs by copy with this account all the same?' -Why $script:MoveSignInWords) { return '' }
    return "the sign-in of $who at other servers ends after four hours, and nobody said yes to that"
}
