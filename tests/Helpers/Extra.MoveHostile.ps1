# The stand-in world of step 5, the part of the tests with hostile and old things (key: hostile-and-old). ASCII only: a special character
# is built from its number. Nothing here runs a hostile text; the product gets it as the name of a VM, a switch, a role, a volume or a node.
#   Install-HVMocksExtraFlowMove   the faked steps of the first page (Install-HVMocksExtraFlow) and a fake of step 5
#   Get-HVHostileNames             label -> a name of a hostile kind (the table of the tests)
#   Get-HVCommandLines             the Command lines that the tasks printed (the text after "Command: ")
#   Install-HVNoRemote             mocks that fail when the product opens a remote session (call count REMOTE)
#   Initialize-HVHostile           a move world with the real printing, the remote guard, a proof for the cluster and yes to every question
#   Add-HVHostileVm                the one VM of a test: a name that the test chooses, on this server or on azl-n1, with a role named by the test
#   Invoke-HVHostileRun            one run of step 5 with the typed choices and the keys of the marking; returns its snapshot
#   Get-HVUnsafeLines              the console lines that hold a control character or a character that reorders or hides text
#   Get-HVCleanName                a name as the console shows it: each such character is a question mark
#   Get-HVCommandTree              the syntax tree of a Command line (never run): commands, variables, strings

# The steps of the first page are faked (Install-HVMocksExtraFlow), and so are step 5, step 6 and the storage page: each records
# its call and gives the code set with Set-HVFakeCode '<its function>' n. Call it after Install-HVMocks.
function global:Install-HVMocksExtraFlowMove {
    Install-HVMocksExtraFlow
    Mock Invoke-PhaseMove { Add-HVCall 'Invoke-PhaseMove'; [int]$global:HVFakeCodes['Invoke-PhaseMove'] }
    Mock Invoke-PhaseMigration { Add-HVCall 'Invoke-PhaseMigration'; [int]$global:HVFakeCodes['Invoke-PhaseMigration'] }
    Mock Invoke-StoragePage { Add-HVCall 'Invoke-StoragePage'; [int]$global:HVFakeCodes['Invoke-StoragePage'] }
}

# The kinds of hostile name of the tests. Each is a name that a VM, a switch, a cluster role, a volume or a node could carry.
function global:Get-HVHostileNames {
    $names = [ordered]@{}
    $names['a quote and a command'] = "x'; Remove-Item C:\ -Recurse #"
    $names['a control character'] = 'ab' + [char]0x1B + '[2J' + [char]0x07 + 'cd'
    $names['a carriage return'] = 'ab' + [char]0x0D + 'FAKE'
    $names['a reordering character'] = 'VM' + [char]0x202E + 'LIAF' + [char]0x2066
    $names['a parent path'] = '..\..\x'
    $names['a device name'] = 'CON'
    $names['200 characters'] = ('a' * 200)
    $names['a curved quote'] = 'O' + [char]0x2019 + 'Brien' + [char]0x2018 + '; calc'
    $names['a subexpression'] = 'x$(Start-Process calc)y'
    return $names
}

# The Command lines of the tasks in the console text: what stands after "Command: " (a task prints one line each).
function global:Get-HVCommandLines {
    $lines = @()
    foreach ($entry in @($global:HVConsole)) {
        foreach ($line in ("$entry" -split "`n")) { if ($line -match '^\s+Command: (.*)$') { $lines += $Matches[1] } }
    }
    return @($lines)
}

# Mocks that fail when the product opens a remote session: step 5 uses none. Each call is counted as REMOTE, so a test reads
# Get-HVCallCount 'REMOTE' and does not depend on how the product handles the error. (Invoke-Expression is searched for in the code text.)
function global:Install-HVNoRemote {
    foreach ($name in 'Invoke-Command', 'New-PSSession', 'Enter-PSSession') {
        Mock $name { Add-HVCall 'REMOTE'; throw 'step 5 opens no remote session and runs no text' }
    }
}

# A move world for the tests of this key: the real printing (what the console would show), the remote guard, the proof of the path for the
# cluster (care proven), yes to every question that is left, a console that reads keys. Returns the settings of the run.
function global:Initialize-HVHostile {
    param([hashtable]$Extra = @{})
    Initialize-HVMoveTest
    Install-HVMocksRealPrinting
    Install-HVNoRemote
    $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(); error = '' }
    Set-HVDefaultAnswer 'yes'
    $global:HVCanReadKey = $true
    return (New-HVCfg -Extra (@{ ClusterName = 'AZL-OLD' } + $Extra))
}

