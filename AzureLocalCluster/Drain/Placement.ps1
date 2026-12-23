# The VM placement of Azure Local: how step 11 takes a node out of it and puts it back. Microsoft's commands for it
# (Remove-MocPhysicalNode, New-MocPhysicalNode) go on from the node they run on to the node they name, with commands
# and with files. The remote session of this wizard may not do that: Windows lets nobody go on to a third server with
# the sign-in of such a session. Measured on a real system on 23 December 2026: the command that takes a node out then
# ended with "Access is denied" and left Microsoft's services on the node, and the command that puts it back waited
# without an end for a file that those services held. So each command runs here with a full sign-in: the person types
# the password of an account that is an administrator of both nodes, the command runs under it as a task of Windows that
# starts once, and the task and its file are taken away again. The wizard waits for its end, never longer than the time
# below, and Ctrl+C ends the wait and the task.

# How long the command may take at most, in minutes, and every how many seconds its end is looked for. Measured: a node
# is out after one and a half minutes, and back after three.
$script:PlacementMinutes = 20
$script:PlacementSeconds = 5

# Runs on a node of the cluster, in the task: takes the node out. Returns the nodes that are in the placement after it.
$script:PlacementOutScript = {
    param([string]$Name)
    Import-Module -Name Moc -DisableNameChecking -Verbose:$false -ErrorAction Stop
    $null = Remove-MocPhysicalNode -nodeName $Name -ErrorAction Stop
    @((Get-MocNode -Location (Get-MocConfig).cloudLocation).Name | ForEach-Object { "$_" })
}

# Runs on a node of the cluster, in the task: puts the node back, unless it is in the placement. Services of Microsoft's
# that an earlier try left on the node hold files that the way back must write: that try is brought to its end first.
$script:PlacementInScript = {
    param([string]$Name)
    Import-Module -Name Moc -DisableNameChecking -Verbose:$false -ErrorAction Stop
    $now = @((Get-MocNode -Location (Get-MocConfig).cloudLocation).Name | ForEach-Object { "$_" })
    if ($now -contains $Name) { return $now }
    $look = { @(Get-Service -Name 'wssdagent', 'mochostagent', 'wssdcloudagent' -ErrorAction SilentlyContinue).Count }
    $left = Invoke-Command -ComputerName $Name -ScriptBlock $look -ErrorAction Stop
    if ([int]$left -gt 0) { $null = Remove-MocPhysicalNode -nodeName $Name -ErrorAction Stop }
    $null = New-MocPhysicalNode -nodeName $Name -ErrorAction Stop
    @((Get-MocNode -Location (Get-MocConfig).cloudLocation).Name | ForEach-Object { "$_" })
}

# The text that the task runs: the script with the name of the node, quiet, and its answer in a file: the nodes of the
# placement, or the first line of what went wrong. The file gets its name last, so that it is never read half written.
function Get-PlacementTaskText {
    param([scriptblock]$Script, [string]$Node, [string]$File)
    $name = $Node.Replace("'", "''")
    return @"
`$WarningPreference = 'SilentlyContinue'; `$VerbosePreference = 'SilentlyContinue'; `$ProgressPreference = 'SilentlyContinue'
`$said = @{ Nodes = @(); Error = '' }
try { `$said.Nodes = @(& { $Script } -Name '$name' 3>`$null 4>`$null 6>`$null) }
catch { `$said.Error = ("`$(`$_.Exception.Message)" -split "``r?``n")[0]; if (-not `$said.Error) { `$said.Error = 'no reason was given' } }
[System.IO.File]::WriteAllText('$File.new', (`$said | ConvertTo-Json -Compress))
[System.IO.File]::Move('$File.new', '$File')
"@
}

# Runs on a node: makes the task and starts it. The password goes to Windows alone, for this one task.
$script:PlacementStartScript = {
    param([string]$Id, [string]$Encoded, [System.Management.Automation.PSCredential]$Account)
    $run = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $Encoded"
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $run
    $who = @{ User = $Account.UserName; Password = $Account.GetNetworkCredential().Password; RunLevel = 'Highest' }
    $null = Register-ScheduledTask -TaskName $Id -Action $action @who -ErrorAction Stop
    Start-ScheduledTask -TaskName $Id -ErrorAction Stop
}

# Runs on a node: the answer of the task, or '' while it works.
$script:PlacementReadScript = {
    param([string]$File)
    if ([System.IO.File]::Exists($File)) { return [System.IO.File]::ReadAllText($File) }
    return ''
}

# Runs on a node: ends the task if it still works, and takes it and its files away.
$script:PlacementEndScript = {
    param([string]$Id, [string]$File)
    Stop-ScheduledTask -TaskName $Id -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $Id -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $File, "$File.new" -Force -ErrorAction SilentlyContinue
    if (Get-ScheduledTask -TaskName $Id -ErrorAction SilentlyContinue) { throw "the task $Id is still there" }
}

# Waits for the answer of the task: its text, or '' when the time is up. A look that fails is no answer: the next one
# asks again, for the command goes on without this session.
function Wait-PlacementTask {
    param([string]$Via, [string]$File)
    $tries = [int][math]::Ceiling($script:PlacementMinutes * 60 / $script:PlacementSeconds)
    for ($try = 1; $try -le $tries; $try++) {
        Start-Sleep -Seconds $script:PlacementSeconds
        try { $said = "$(Invoke-ChapterTwoOnServer -Server $Via -Script $script:PlacementReadScript -Arguments @($File))" }
        catch { $said = '' }
        if ($said) { return $said }
        if ($try * $script:PlacementSeconds % 60 -eq 0) { Write-Line 'INFO' "Microsoft's command still works on $Via." }
    }
    return ''
}

# Runs one of the two scripts above as a task on $Via, under the account that was typed. Returns the nodes that are in
# the VM placement after it, and throws with the reason when it failed or did not end in time.
function Invoke-PlacementTask {
    param([string]$Via, [string]$Node, [scriptblock]$Script, $Account)
    $id = "HyperV-Node-Setup-$([guid]::NewGuid().ToString('N').Substring(0, 12))"
    $file = "C:\Windows\Temp\$id.json"
    $text = Get-PlacementTaskText -Script $Script -Node $Node -File $file
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($text))
    try {
        $null = Invoke-ChapterTwoOnServer -Server $Via -Script $script:PlacementStartScript -Arguments @($id, $encoded, $Account)
        $answer = Wait-PlacementTask -Via $Via -File $file
    }
    finally {
        try { $null = Invoke-ChapterTwoOnServer -Server $Via -Script $script:PlacementEndScript -Arguments @($id, $file) }
        catch { Write-ChapterTwoWrapped -Status 'WARN' -Text "The task $id could not be taken away on ${Via}: remove it there in Task Scheduler." }
    }
    if (-not $answer) { throw "Microsoft's command did not end within $script:PlacementMinutes minutes, and was ended" }
    $said = $answer | ConvertFrom-Json
    if ("$($said.Error)") { throw "$($said.Error)" }
    return @($said.Nodes | ForEach-Object { "$_" })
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
