# The connection to the iDRAC of a server that becomes a node. The iDRAC is the management controller of a Dell
# server: it answers also when the server has no system, and the install of entry 27 goes through it. The parts
# that speak to an iDRAC are the wizard's own (HyperVNode/Idrac): the certificate that is shown and asked, the
# sign-in that is typed at the console and never saved, the key of the session that is given back at the end.
# What differs here: the iDRAC is another server's. It is proven by the service tag that the parameters name for
# that server, before a password is typed, and once more from the server's own page after the sign-in.

# The times of a connection, from the settings of the wizard. Chapter 2 asks none of them: their defaults hold.
function Get-ChapterTwoIdracTimes {
    $cfg = @{}
    foreach ($key in 'IdracTimeoutSeconds', 'RaidJobMinutes', 'PollSeconds') { $cfg[$key] = [int](Get-SettingSpec -Key $key).Default }
    return $cfg
}

# Asked before anybody signs in, on the start page of the Redfish service (it needs no sign-in): is the computer
# there an iDRAC, and the iDRAC of the server that was meant? Returns '' to go on, or the reason to stop.
function Test-ChapterTwoIdracTag {
    param($Session, $Plan)
    $root = Invoke-IdracRequest -Session $Session -Path '/redfish/v1'
    if ([int]$root.Status -ne 200 -or -not $root.Json) { return "no Redfish service answers there ($(Get-IdracSaid -Answer $root))" }
    $dell = $null
    if ($root.Json.Oem) { $dell = $root.Json.Oem.Dell }
    if (-not $dell) { return 'the computer that answers there is not an iDRAC (its Redfish service names no Dell part)' }
    $Session.Tag = "$($dell.ServiceTag)".Trim()
    $Session.SessionsPath = "$($root.Json.Links.Sessions.'@odata.id')"
    if (-not $Session.SessionsPath) { return 'the iDRAC names no place to sign in (its firmware is too old for the wizard)' }
    $tag = "$($Plan.serviceTag)"
    $other = "the iDRAC there belongs to the server with the service tag $($Session.Tag); the parameters name $tag"
    if ($Session.Tag -and $Session.Tag -ne $tag) { return $other }
    if ($Session.Tag) { Write-Line 'OK' "It is the iDRAC of the server with the service tag $tag."; return '' }
    $why = 'This iDRAC names no service tag before the sign-in, so it is not proven yet. Say yes only when you know the address.'
    if (Read-YesNo -Question "Is $($Session.Address) the iDRAC of $($Plan.name)?" -Why $why) { return '' }
    return "it was not confirmed as the iDRAC of $($Plan.name)"
}

# After the sign-in: the page of the server and the page of the iDRAC, and the proof by the service tag once more,
# from the server's own page. Returns '' to go on, or the reason to stop.
function Set-ChapterTwoIdracSystem {
    param($Session, $Plan)
    $systems = Get-IdracJson -Session $Session -Path '/redfish/v1/Systems'
    $managers = Get-IdracJson -Session $Session -Path '/redfish/v1/Managers'
    $Session.SystemPath = "$(@(Get-OdataPaths -Links $systems.Members)[0])"
    $Session.ManagerPath = "$(@(Get-OdataPaths -Links $managers.Members)[0])"
    if (-not $Session.SystemPath -or -not $Session.ManagerPath) { return 'the iDRAC shows no server' }
    $Session.System = Get-IdracJson -Session $Session -Path $Session.SystemPath
    $Session.Manager = Get-IdracJson -Session $Session -Path $Session.ManagerPath
    $seen = "$($Session.System.SKU)".Trim()
    if ($seen -ne "$($Plan.serviceTag)") { return "the iDRAC shows the server with the service tag $seen; the parameters name $($Plan.serviceTag)" }
    return ''
}

# Connects to the iDRAC at a place, for one server of the parameters: its certificate, whether it is that server's
# iDRAC, the sign-in, the server's own page. Returns the session. Throws with the reason, after the connection was
# closed again: a session that is not proven is never handed on.
function Open-ChapterTwoIdrac {
    param($Place, $Plan)
    $session = New-IdracSession -Cfg (Get-ChapterTwoIdracTimes) -Place $Place
    $stop = ''
    try {
        Enable-IdracTls -Session $session
        $stop = "$(Confirm-IdracCertificate -Session $session)"
        if (-not $stop) { $stop = "$(Test-ChapterTwoIdracTag -Session $session -Plan $Plan)" }
        if (-not $stop) { $stop = "$(Connect-IdracSession -Session $session)" }
        if (-not $stop) { $stop = "$(Set-ChapterTwoIdracSystem -Session $session -Plan $Plan)" }
    }
    catch { $stop = ("$($_.Exception.Message)" -split "`r?`n")[0] }
    if (-not $stop) { return $session }
    Close-IdracSession -Session $session
    throw "the iDRAC at $($Place.Address) is not used: $stop. Nothing was changed"
}

# Gives the key of the session back to the iDRAC: at the end of an entry, and before a step signs in again. An
# entry without a connection does nothing here.
function Close-ChapterTwoIdrac {
    param($Ctx)
    if (-not $Ctx -or -not $Ctx.Idrac -or -not $Ctx.Idrac.Session) { return }
    try { Close-IdracSession -Session $Ctx.Idrac.Session } catch { $null = $_ }
    $Ctx.Idrac.Session = $null
    Write-Line 'INFO' 'Signed out of the iDRAC.'
}