# The one VM of a test: nothing else stands on the nodes azl-n1 and azl-n2, no folder either (the Azure Local VM on azl-n3 is never movable). The VM
# is made with a plain name and then named as the test wants, so that its folders and files stay plain. -Where 'host' or 'azl-n1';
# -Role names the cluster role of a VM on a node (default: the role carries the VM's name).
function global:Add-HVHostileVm {
    param($W, [string]$Name, [string]$Where = 'azl-n1', [string]$Role = '', [string]$State = 'Running', [object[]]$Cards = $null)
    foreach ($fqdn in 'azl-n1.corp.example', 'azl-n2.corp.example') { $W.Nodes[$fqdn].VMs = @(); (Get-HVMoveFolders -Where $fqdn).Clear() }
    $dir = $(if ($Where -eq 'host') { 'V:\Hyper-V' } else { 'C:\ClusterStorage\Volume1' })
    $vm = New-HVMoveVm -Name 'HOSTILE-VM' -Dir $dir -State $State -Cards $Cards
    $vm.Name = $Name
    $null = Add-HVMoveVm -W $W -Where $Where -Vm $vm
    if ($Role -and $Where -ne 'host') { Add-HVMoveRole -W $W -Vm $vm -Node $Where -Group $Role }
    return $vm
}

# One run of step 5: the typed choices (the step page, then the questions) and the keys of the marking. Returns @{ Code; Console; Calls;
# Commands; Changes; Remote }: the exit code, the console text, the changing and cluster commands with their arguments, the Command
# lines of the tasks, the changing commands in the call log, and how often a remote session was tried. The run starts with an empty log.
function global:Invoke-HVHostileRun {
    param($Cfg, [string[]]$Answers, [string[]]$Keys = @('1', 'Enter'))
    Clear-HVRun
    $global:HVWorld.MoveCalls.Clear()
    Set-HVKeys $Keys
    Set-HVAnswers $Answers
    $code = Get-HVExit (Invoke-PhaseMove -Cfg $Cfg)
    return @{ Code = $code; Console = @($global:HVConsole | ForEach-Object { "$_" }); Calls = @($global:HVWorld.MoveCalls)
        Commands = @(Get-HVCommandLines); Changes = @(Get-HVChangeCalls); Remote = (Get-HVCallCount 'REMOTE') }
}

# The console lines that hold a control character (all but the line feed that a table is made of) or a character that reorders or hides text.
function global:Get-HVUnsafeLines {
    param([object[]]$Console)
    # A table is kept as one text with its line ends. A carriage return before a line feed is such a line end, and no part of a name;
    # a carriage return anywhere else is a control character.
    $unsafe = '[\x00-\x09\x0B-\x1F\x7F-\x9F\u00AD\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]'
    return @($Console | Where-Object { ("$_" -replace "`r`n", "`n") -match $unsafe })
}

# A name as the console shows it: a control character and a character that reorders or hides text are a question mark.
function global:Get-HVCleanName {
    param([string]$Name)
    return ($Name -replace '[\x00-\x1F\x7F-\x9F\u00AD\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]', '?')
}

# The syntax tree of a Command line, read and never run: @{ Errors; Commands (upper case names); Variables (lower case); Expandable
# (a string with $ or a sub-expression in it); Strings (the values of the single-quoted constants) }.
function global:Get-HVCommandTree {
    param([string]$Text)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
    $all = @($ast.FindAll({ param($a) $true }, $true))
    $found = @($all | Where-Object { $_ -is [System.Management.Automation.Language.CommandAst] })
    $commands = @($found | ForEach-Object { "$($_.GetCommandName())".ToUpperInvariant() })
    $names = @($all | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] })
    $vars = @($names | ForEach-Object { "$($_.VariablePath.UserPath)".ToLowerInvariant() })
    $expand = @($all | Where-Object { $_ -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -or
            $_ -is [System.Management.Automation.Language.SubExpressionAst] })
    $strings = @($all | Where-Object { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
            $_.StringConstantType -eq 'SingleQuoted' } | ForEach-Object { "$($_.Value)" })
    return @{ Errors = @($errors); Commands = $commands; Variables = $vars; Expandable = $expand; Strings = $strings }
}

