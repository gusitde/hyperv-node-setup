# For task 14.3 (Install/ShutStep.ps1): which system runs on the server that is about to be switched off? Step 13 read the server under the
# name it had then, and somebody can have put another system on it since: a cluster that was formed by hand on the freed server, with the
# VMs that were moved to it. So the server is read under the name that step 13 noted, and when no system answers by that one, under the
# name that its iDRAC gives. What is known of the noted system, that step 11 paused it or that step 17 released it, is not known of
# another one. Everything here only reads.

# The name that the iDRAC gives the system that runs on the server, or '' when it gives none that a computer can have. The system told it to
# the iDRAC, and it can be an old one: it counts only when the system that answers under it has the service tag.
function Get-InstallSaidName {
    param($Ctx)
    $said = "$($Ctx.Idrac.Session.System.HostName)".Trim()
    if ($said -match '\A[a-z0-9][a-z0-9_-]{0,62}(\.[a-z0-9_-]{1,63}){0,9}\z') { return $said }
    return ''
}

# The name under which step 13 read the server, or ''. A server that step 17 released is known by its name in the old cluster too. The
# number of the server and its name are read while no other window changes the list. $Guard: what the guard said of this server.
function Get-InstallNotedName {
    param($Ctx, $Guard)
    $name = Invoke-ChapterTwoAlone { "$((Read-ChapterTwoParameters).prepare.namesToday."$(Get-IdracServerNumber -Ctx $Ctx)")" }
    if (-not $name -and $Guard.Released) { $name = (Get-GuardRelease -Tag "$($Ctx.Idrac.Plan.serviceTag)").Name }
    return "$name"
}

# The name that the iDRAC gives when it is another one than step 13 noted, or ''. The first part of both counts, for one of them can stand
# with its domain. A server that step 13 never read has no noted name: every system on it is one that nobody knows.
function Get-InstallOtherName {
    param($Ctx, [string]$Noted)
    $said = Get-InstallSaidName -Ctx $Ctx
    if (($said -split '\.')[0] -eq ($Noted -split '\.')[0]) { return '' }
    return $said
}

# What the system that answers under one name says of itself, as Get-InstallServerNow returns it; $null when none answers, or when the name
# that the iDRAC gives leads to another server. The name that step 13 noted throws when it leads to another server: the read worked, and
# proved the wrong one. Another system than the noted one throws when it answers and cannot be read: somebody may need it.
function Get-InstallServerSeen {
    param($Ctx, $Guard, [string]$Name, [string]$Noted)
    $plan = $Ctx.Idrac.Plan
    $other = [bool]($Name -ne $Noted)
    $knew = "step 13 never read $($plan.name)"
    if ($Noted) { $knew = "step 13 read $($plan.name) as $Noted" }
    try { $facts = Get-ChapterTwoServerFacts -Server $Name }
    catch {
        if (-not $other -or -not (Test-ChapterTwoRemotePort -Server $Name)) { return $null }
        throw ("$knew, and its iDRAC calls the system that runs there $Name now. $Name answers, and could not be " +
            "read ($(Get-GuardProblem -Problem $_)): it can be a node of the new cluster. Nothing is switched off. Look at it yourself; when " +
            'nobody needs it, shut it down there, and choose step 14 again')
    }
    if ("$($facts.Tag)" -ne "$($plan.serviceTag)") {
        if ($Name -ne $Noted) { return $null }
        throw ("the name $Name, under which step 13 read this server, now reaches a server with the service tag $($facts.Tag), not " +
            "$($plan.serviceTag). Nothing is switched off")
    }
    $hold = $Guard
    if ($other) { $hold = @{ Stop = "$($Guard.Stop)"; Released = $false } }
    $disk = -1
    try { $disk = Get-ChapterTwoServerBootDisk -Server $Name } catch { $disk = -1 }
    return @{ Name = $Name; Stop = (Get-ServerStop -Name $Name -Facts $facts -Guard $hold); Disk = $disk }
}

# What the system that runs on the server says of itself, read under the name that step 13 noted ($Noted), or else under the one that its
# iDRAC gives; $null when no name is known, or no system answers. @{ Name; Stop; Disk }: Stop is why the server is never taken as
# it is; Disk is the number of its boot mirror, which the install needs (-1 when the system shows no single one). $Guard: what the
# guard said of this server.
function Get-InstallServerNow {
    param($Ctx, $Guard, [string]$Noted)
    $names = @($Noted, (Get-InstallOtherName -Ctx $Ctx -Noted $Noted))
    if (-not $Noted) { $names = @(Get-InstallSaidName -Ctx $Ctx) }
    foreach ($name in @($names | Where-Object { $_ })) {
        $now = Get-InstallServerSeen -Ctx $Ctx -Guard $Guard -Name $name -Noted $Noted
        if ($now) { return $now }
    }
    return $null
}
