# The way to a system that step 14 has just installed: Windows Remote Management over HTTPS (port 5986) at the
# address of the plan, as the local administrator whose password was typed when the install image was made (its
# name is said with the name of the new system before it, so that it is taken as an account of that system). The
# new system is in no domain yet and carries a certificate that it made for itself, so that certificate cannot be
# checked: the server is proven by its service tag instead, read through the session, before a task acts on it.
# The password is kept for the run alone; a later run asks for it once. It is never saved and never shown.

# Runs a script on the new system and gives back what it returns, each thing as it comes: a caller that takes the
# answer in a pipeline shows the lines of a long command while it runs. It is the one place of chapter 2 that
# reaches a system which was just installed. $Server: @{ Address; Credential }.
function Invoke-ChapterTwoOnNewServer {
    param($Server, [scriptblock]$Script, [object[]]$Arguments = @())
    $way = New-PSSessionOption -SkipCACheck -SkipCNCheck -SkipRevocationCheck
    $ask = @{ ComputerName = "$($Server.Address)"; UseSSL = $true; Port = 5986; Credential = $Server.Credential; Authentication = 'Negotiate'
        SessionOption = $way; ScriptBlock = $Script; ArgumentList = $Arguments; ErrorAction = 'Stop' }
    Invoke-Command @ask
}

# The password of the local administrator of the new system: the one of task 14.4 when this run made the image;
# else it is asked once in this run, and kept for the tasks that follow.
function Get-NewSystemSecret {
    param($Ctx)
    if ($Ctx.Install -and $Ctx.Install.Secret) { return $Ctx.Install.Secret }
    if ($Ctx.NewSecret) { return $Ctx.NewSecret }
    if (-not (Test-CanAsk)) { return $null }
    Write-Explain @('The tasks from here on work in the new system, as its local administrator: with the password that was',
        'typed when its install image was made. It is not shown, not logged and not saved.')
    $Ctx.NewSecret = Read-GuestSecret -Prompt '  Password of the local administrator of the new system (it is not shown)'
    return $Ctx.NewSecret
}

# Who the system at an address is: its name, its service tag, its Windows, and when it was installed.
$script:NewSystemWho = {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop
    $installed = $os.InstallDate.ToUniversalTime().ToString('yyyy-MM-dd HH:mm')
    @{ Name = "$env:COMPUTERNAME"; Tag = "$($bios.SerialNumber)".Trim(); Build = "$($os.Version)"; Installed = $installed }
}

# Why a task of the new system is left out, or '': task 14.1 has not named the server in this run.
function Get-NewSystemLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Idrac -and $Ctx.Idrac.Plan) { return '' }
    return 'task 14.1 has not named the server in this run: this task works in the new system of that server'
}

# Signs in on the new system under each name that its local administrator can have, until the system takes one. Returns
# who it is, and leaves the credential that was taken in $Server. Throws what the first name was answered. A name that is
# not there costs nothing: the system counts a failed sign-in for an account that it has, and for no other.
function Get-NewSystemWho {
    param([hashtable]$Server, [string]$Name, [string[]]$Accounts, [System.Security.SecureString]$Secret)
    $first = $null
    foreach ($account in $Accounts) {
        $Server.Credential = New-Object System.Management.Automation.PSCredential -ArgumentList "$Name\$account", $Secret
        try { return (Invoke-ChapterTwoOnNewServer -Server $Server -Script $script:NewSystemWho) }
        catch { if (-not $first) { $first = $_ } }
    }
    throw $first
}

# The new system of the server that task 14.1 named, proven by its service tag: @{ Address; Credential; Name; Tag;
# Build; Installed }. It is opened once in a run. Throws when the system cannot be reached, or is another server.
# $Accounts: the names that its local administrator can have, the likeliest first (Form/Formed.ps1 names two).
function Open-ChapterTwoNewServer {
    param($Ctx, [string[]]$Accounts = @('Administrator'))
    if ($Ctx.NewServer) { return $Ctx.NewServer }
    $plan = $Ctx.Idrac.Plan
    $secret = Get-NewSystemSecret -Ctx $Ctx
    if (-not $secret -or $secret.Length -eq 0) { throw 'no password was given for the local administrator of the new system' }
    # The name is said with the name of the new system before it: so it is an account of that system, before and
    # after the system joins a domain. A wizard server that is a member of a domain sends a bare name with its own
    # domain, and the new system, which is in no domain, refuses that: "Access is denied".
    $server = @{ Address = "$($plan.address)" }
    try { $who = Get-NewSystemWho -Server $server -Name "$($plan.name)" -Accounts $Accounts -Secret $secret }
    catch {
        $Ctx.NewSecret = $null
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        throw "the new system of $($plan.name) could not be reached at $($server.Address), port 5986, as its local administrator ($why)"
    }
    $other = "the system at $($server.Address) is the server with the service tag $($who.Tag); the parameters name $($plan.serviceTag) for $($plan.name)"
    if ("$($who.Tag)" -ne "$($plan.serviceTag)") { throw "$other. Nothing is done there" }
    foreach ($key in 'Name', 'Tag', 'Build', 'Installed') { $server[$key] = "$($who[$key])" }
    $Ctx.NewServer = $server
    return $server
}
