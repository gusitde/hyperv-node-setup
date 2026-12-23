# The VM placement of Azure Local: how step 11 takes a node out of it and puts it back. Microsoft's commands for it
# (Remove-MocPhysicalNode, New-MocPhysicalNode) go on from the node they run on to the node they name, with commands
# and with files. The remote session of this wizard may not do that: Windows lets nobody go on to a third server with
# the sign-in of such a session. Measured on a real system on 23 December 2026: the command that takes a node out then
# ended with "Access is denied" and left Microsoft's services on the node, and the command that puts it back waited
# without an end for a file that those services held. So each command runs here with a full sign-in: the person types
# the password of an account that is an administrator of both nodes, the command runs under it as a task of Windows that
# starts once. The wizard waits for its end, never longer than the time below, and Ctrl+C ends the wait and the task.
# Windows holds the password for as long as the task is there, so the task never stays: it takes itself away as its last
# act, the wizard takes it away when it ends the wait, and when neither can (the window was closed and the node went down),
# Windows removes it by itself a few minutes after the time below.

# How long the command may take at most, in minutes, and every how many seconds its end is looked for. Measured: a node
# is out after one and a half minutes, and back after three.
$script:PlacementMinutes = 20
$script:PlacementSeconds = 5

# The names of these tasks and of their files start with this.
$script:PlacementTaskPrefix = 'HyperV-Node-Setup-'

# Runs on a node of the cluster, in the task: takes the node out. Returns the nodes that are in the placement after it.
$script:PlacementOutScript = {
    param([string]$Name)
    Import-Module -Name Moc -DisableNameChecking -Verbose:$false -ErrorAction Stop
    $null = Remove-MocPhysicalNode -nodeName $Name -ErrorAction Stop
    @((Get-MocNode -Location (Get-MocConfig).cloudLocation -ErrorAction Stop).Name | ForEach-Object { "$_" })
}

# Runs on a node of the cluster, in the task: puts the node back, unless it is in the placement. Services of Microsoft's
# that an earlier try left on the node hold files that the way back must write: that try is brought to its end first.
$script:PlacementInScript = {
    param([string]$Name)
    Import-Module -Name Moc -DisableNameChecking -Verbose:$false -ErrorAction Stop
    $now = @((Get-MocNode -Location (Get-MocConfig).cloudLocation -ErrorAction Stop).Name | ForEach-Object { "$_" })
    if ($now -contains $Name) { return $now }
    $look = { @(Get-Service -Name 'wssdagent', 'mochostagent', 'wssdcloudagent' -ErrorAction SilentlyContinue).Count }
    $left = Invoke-Command -ComputerName $Name -ScriptBlock $look -ErrorAction Stop
    if ([int]$left -gt 0) { $null = Remove-MocPhysicalNode -nodeName $Name -ErrorAction Stop }
    $null = New-MocPhysicalNode -nodeName $Name -ErrorAction Stop
    @((Get-MocNode -Location (Get-MocConfig).cloudLocation -ErrorAction Stop).Name | ForEach-Object { "$_" })
}

