# Task 14.9 for real: the new system registers itself with Azure Arc, in the subscription, the resource group and
# the region of the parameters file. Microsoft's own command does it, on the server, with the sign-in to Azure
# that this window holds: no second sign-in is asked on the server. That command does not fail aloud when its own
# checks fail, so the task never takes its end for a success: it reads what the server says of the registration,
# and it reads in Azure that the machine is there and connected. A registration cannot be undone but by a new
# install of the server (Microsoft), so the task asks first, and leaves a server out that is registered already.
# Every line that Microsoft's command writes is shown as it comes (a question it asks is never hidden), and every
# look at the registration writes one line: the time, the state and its parts, and the agent of Azure Arc.

# How long the task waits for the registration, and how often it looks: Microsoft's command needs minutes, or
# about three quarters of an hour and a restart when it brings the system to the version of the deployment first.
$script:NewArcWait = @{ Minutes = 90; Seconds = 30; Agent = [version]'1.63' }

# The registration, on the new system. Each line of the command comes back as it is written, not at the end. The
# token is the sign-in of this window: it comes here protected, and stands in no line that goes back. Microsoft's
# command takes it as text only.
$script:NewArcRegister = {
    param([string]$Tenant, [string]$Subscription, [string]$Group, [string]$Region, [System.Security.SecureString]$Token)
    $text = [System.Net.NetworkCredential]::new('', $Token).Password
    $ask = @{ TenantId = $Tenant; SubscriptionID = $Subscription; ResourceGroup = $Group; Region = $Region; Cloud = 'AzureCloud'; ArmAccessToken = $text }
    Invoke-AzStackHciArcInitialization @ask *>&1 | ForEach-Object { "$_".Replace($text, '(the sign-in)') } | Where-Object { "$_".Trim() }
}

# The state of the registration, on the new system: what the start script of the image says of it, with its parts
# that apply (the update of the system first, when one runs), what the agent of Azure Arc says, and the build of the
# system that runs (CurrentBuildNumber.UBR). Status is '' while nothing was started; a read that fails says nothing
# either.
$script:NewArcRead = {
    $flat = { param($r) @(@($r.DetailedResponse) + @($r.DetailedResponse | ForEach-Object { @($_.DetailedResponse) }) |
            Where-Object { $_ -and "$($_.Status)" -notin '', 'NotApplicable' } | ForEach-Object { "$($_.Name) $($_.Status)" }) }
    $status = ''
    $parts = @()
    try { $r = (Get-ArcBootstrapStatus -ErrorAction Stop).Response; $status = "$($r.Status)"; $parts = @(& $flat $r) } catch { $status = '' }
    try {
        $u = (Get-ArcZeroDaySolutionUpdateStatus -ErrorAction Stop).Response
        if ("$($u.Status)" -notin '', 'NotApplicable') { $parts = @("update $($u.Status)") + @(& $flat $u | ForEach-Object { "update $_" }) + $parts }
    } catch { $u = $null }
    $agent = Join-Path $env:ProgramFiles 'AzureConnectedMachineAgent\azcmagent.exe'
    $there = Test-Path -LiteralPath $agent
    $connected = $false
    $version = ''
    if ($there) {
        $connected = ((& $agent show 2>&1 | Out-String) -match 'Agent Status\s*:\s*Connected')
        $version = "$((((& $agent version 2>&1 | Out-String) -replace '[^0-9\.]', ' ').Trim() -split '\s+')[0])"
    }
    $build = ''
    try {
        $v = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        $build = "$($v.CurrentBuildNumber).$($v.UBR)"
    }
    catch { $build = '' }
    @{ Status = $status; Parts = $parts; Agent = [bool]$there; Connected = [bool]$connected; Version = $version; Build = $build }
}

# The build of the system that runs now (CurrentBuildNumber.UBR), read before Microsoft's command: a new build after it
# shows that Microsoft's update of the system is up.
$script:NewArcBuildRead = {
    $v = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
    "$($v.CurrentBuildNumber).$($v.UBR)"
}

