# The connection to the iDRAC of this server: is it this server's iDRAC, the sign-in, the way out.
# The password is typed at the console. It is not shown, not written to the log and not saved; it
# goes to the iDRAC once, and the iDRAC gives a key that holds for this run and is given back at
# the end.

# A connection that is not signed in yet. The times come from the settings.
function New-IdracSession {
    param($Cfg, $Place)
    return @{ Address = "$($Place.Address)"; Port = [int]$Place.Port; Token = ''; Uri = ''; SessionsPath = ''; SystemPath = ''; ManagerPath = ''
        Tag = ''; OldTls = $null; TimeoutMs = 1000 * [int]$Cfg.IdracTimeoutSeconds; JobMinutes = [int]$Cfg.RaidJobMinutes
        PollSeconds = [int]$Cfg.PollSeconds }
}

# Windows PowerShell on an older Windows Server offers a web server only TLS 1.0: TLS 1.2 is added
# for this process, and Close-IdracSession takes it back. Where Windows decides by itself (the
# value 0) nothing is changed.
function Enable-IdracTls {
    param($Session)
    $now = [System.Net.ServicePointManager]::SecurityProtocol
    $tls12 = [System.Net.SecurityProtocolType]::Tls12
    if ([int]$now -eq 0 -or ($now -band $tls12) -eq $tls12) { return }
    $Session.OldTls = $now
    [System.Net.ServicePointManager]::SecurityProtocol = $now -bor $tls12
}

# Asked before anybody signs in, on the start page of the Redfish service (it needs no sign-in):
# is the computer there an iDRAC, and the iDRAC of THIS server? The Service Tag it names must be
# the tag of this server. Returns '' to go on, or the reason to stop.
function Test-IdracIsOwn {
    param($Session)
    $root = Invoke-IdracRequest -Session $Session -Path '/redfish/v1'
    if ([int]$root.Status -ne 200 -or -not $root.Json) { return "no Redfish service answers there ($(Get-IdracSaid -Answer $root))" }
    $dell = $null
    if ($root.Json.Oem) { $dell = $root.Json.Oem.Dell }
    if (-not $dell) { return 'the computer that answers there is not an iDRAC (its Redfish service names no Dell part)' }
    $Session.Tag = "$($dell.ServiceTag)".Trim()
    $Session.SessionsPath = "$($root.Json.Links.Sessions.'@odata.id')"
    if (-not $Session.SessionsPath) { return 'the iDRAC names no place to sign in (its firmware is too old for the wizard)' }
    $mine = Get-ServiceTag
    if ($mine -and $Session.Tag -and $mine -ne $Session.Tag) {
        return "the iDRAC there belongs to the server with the Service Tag $($Session.Tag), and this server is $mine"
    }
    if ($mine -and $Session.Tag) { Write-Line 'OK' "It is the iDRAC of this server (Service Tag $mine)."; return '' }
    $why = 'The iDRAC or this server names no Service Tag, so the wizard cannot compare the two. Say yes only when you know the address.'
    if (Read-YesNo -Question "Is $($Session.Address) the iDRAC of THIS server?" -Why $why) { return '' }
    return 'it was not confirmed as the iDRAC of this server'
}

# The password of the iDRAC account, typed at the console and not shown. $null when nobody can
# answer or the console cannot take it. The detail log gets "(not shown)": never the password.
function Read-IdracPassword {
    Write-DetailLog -Kind 'ASK' -Text 'Password of the iDRAC account (it is not shown)'
    if (-not (Test-CanAsk)) { Write-DetailLog -Kind 'ANSWER' -Text 'nobody can answer'; return $null }
    Clear-PendingInput
    try { $secret = Read-Host -Prompt '  Password (it is not shown)' -AsSecureString }
    catch { Write-DetailLog -Kind 'ANSWER' -Text 'nobody can answer'; return $null }
    Write-DetailLog -Kind 'ANSWER' -Text '(not shown)'
    return $secret
}