# The text that the task runs: the script with the name of the node, quiet, and its answer in a file: the nodes of the
# placement, or the first line of what went wrong. The file gets its name last, so that it is never read half written.
# Its last act takes the task itself away, and with it the password that Windows holds for it.
function Get-PlacementTaskText {
    param([scriptblock]$Script, [string]$Node, [string]$File, [string]$Id)
    $name = $Node.Replace("'", "''")
    return @"
`$WarningPreference = 'SilentlyContinue'; `$VerbosePreference = 'SilentlyContinue'; `$ProgressPreference = 'SilentlyContinue'
`$said = @{ Nodes = @(); Error = '' }
try { `$said.Nodes = @(& { $Script } -Name '$name' 3>`$null 4>`$null 6>`$null) }
catch { `$said.Error = ("`$(`$_.Exception.Message)" -split "``r?``n")[0]; if (-not `$said.Error) { `$said.Error = 'no reason was given' } }
[System.IO.File]::WriteAllText('$File.new', (`$said | ConvertTo-Json -Compress))
[System.IO.File]::Move('$File.new', '$File')
Unregister-ScheduledTask -TaskName '$Id' -Confirm:`$false -ErrorAction SilentlyContinue
"@
}

# Runs on a node: takes away what an earlier run left there (a task of these that still works stops the new one), then
# makes the task and starts it. The password goes to Windows alone, for this one task, as an argument of a method: the
# log of Windows that notes the parameters of PowerShell's commands does not get to see it. The task has no time at which
# it starts by itself; its end time is there for Windows alone, which then removes a task that nobody took away.
$script:PlacementStartScript = {
    param([string]$Id, [string]$Encoded, [System.Management.Automation.PSCredential]$Account, [int]$Minutes, [string]$Prefix)
    foreach ($old in @(Get-ScheduledTask -TaskName "$Prefix*" -ErrorAction SilentlyContinue)) {
        if ("$($old.State)" -eq 'Running') { throw "the command of an earlier run still works on ${env:COMPUTERNAME}: try again when it has ended" }
        Unregister-ScheduledTask -TaskName $old.TaskName -Confirm:$false -ErrorAction Stop
    }
    Remove-Item -Path "C:\Windows\Temp\$Prefix*.json*" -Force -ErrorAction SilentlyContinue
    $service = New-Object -ComObject 'Schedule.Service'
    $service.Connect()
    $task = $service.NewTask(0)
    $task.Principal.RunLevel = 1
    $task.Settings.ExecutionTimeLimit = "PT$($Minutes + 1)M"
    $task.Settings.DeleteExpiredTaskAfter = 'PT0S'
    $time = $task.Triggers.Create(1)
    $time.StartBoundary = (Get-Date).AddDays(-1).ToString('s')
    $time.EndBoundary = (Get-Date).AddMinutes($Minutes + 5).ToString('s')
    $act = $task.Actions.Create(0)
    $act.Path = 'powershell.exe'
    $act.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $Encoded"
    $made = $service.GetFolder('\').RegisterTaskDefinition($Id, $task, 6, $Account.UserName, $Account.GetNetworkCredential().Password, 1)
    $null = $made.Run($null)
}

# Runs on a node: how the task is, and its answer, or '' while it works. The task is read first: one that ends between the
# two reads has written its answer by then.
$script:PlacementReadScript = {
    param([string]$Id, [string]$File)
    $look = @{ State = 'gone'; Result = ''; Answer = '' }
    $task = Get-ScheduledTask -TaskName $Id -ErrorAction SilentlyContinue
    if ($task) {
        $look.State = "$($task.State)"
        $look.Result = "$((Get-ScheduledTaskInfo -TaskName $Id -ErrorAction SilentlyContinue).LastTaskResult)"
    }
    if ([System.IO.File]::Exists($File)) { $look.Answer = [System.IO.File]::ReadAllText($File) }
    return $look
}

# Runs on a node: ends the task if it still works, and takes it and its files away. Returns the answer that it had written
# by then, or '': a command that ends right at the time limit has ended all the same.
$script:PlacementEndScript = {
    param([string]$Id, [string]$File)
    Stop-ScheduledTask -TaskName $Id -ErrorAction SilentlyContinue
    $answer = ''
    if ([System.IO.File]::Exists($File)) { $answer = [System.IO.File]::ReadAllText($File) }
    Unregister-ScheduledTask -TaskName $Id -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $File, "$File.new" -Force -ErrorAction SilentlyContinue
    if (Get-ScheduledTask -TaskName $Id -ErrorAction SilentlyContinue) { throw "the task $Id is still there" }
    return $answer
}

# The seconds that a clock has run.
function Get-PlacementSeconds {
    param([System.Diagnostics.Stopwatch]$Clock)
    return $Clock.Elapsed.TotalSeconds
}

# One look at the task. A look that fails is no answer (State 'unread'): the command goes on without this session. It
# gives up after half a minute, so that a node that does not answer cannot stretch the time that is set.
function Read-PlacementTask {
    param([string]$Via, [string]$Id, [string]$File)
    try { return (Invoke-ChapterTwoOnServer -Server $Via -Script $script:PlacementReadScript -Arguments @($Id, $File) -Seconds 30) }
    catch { return @{ State = 'unread'; Result = ''; Answer = '' } }
}

# Waits for the answer of the task: its text, or '' when the time is up. The time is that of a clock, not a count of
# looks. A task that two looks find not running and without an answer has died, or never ran: that is said at once.
function Wait-PlacementTask {
    param([string]$Via, [string]$Id, [string]$File)
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $dead = 0
    $told = 0
    while ((Get-PlacementSeconds -Clock $clock) -lt $script:PlacementMinutes * 60) {
        Start-Sleep -Seconds $script:PlacementSeconds
        $look = Read-PlacementTask -Via $Via -Id $Id -File $File
        if ("$($look.Answer)") { return "$($look.Answer)" }
        if (@('Running', 'Queued') -contains "$($look.State)") { $dead = 0 }
        elseif ("$($look.State)" -ne 'unread') { $dead++ }
        if ($dead -ge 2) { throw "the task for Microsoft's command does not run on $Via, and left no answer$(Get-PlacementResultText -Look $look)" }
        $minute = [int][math]::Floor((Get-PlacementSeconds -Clock $clock) / 60)
        if ($minute -le $told) { continue }
        $told = $minute
        $say = "Microsoft's command still works on $Via."
        if ("$($look.State)" -eq 'unread') { $say = "$Via could not be asked just now whether Microsoft's command still works. It is asked again." }
        Write-Line 'INFO' $say
    }
    return ''
}

# What Windows says of a task that ended, as the end of a sentence, or ''.
function Get-PlacementResultText {
    param($Look)
    if ("$($Look.Result)" -notmatch '\A\d{1,10}\z') { return '' }
    return (' (Windows: task {0}, result 0x{1:X})' -f "$($Look.State)".ToLowerInvariant(), [int64]"$($Look.Result)")
}

# Ends the task on the node and takes it away. Returns @{ Ended; Answer }: whether that was done (when it was not, a line
# says so), and the answer that the task had written by then, or ''.
function Complete-PlacementTask {
    param([string]$Via, [string]$Id, [string]$File)
    $with = @{ Server = $Via; Script = $script:PlacementEndScript; Arguments = @($Id, $File); Seconds = 60 }
    try { return @{ Ended = $true; Answer = "$(Invoke-ChapterTwoOnServer @with)" } }
    catch { $null = $_ }
    $said = "The task $Id could not be taken away on ${Via}. Windows removes it there by itself, at the latest " +
        "$($script:PlacementMinutes + 5) minutes after its start; until then Windows holds the password for it."
    Write-ChapterTwoWrapped -Status 'WARN' -Text $said
    return @{ Ended = $false; Answer = '' }
}

# Runs one of the two scripts above as a task on $Via, under the account that was typed. Returns the nodes that are in
# the VM placement after it, and throws with the reason when it failed or did not end in time. No node at all is no answer:
# the placement was not read.
function Invoke-PlacementTask {
    param([string]$Via, [string]$Node, [scriptblock]$Script, $Account)
    $id = "$script:PlacementTaskPrefix$([guid]::NewGuid().ToString('N').Substring(0, 12))"
    $file = "C:\Windows\Temp\$id.json"
    $text = Get-PlacementTaskText -Script $Script -Node $Node -File $file -Id $id
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($text))
    $minutes = [int][math]::Ceiling($script:PlacementMinutes)
    try {
        $with = @($id, $encoded, $Account, $minutes, $script:PlacementTaskPrefix)
        $null = Invoke-ChapterTwoOnServer -Server $Via -Script $script:PlacementStartScript -Arguments $with
        $answer = Wait-PlacementTask -Via $Via -Id $id -File $file
    }
    finally { $end = Complete-PlacementTask -Via $Via -Id $id -File $file }
    if (-not $answer) { $answer = $end.Answer }
    $late = "Microsoft's command did not end within $script:PlacementMinutes minutes"
    if (-not $answer -and $end.Ended) { throw "$late, and was ended" }
    if (-not $answer) { throw "$late, and could not be ended: it may still work on $Via" }
    $said = $answer | ConvertFrom-Json
    if ("$($said.Error)") { throw "$($said.Error)" }
    $nodes = @($said.Nodes | Where-Object { "$_" } | ForEach-Object { "$_" })
    if ($nodes.Count -eq 0) { throw "Microsoft's command ended, and the nodes of the VM placement could not be read after it" }
    return $nodes
}

# Takes a node out of the VM placement of Azure Local, so that no new VM is placed on it. Returns the nodes that are in
# the placement after it.
function Invoke-ChapterTwoPlacementOut {
    param([string]$Via, [string]$Node, $Account)
    return @(Invoke-PlacementTask -Via $Via -Node $Node -Script $script:PlacementOutScript -Account $Account)
}

# Puts a node into the VM placement of Azure Local again. Returns the nodes that are in the placement after it.
function Invoke-ChapterTwoPlacementIn {
    param([string]$Via, [string]$Node, $Account)
    return @(Invoke-PlacementTask -Via $Via -Node $Node -Script $script:PlacementInScript -Account $Account)
}