# The value that follows a parameter of a command in a Command line, read from the syntax tree (never run): the text of a quoted constant,
# or '<not a constant>' for anything else. One entry for each time the command stands in the line.
function global:Get-HVParameterValues {
    param([string]$Text, [string]$Command, [string]$Parameter)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
    $found = @()
    $commands = @($ast.FindAll({ param($a) $a -is [System.Management.Automation.Language.CommandAst] }, $true))
    foreach ($c in @($commands | Where-Object { "$($_.GetCommandName())" -eq $Command })) {
        $elements = @($c.CommandElements)
        for ($i = 0; $i -lt $elements.Count - 1; $i++) {
            $isIt = ($elements[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and $elements[$i].ParameterName -eq $Parameter)
            if (-not $isIt) { continue }
            $next = $elements[$i + 1]
            if ($next -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $found += "$($next.Value)" }
            else { $found += '<not a constant>' }
        }
    }
    return @($found)
}

# The syntax trees of the files of step 5 (the engine in Move/ and the flows in Phases/Move*.ps1); never run.
function global:Get-HVMoveTrees {
    $files = @(Get-HVSourceFiles | Where-Object { $_ -match '[\\/]Move[\\/]' -or $_ -match '[\\/]Phases[\\/]Move[^\\/]*\.ps1$' })
    return @($files | ForEach-Object { [System.Management.Automation.Language.Parser]::ParseFile($_, [ref]$null, [ref]$null) })
}

# The names of the functions that the wizard defines anywhere (so that what is left over in a file is a command of Windows or of PowerShell).
function global:Get-HVDefinedFunctions {
    $names = @()
    foreach ($file in @(Get-HVSourceFiles)) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
        $names += @($ast.FindAll({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
    }
    return @($names)
}

# Every command that the trees call: the CommandAst nodes.
function global:Get-HVCommandNodes {
    param($Trees)
    return @($Trees | ForEach-Object { $_.FindAll({ param($a) $a -is [System.Management.Automation.Language.CommandAst] }, $true) })
}

# A record written as text, as an attacker could write it: any proof (a table, $null for none, 'default' for the proof of the cluster of the
# tests), any entries, any computer, a repairUnsafe note. Every character that is no ASCII is written as its \uXXXX escape, so that a
# character that reorders text really reaches the file. Returns the path.
function global:Set-HVForgedRecord {
    param($Moves = @(), $Proof = 'default', [string]$Computer = '', $Repair = $null)
    if (-not $Computer) { $Computer = "$env:COMPUTERNAME" }
    if ($Proof -is [string] -and $Proof -eq 'default') {
        $Proof = [ordered]@{ cluster = 'AZL-OLD'; node = 'azl-n1.corp.example'; at = '2026-12-08 10:00:00'; care = 'proven'; careWhy = ''
            clustered = [ordered]@{ ids = @(); error = '' } }
    }
    $record = [ordered]@{ _note = 'forged'; _computer = $Computer; proof = $Proof; repairUnsafe = $Repair; moves = @($Moves) }
    $json = ConvertTo-Json -InputObject $record -Depth 8
    $json = [regex]::Replace($json, '[^\x00-\x7F]', { param($m) '\u' + ([int][char]$m.Value).ToString('x4') })
    return (Set-HVMoveRecord -Text $json)
}

# The bytes of the record file (or $null when it is not there): a test compares them before and after a run.
function global:Get-HVRecordBytes {
    $path = Get-HVMoveRecordPath
    if (-not [System.IO.File]::Exists($path)) { return $null }
    return [System.IO.File]::ReadAllBytes($path)
}

# True when two byte lists are the same (both $null counts as the same).
function global:Test-HVSameBytes {
    param($A, $B)
    if ($null -eq $A -or $null -eq $B) { return ($null -eq $A -and $null -eq $B) }
    return ([System.Convert]::ToBase64String($A) -ceq [System.Convert]::ToBase64String($B))
}

# The only VM of a test (APP-NEW01) on this server ('host') or on azl-n1, and its entry of the record: -Way and -Result as the record writes them
# (a move to this server came from azl-n1, any other from this server), -FromFolder the folder the entry names, -Group the role facts of the
# entry (New-HVMoveGroupEntry) or $null.
function global:New-HVRecordVm {
    param([string]$Where, [string]$Way, [string]$Result, $FromFolder = '', $Group = $null)
    $vm = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where $Where
    $from = $(if ($Way -eq 'to this server') { 'AZL-N1' } else { 'HV-NODE-01' })
    $entry = New-HVMoveEntry -Vm $vm -Way $Way -Result $Result -From $from -To 'X' -FromFolder '' -Group $Group
    $entry.fromFolder = $FromFolder
    return $entry
}

# An entry of the record as the product writes it, to be forged field by field: -Set is a table of the fields to change.
function global:New-HVForgedEntry {
    param([hashtable]$Set = @{})
    $entry = [ordered]@{ at = '2026-12-08 10:30'; vm = 'APP-NEW01'; id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'; way = 'to this server'
        from = 'AZL-N1'; to = 'HV-NODE-01'; folder = 'V:\Hyper-V\APP-NEW01'; fromFolder = 'C:\ClusterStorage\Volume1\APP-NEW01'; state = 'Running'
        startAction = 'StartIfRunning'; live = ''; group = $null; cards = @(); result = 'moved'; note = ''; seconds = 60; net = 'answered'; care = ''
        careWhy = ''; clustered = $null }
    foreach ($key in $Set.Keys) { $entry[$key] = $Set[$key] }
    return $entry
}