# Sends the sign-in. The password is in clear only inside this function, and only in the body of
# the one request.
function Send-IdracSignIn {
    param($Session, [string]$User, [System.Security.SecureString]$Secret)
    $ptr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secret)
    try {
        $body = @{ UserName = $User; Password = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
        return (Invoke-IdracRequest -Session $Session -Method 'POST' -Path $Session.SessionsPath -Body $body)
    }
    finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

# Signs in with the account that is typed. Returns '' when signed in, or the reason why not.
function Connect-IdracSession {
    param($Session)
    Write-Host ''
    Write-Host '  Sign in to the iDRAC' -ForegroundColor White
    Write-Explain @('An account of the iDRAC that may configure the server (its role Administrator, or Operator).',
        'The password is not shown, not written to the log and not saved.')
    $user = "$(Read-Answer '  User name (Enter cancels)')".Trim()
    if (-not $user) { return 'no user name was given' }
    $secret = Read-IdracPassword
    if (-not $secret -or $secret.Length -eq 0) { return 'no password was given' }
    $answer = Send-IdracSignIn -Session $Session -User $user -Secret $secret
    $secret.Dispose()
    if ([int]$answer.Status -eq 401) { return 'the iDRAC refused the user name or the password' }
    if ([int]$answer.Status -notin 200, 201 -or -not $answer.Token) { return "the iDRAC did not sign the account in ($(Get-IdracSaid -Answer $answer))" }
    $Session.Token = $answer.Token
    $Session.Uri = ("$($answer.Location)" -replace '\Ahttps?://[^/]+', '')
    return ''
}

# After the sign-in: the page of the server itself and the page of the iDRAC (its jobs are read
# there). The Service Tag is compared too, for an iDRAC whose start page named none. Returns '' to
# go on, or the reason to stop.
function Set-IdracSystem {
    param($Session)
    $systems = Get-IdracJson -Session $Session -Path '/redfish/v1/Systems'
    $managers = Get-IdracJson -Session $Session -Path '/redfish/v1/Managers'
    $Session.SystemPath = "$(@(Get-OdataPaths -Links $systems.Members)[0])"
    $Session.ManagerPath = "$(@(Get-OdataPaths -Links $managers.Members)[0])"
    if (-not $Session.SystemPath -or -not $Session.ManagerPath) { return 'the iDRAC shows no server' }
    $system = Get-IdracJson -Session $Session -Path $Session.SystemPath
    $tag = "$($system.SKU)".Trim()
    $mine = Get-ServiceTag
    if ($mine -and $tag -and $mine -ne $tag) { return "the iDRAC shows the server with the Service Tag $tag, and this server is $mine" }
    return ''
}

# Gives the key of the session back to the iDRAC and takes back what was set for the connection.
function Close-IdracSession {
    param($Session)
    if ($Session.Token -and $Session.Uri) { $null = Invoke-IdracRequest -Session $Session -Method 'DELETE' -Path $Session.Uri }
    $Session.Token = ''
    if ($null -ne $Session.OldTls) { [System.Net.ServicePointManager]::SecurityProtocol = $Session.OldTls; $Session.OldTls = $null }
    if ('HvnCertPin' -as [type]) { Set-CertPinAllowed -Print '' }
}

# Connects to the iDRAC of this server: its address, its certificate, whether it is this server's
# iDRAC, the sign-in. Returns the session, or $null after a FAIL line that says why not.
function Open-IdracSession {
    param($Cfg)
    $place = Read-IdracPlace -Cfg $Cfg
    if (-not $place) { Write-Line 'FAIL' 'No address at which the iDRAC of this server answers. Nothing was changed.'; return $null }
    $session = New-IdracSession -Cfg $Cfg -Place $place
    $stop = ''
    try {
        Enable-IdracTls -Session $session
        foreach ($check in 'Confirm-IdracCertificate', 'Test-IdracIsOwn', 'Connect-IdracSession', 'Set-IdracSystem') {
            if (-not $stop) { $stop = "$(& $check -Session $session)" }
        }
    }
    catch { $stop = ("$($_.Exception.Message)" -split "`r?`n")[0] }
    if (-not $stop) { Write-Line 'OK' 'Signed in to the iDRAC.'; return $session }
    Close-IdracSession -Session $session
    Write-Line 'FAIL' "The iDRAC at $($place.Address) is not used: $stop. Nothing was changed."
    return $null
}

# What is said of a job that the iDRAC holds until the server restarts: the wizard does not
# restart the server for it.
function Get-IdracStagedText {
    param([string]$Id)
    return "the iDRAC holds this change until the server restarts (job $Id): nothing is changed yet. Restart the server, " +
        "or delete the job on the iDRAC's own page (Maintenance > Job Queue), then choose the page again"
}

# Waits for a job of the iDRAC to end, for at most the minutes of the settings, and says each
# change of its state. $Location is what the iDRAC answered with (it names the job).
# Returns @{ Ok; Text }.
function Wait-IdracJob {
    param($Session, [string]$Location, [string]$What)
    if ("$Location" -notmatch '(JID_\d+)') { return @{ Ok = $true; Text = 'the iDRAC named no job for it: it was done at once' } }
    $id = $Matches[1]
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $state = ''
    while ($watch.Elapsed.TotalMinutes -lt $Session.JobMinutes) {
        Start-Sleep -Seconds ([math]::Max(1, $Session.PollSeconds))
        $job = (Invoke-IdracRequest -Session $Session -Path "$($Session.ManagerPath)/Jobs/$id").Json
        $now = "$($job.JobState)"
        if ($now -and $now -ne $state) { Write-Line 'INFO' "$What`: job $id is $now ($($job.PercentComplete) %). $($job.Message)"; $state = $now }
        if ($now -eq 'Completed') { return @{ Ok = $true; Text = "job $id completed" } }
        if ($now -eq 'Scheduled' -and "$($job.JobType)" -eq 'RAIDConfiguration') { return @{ Ok = $false; Text = (Get-IdracStagedText -Id $id) } }
        if ($now -match 'Failed|Error|Cancel') { return @{ Ok = $false; Text = "job $id ended as $now`: $($job.Message)" } }
    }
    return @{ Ok = $false; Text = "job $id did not end within $($Session.JobMinutes) minutes (its last state: $state)" }
}
