# Another window of the wizard on the same folder: what task 9.2 saves there while a task of steps 9 to 14 works in this one,
# and what the parameters file then holds of the servers. The two functions use the product's own functions of the test file
# that calls them. Fictional names only. ASCII only.

# What task 9.2 in the other window saves: the plan with these servers, in this order, and the notes that go with them.
function global:Set-HVOtherWindow {
    param([int[]]$Numbers)
    $servers = @($Numbers | ForEach-Object { [ordered]@{ name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" } })
    for ($i = 0; $i -lt $servers.Count; $i++) { $servers[$i].order = $i + 1 }
    $sections = [ordered]@{ servers = $servers }
    $notes = Get-ParametersMovedNotes -File (Read-ChapterTwoParameters) -Servers $servers
    foreach ($name in @($notes.Keys)) { $sections[$name] = $notes[$name] }
    Save-ChapterTwoParameters -Sections $sections
}

# The other window saves its plan once, at the moment at which a mock calls this: $global:HVSwap holds the servers.
function global:Invoke-HVOtherWindow {
    if (-not $global:HVSwap) { return }
    $numbers = $global:HVSwap
    $global:HVSwap = $null
    Set-HVOtherWindow -Numbers $numbers
}

# The sign that a window holds while it writes the file $Path: end it with .Dispose().
function global:New-HVSign {
    param([string]$Path)
    $how = @("$Path.lock", [System.IO.FileMode]'OpenOrCreate', [System.IO.FileAccess]'ReadWrite', [System.IO.FileShare]'None', 1,
        [System.IO.FileOptions]'DeleteOnClose')
    return (New-Object System.IO.FileStream $how)
}

# The other window writes the parameters file right now: a second session holds the sign of the file, puts $Text in its place
# a moment later and lets go. This returns when it holds the sign; Stop-HVOtherWriter waits for its end.
function global:Start-HVOtherWriter {
    param([string]$Path, [string]$Text, [int]$Milliseconds = 300)
    $held = New-Object System.Threading.ManualResetEvent($false)
    $shell = [powershell]::Create()
    $null = $shell.AddScript({
            param($Path, $Text, $Milliseconds, $Held, $Sign)
            $sign = & ([scriptblock]::Create($Sign)) $Path
            $null = $Held.Set()
            [System.Threading.Thread]::Sleep($Milliseconds)
            [System.IO.File]::WriteAllText($Path, $Text)
            $sign.Dispose()
        }).AddArgument($Path).AddArgument($Text).AddArgument($Milliseconds).AddArgument($held).AddArgument("${function:New-HVSign}")
    $other = @{ Shell = $shell; Run = $shell.BeginInvoke() }
    if (-not $held.WaitOne(20000)) { throw 'the other window did not get the sign' }
    return $other
}
# The other window wants to write at this moment, and waits when this one holds the sign: a second session tries until it gets the
# sign, and puts $Text in its place at once. This returns when it has written, or has seen that it must wait.
function global:Start-HVOtherWaiter {
    param([string]$Path, [string]$Text)
    $tried = New-Object System.Threading.ManualResetEvent($false)
    $shell = [powershell]::Create()
    $null = $shell.AddScript({
            param($Path, $Text, $Tried, $How)
            $open = { try { & ([scriptblock]::Create($How)) $Path } catch { $null = $Tried.Set(); [System.Threading.Thread]::Sleep(5) } }
            for ($i = 0; $i -lt 2000 -and -not $mine; $i++) { $mine = & $open }
            if ($mine) { [System.IO.File]::WriteAllText($Path, $Text); $mine.Dispose() }
            $null = $Tried.Set()
        }).AddArgument($Path).AddArgument($Text).AddArgument($tried).AddArgument("${function:New-HVSign}")
    $other = @{ Shell = $shell; Run = $shell.BeginInvoke() }
    if (-not $tried.WaitOne(20000)) { throw 'the other window did not try to write' }
    return $other
}
function global:Stop-HVOtherWriter {
    $null = $global:HVOther.Shell.EndInvoke($global:HVOther.Run)
    $global:HVOther.Shell.Dispose()
}

# The lists of the notes as one text: what each holds for server 1 and for server 2 of the plan.
function global:Get-HVNotesText {
    $file = Read-ChapterTwoParameters
    $lists = @($file.prepare.namesToday, $file.install.bootDisks, $file.install.readBefore, $file.install.started, $file.install.done)
    return (@($lists | ForEach-Object { "$($_.'1')+$($_.'2')" }) -join '|')
}