# The task, from its texts in the data file.
function New-ChapterTwoRealStep14x9 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'azure'; Ask = 'Register the server with Azure Arc?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Said = @() }; Again = $true }
    $step.Ready = { param($c, $s) Set-NewArcPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-NewArcStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-NewArcStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Where the server is registered: @{ Tenant; Subscription; Group; Region; Machine }, from the parameters file.
# Machine is the path of the machine in Azure. Throws, with the task that asks it, when a value is not there.
function Get-NewArcPlace {
    param($Ctx)
    $azure = (Read-ChapterTwoParameters).azure
    $place = @{ Tenant = "$($azure.tenantId)"; Subscription = "$($azure.subscriptionId)"; Group = "$($azure.resourceGroup)"; Region = "$($azure.region)" }
    $missing = @($place.Keys | Where-Object { -not $place[$_] } | Sort-Object)
    if ($missing.Count -gt 0) { throw "the parameters file does not say where the cluster lives in Azure ($($missing -join ', ')): task 7.2 asks it" }
    $group = "/subscriptions/$($place.Subscription)/resourceGroups/$($place.Group)"
    $place.Machine = "$group/providers/Microsoft.HybridCompute/machines/$($Ctx.Idrac.Plan.name)?api-version=2024-07-10"
    return $place
}

# What Azure says of the machine: its status (Connected), or '' when Azure does not list it.
function Get-NewArcListed {
    param($Place)
    if (-not (Test-ChapterTwoAzureThere -Path $Place.Machine)) { return '' }
    return "$((Get-ChapterTwoAzureJson -Path $Place.Machine).properties.status)"
}

# Prepares the task before its head is shown. Returns why it is left out, or '': task 14.1 has not named the
# server, or Azure lists the machine as connected already. A window that is not signed in to Azure cannot ask
# Azure yet: the task then signs in after its question.
function Set-NewArcPlan {
    param($Ctx, $Step)
    $leftOut = Get-NewSystemLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $place = Get-NewArcPlace -Ctx $Ctx
    $name = "$($Ctx.Idrac.Plan.name)"
    $listed = ''
    if (Get-ChapterTwoAzureAccount) { $listed = Get-NewArcListed -Place $place }
    if ($listed -eq 'Connected') { return "Azure lists the machine $name in $($place.Group) as Connected already" }
    $Step.Ask = "Register $name with Azure Arc in the resource group $($place.Group)? Only a new install undoes it."
    return ''
}

# The sign-in of this window, protected: newer commands of Azure give it so, older ones as text. It goes to the new
# system protected too, so that no log of this server that notes what commands are given gets to see it.
function Get-NewArcToken {
    param([string]$Tenant)
    $token = (Get-AzAccessToken -TenantId $Tenant -ErrorAction Stop).Token
    if ($token -is [System.Security.SecureString]) { return $token }
    return (ConvertTo-GuestSecret -Held @{ Text = "$token" })
}

# What one look at the registration found, in words: the state that the start script says, with its parts, and
# the agent of Azure Arc.
function Get-NewArcLookText {
    param($State)
    if ("$($State.Status)" -eq 'no answer') { return 'no answer from the server: it may restart for an update' }
    $status = "$($State.Status)"
    if (-not $status) { $status = 'not reported yet' }
    $text = "registration $status"
    $parts = @($State.Parts | Where-Object { $_ })
    if ($parts.Count -gt 0) { $text += " ($($parts -join ', '))" }
    $agent = 'not there'
    if ($State.Agent) { $agent = @('there, not connected', 'connected')[[int][bool]$State.Connected] }
    return "$text; Arc agent: $agent"
}

# The build of the new system before Microsoft's command runs, or '' when it cannot be read: no wait is then cut short.
function Get-NewArcBuild {
    param($Server)
    try { return "$(Invoke-ChapterTwoOnNewServer -Server $Server -Script $script:NewArcBuildRead)" } catch { return '' }
}

# True in the one state that waits for nobody: Microsoft's update of the system is installed and up (the build of the
# system moved since before the command), its start script says Succeeded while its registration has not begun, and
# no agent of Azure Arc is there. The registration does not go on by itself then: Microsoft says to run the command
# again after the restart of its update.
function Test-NewArcUpdateDone {
    param($State, [string]$BuildBefore)
    $moved = [bool]$BuildBefore -and [bool]"$($State.Build)" -and "$($State.Build)" -ne $BuildBefore
    $parts = @($State.Parts)
    $waits = $parts -contains 'update Succeeded' -and $parts -contains 'ArcRegistration NotStarted'
    return ($moved -and $waits -and "$($State.Status)" -eq 'Succeeded' -and -not $State.Agent)
}

# Waits until the server says that the registration succeeded and its agent is connected. Returns the last state.
# Throws when the server says that it failed. A read that fails is not the end: the server may restart for an update.
# The wait ends early in the one state that waits for nobody (Test-NewArcUpdateDone): the command must run again, and
# the check says so. $BuildBefore: the build of the system before the command. Every look writes one line.
function Wait-NewArcState {
    param($Server, [string]$BuildBefore = '')
    $state = @{ Status = ''; Parts = @(); Agent = $false; Connected = $false; Version = ''; Build = '' }
    $looks = [int]([int]$script:NewArcWait.Minutes * 60 / [int]$script:NewArcWait.Seconds)
    for ($look = 1; $look -le $looks; $look++) {
        try { $state = Invoke-ChapterTwoOnNewServer -Server $Server -Script $script:NewArcRead }
        catch { $state = @{ Status = 'no answer'; Parts = @(); Agent = $null; Connected = $false; Version = ''; Build = '' } }
        Write-ChapterTwoWrapped -Status 'INFO' -Text "$(Get-ChapterTwoClock) $($Server.Name): $(Get-NewArcLookText -State $state)"
        if ("$($state.Status)" -eq 'Succeeded' -and $state.Connected) { return $state }
        if ("$($state.Status)" -eq 'Failed') { throw "the registration failed on $($Server.Name): its start script says Failed" }
        if (Test-NewArcUpdateDone -State $state -BuildBefore $BuildBefore) { return $state }
        Start-Sleep -Seconds ([int]$script:NewArcWait.Seconds)
    }
    return $state
}

# The work of the task: the sign-in of this window, the new system opened and proven, Microsoft's command on it,
# and the wait until the server says that it is registered. The version that a person chose is noted then: step 18
# compares it with the cluster that the server joins. It is noted too when Microsoft's update is installed and the
# registration has not begun: the command runs again then, and can say "No updates available." without a version. A line
# of the command is kept as it comes, so that a session which ends does not take it away.
function Invoke-NewArcStep {
    param($Ctx, $Step)
    $place = Get-NewArcPlace -Ctx $Ctx
    if (-not (Get-ChapterTwoAzureAccount)) { $null = Connect-ChapterTwoAzure -Tenant $place.Tenant }
    $server = Open-ChapterTwoNewServer -Ctx $Ctx
    $Step.Data.BuildBefore = Get-NewArcBuild -Server $server
    $blind = "The build of $($server.Name) was not read: after an update of the system the task waits its $($script:NewArcWait.Minutes) minutes."
    if (-not $Step.Data.BuildBefore) { Write-Line 'WARN' $blind }
    $token = Get-NewArcToken -Tenant $place.Tenant
    Write-Line 'INFO' "$($server.Name) registers itself with Azure Arc by Microsoft's own command; its lines follow."
    $with = @($place.Tenant, $place.Subscription, $place.Group, $place.Region, $token)
    $Step.Data.Said = @()
    $show = { param($line) Write-ChapterTwoWrapped -Status 'INFO' -Text "Microsoft: $line"; $Step.Data.Said += "$line" }
    try { Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewArcRegister -Arguments $with | ForEach-Object { & $show $_ } }
    catch { Write-Line 'WARN' 'The session to the server ended before the command did: the server may restart for an update. The task waits.' }
    finally { $token = $null; $with = $null }
    $state = Wait-NewArcState -Server $server -BuildBefore "$($Step.Data.BuildBefore)"
    $Step.Data.State = $state
    $Step.Data.Place = $place
    $known = ("$($state.Status)" -eq 'Succeeded' -and $state.Connected)
    if (-not $known) { $known = Test-NewArcUpdateDone -State $state -BuildBefore "$($Step.Data.BuildBefore)" }
    if ($known) { Save-InstallVersion -Ctx $Ctx -Said $Step.Data.Said }
}

# Reads the task back, on the server and in Azure: the server says that the registration succeeded, its agent is
# connected and new enough, and Azure lists the machine as connected. What the command said last is in the reason.
function Test-NewArcStep {
    param($Ctx, $Step)
    $name = "$($Ctx.Idrac.Plan.name)"
    $state = $Step.Data.State
    $last = "$(@($Step.Data.Said) | Select-Object -Last 1)"
    $bad = "$name is not registered: its start script says '$($state.Status)', its agent is connected: $([bool]$state.Connected). The command said last: $last"
    $before = "$($Step.Data.BuildBefore)"
    $again = "Microsoft's update is installed on $name (build $before before the command, $($state.Build) now), and its " +
        "registration has not begun: it does not go on by itself. Answer r to run Microsoft's command again, and choose the version that is installed"
    if (Test-NewArcUpdateDone -State $state -BuildBefore $before) { return (New-StepCheck -Ok $false -Bad $again) }
    if ("$($state.Status)" -ne 'Succeeded' -or -not $state.Connected) { return (New-StepCheck -Ok $false -Bad $bad) }
    $old = "the Arc agent of $name is $($state.Version), older than $($script:NewArcWait.Agent): Azure then does not see the version of its system"
    $version = [version]'0.0'
    if (-not [version]::TryParse("$($state.Version)", [ref]$version) -or $version -lt $script:NewArcWait.Agent) { return (New-StepCheck -Ok $false -Bad $old) }
    $listed = Get-NewArcListed -Place $Step.Data.Place
    if ($listed -ne 'Connected') { return (New-StepCheck -Ok $false -Bad "the server says that it is registered, and Azure lists $name as '$listed'") }
    return (New-StepCheck -Ok $true -Good "Azure lists the machine $name in $($Step.Data.Place.Group) as Connected; its Arc agent is $($state.Version)")
}
