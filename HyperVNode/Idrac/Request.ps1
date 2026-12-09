# One request to the Redfish service of the iDRAC, and what it answered. The body of a request is
# never shown and never logged (the sign-in holds the password); what is shown of an answer is its
# status and the iDRAC's own messages.

# The request, ready to send: no proxy, no redirect, the times of the settings, the wizard's own
# check of the certificate (Idrac/Trust.ps1) and, once signed in, the key of the session.
function New-IdracWebRequest {
    param($Session, [string]$Method, [string]$Path)
    $request = [System.Net.HttpWebRequest][System.Net.WebRequest]::Create("https://$($Session.Address):$($Session.Port)$Path")
    $request.Method = $Method
    $request.Accept = 'application/json'
    $request.Timeout = $Session.TimeoutMs
    $request.ReadWriteTimeout = $Session.TimeoutMs
    $request.Proxy = $null
    $request.KeepAlive = $false
    $request.AllowAutoRedirect = $false
    $request.ServerCertificateValidationCallback = [HvnCertPin]::Callback
    if ($Session.Token) { $request.Headers.Add('X-Auth-Token', $Session.Token) }
    return $request
}

# Sends the body as JSON.
function Write-IdracBody {
    param($Request, $Body)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Body -Depth 6 -Compress))
    $Request.ContentType = 'application/json'
    $Request.ContentLength = $bytes.Length
    $stream = $Request.GetRequestStream()
    try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Close() }
}

# The answer as @{ Status; Json; Location; Token; Text }: Json is $null when the answer holds none.
function Read-IdracResponse {
    param($Response)
    $text = ''
    try {
        $reader = New-Object System.IO.StreamReader($Response.GetResponseStream(), [System.Text.Encoding]::UTF8)
        $text = $reader.ReadToEnd()
        $reader.Close()
    }
    catch { $text = '' }
    $json = $null
    if ($text.TrimStart().StartsWith('{')) { try { $json = ConvertFrom-Json -InputObject $text -ErrorAction Stop } catch { $json = $null } }
    $out = @{ Status = [int]$Response.StatusCode; Json = $json; Text = ''
        Location = "$($Response.Headers['Location'])"; Token = "$($Response.Headers['X-Auth-Token'])" }
    $Response.Close()
    return $out
}

# The error of the web request inside an error of PowerShell, or $null when there is none.
function Get-WebProblem {
    param($Problem)
    $e = $Problem.Exception
    while ($e -and $e -isnot [System.Net.WebException]) { $e = $e.InnerException }
    return $e
}

# Why no answer came, in the words of Windows, as one line.
function Get-IdracNoAnswerText {
    param($Problem, $Web)
    if ($Web) { return "$($Web.Status): $(("$($Web.Message)" -split "`r?`n")[0])" }
    return ("$($Problem.Exception.Message)" -split "`r?`n")[0]
}

# One request to the iDRAC. Returns @{ Status; Json; Location; Token; Text }: Status is the HTTP
# status, or 0 when no answer came (Text then says why). An answer that refuses (401, 400, 404 ...)
# is an answer: it comes back with its status and what the iDRAC said.
function Invoke-IdracRequest {
    param($Session, [string]$Method = 'GET', [string]$Path, $Body = $null)
    $response = $null
    try {
        $request = New-IdracWebRequest -Session $Session -Method $Method -Path $Path
        if ($null -ne $Body) { Write-IdracBody -Request $request -Body $Body }
        $response = $request.GetResponse()
    }
    catch {
        $web = Get-WebProblem -Problem $_
        if ($web) { $response = $web.Response }
        if (-not $response) { return @{ Status = 0; Json = $null; Location = ''; Token = ''; Text = (Get-IdracNoAnswerText -Problem $_ -Web $web) } }
    }
    return (Read-IdracResponse -Response $response)
}

# What the iDRAC said in an answer, as one line: the status and its own messages.
function Get-IdracSaid {
    param($Answer)
    if ([int]$Answer.Status -eq 0) { return "no answer: $($Answer.Text)" }
    $info = @()
    if ($Answer.Json -and $Answer.Json.error) { $info = @($Answer.Json.error.'@Message.ExtendedInfo') }
    elseif ($Answer.Json) { $info = @($Answer.Json.'@Message.ExtendedInfo') }
    $texts = @($info | Where-Object { $_ -and $_.Message } | ForEach-Object { "$($_.Message)".Trim() } | Select-Object -Unique)
    $said = "HTTP $($Answer.Status)"
    if ($texts.Count -gt 0) { $said += ': ' + ($texts -join ' ') }
    return $said
}

# The JSON of a page that must be there. Throws with the path and what the iDRAC said instead.
function Get-IdracJson {
    param($Session, [string]$Path)
    $answer = Invoke-IdracRequest -Session $Session -Path $Path
    if ([int]$answer.Status -eq 401) { throw 'the sign-in to the iDRAC has run out (it ends by itself when it is not used): choose the page again' }
    if ([int]$answer.Status -ne 200 -or -not $answer.Json) { throw "the iDRAC did not give $Path ($(Get-IdracSaid -Answer $answer))" }
    return $answer.Json
}

# The paths that a list of Redfish links names (each link is { "@odata.id": path }).
function Get-OdataPaths {
    param($Links)
    return @(@($Links) | Where-Object { $_ -and $_.'@odata.id' } | ForEach-Object { "$($_.'@odata.id')" })
}
