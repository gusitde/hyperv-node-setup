# The stand-in world of phase 5, part 10: the audit of the product against the world. ASCII only.
#
# Get-HVMoveAudit reads the code of phase 5 (HyperVNode/Move and HyperVNode/Phases/Move*.ps1) without running it and lists:
#   - every command it calls that the module does not define itself (a stub of the world or a real command), with the parameters
#     that are written out in the call (a splatted call is not seen here: the runs of World.MoveFit prove those);
#   - the parameters that the stub or the real command does not have (a call with such a parameter would fail on a server);
#   - the commands that no stub and no real command stands for;
#   - the commands that open a remote session (phase 5 opens none).

$global:HVMoveCommon = @('Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ErrorVariable', 'WarningVariable',
    'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable', 'WhatIf', 'Confirm')
$global:HVMoveRemote = @('Invoke-Command', 'New-PSSession', 'Enter-PSSession', 'Import-PSSession', 'Invoke-CimMethod', 'New-CimSession')

# The files of phase 5 in the module.
function global:Get-HVMoveCodeFiles {
    $module = Join-Path $global:HVRoot 'HyperVNode'
    $all = @(& $global:RealGetChildItem -LiteralPath $module -Recurse -Filter '*.ps1')
    return @($all | Where-Object { $_.DirectoryName -like '*Move' -or $_.Name -like 'Move*.ps1' })
}

# The names of every function that the module defines.
function global:Get-HVMoveOwnFunctions {
    $names = @{}
    $kind = [System.Management.Automation.Language.FunctionDefinitionAst]
    foreach ($f in @(& $global:RealGetChildItem -LiteralPath (Join-Path $global:HVRoot 'HyperVNode') -Recurse -Filter '*.ps1')) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
        foreach ($fn in $ast.FindAll({ param($n) $n -is $kind }, $true)) { $names[$fn.Name] = $true }
    }
    return $names
}

# The parameter names written out in one call.
function global:Get-HVMoveWrittenParams {
    param($Call)
    $kind = [System.Management.Automation.Language.CommandParameterAst]
    return @($Call.CommandElements | Where-Object { $_ -is $kind } | ForEach-Object { $_.ParameterName })
}

# Command name -> the parameter names written out in its calls (every call of every file of phase 5).
function global:Get-HVMoveCalledCommands {
    param($Own)
    $called = @{}
    $kind = [System.Management.Automation.Language.CommandAst]
    foreach ($f in (Get-HVMoveCodeFiles)) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
        foreach ($c in $ast.FindAll({ param($n) $n -is $kind }, $true)) {
            $name = $c.GetCommandName()
            if (-not $name -or $Own.ContainsKey($name)) { continue }
            if (-not $called[$name]) { $called[$name] = @{} }
            foreach ($p in (Get-HVMoveWrittenParams -Call $c)) { $called[$name][$p] = $true }
        }
    }
    return $called
}

# The parameters of a call that the command does not know (a short form is accepted when it is unique, as PowerShell does).
function global:Get-HVMoveUnknownParams {
    param($Command, $Written)
    $known = @($Command.Parameters.Keys) + @($Command.Parameters.Values | ForEach-Object { $_.Aliases })
    $bad = @()
    foreach ($p in @($Written.Keys)) {
        if ($global:HVMoveCommon -contains $p) { continue }
        if (@($known | Where-Object { $_ -like "$p*" }).Count -eq 0) { $bad += $p }
    }
    return $bad
}

# Every call of Invoke-CimMethod in the code of phase 5 as "<function>:<method>", the method as written ('?' when it is not a plain
# word). Phase 5 calls one method of Hyper-V's WMI service: DestroySystem, in Invoke-MovePlannedDestroy (Move/CopyUndo.ps1).
function global:Get-HVMoveCimMethods {
    $out = @()
    foreach ($f in (Get-HVMoveCodeFiles)) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
        $calls = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Invoke-CimMethod' }, $true))
        foreach ($c in $calls) { $out += "$(Get-HVMoveOuterFunction -Node $c):$(Get-HVMoveParamText -Call $c -Name 'MethodName')" }
    }
    return $out
}

# The name of the function that holds a node of a syntax tree, or ''.
function global:Get-HVMoveOuterFunction {
    param($Node)
    for ($n = $Node.Parent; $n; $n = $n.Parent) { if ($n -is [System.Management.Automation.Language.FunctionDefinitionAst]) { return $n.Name } }
    return ''
}

# The value of a parameter of one call when it is a plain word or a constant text, else '?'.
function global:Get-HVMoveParamText {
    param($Call, [string]$Name)
    $els = @($Call.CommandElements)
    for ($i = 0; $i -lt $els.Count - 1; $i++) {
        if ($els[$i] -isnot [System.Management.Automation.Language.CommandParameterAst] -or $els[$i].ParameterName -ne $Name) { continue }
        if ($els[$i + 1] -is [System.Management.Automation.Language.StringConstantExpressionAst]) { return $els[$i + 1].Value }
    }
    return '?'
}

# The audit: @{ Called = name -> parameters; Unknown = "Command -Parameter" lines; Missing = commands nothing stands for; Remote = remote commands }.
function global:Get-HVMoveAudit {
    $called = Get-HVMoveCalledCommands -Own (Get-HVMoveOwnFunctions)
    $audit = @{ Called = $called; Unknown = @(); Missing = @(); Remote = @() }
    foreach ($name in @($called.Keys | Sort-Object)) {
        if ($global:HVMoveRemote -contains $name) { $audit.Remote += $name }
        $cmd = & $global:RealGetCommand -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $cmd) { $audit.Missing += $name; continue }
        $audit.Unknown += @(Get-HVMoveUnknownParams -Command $cmd -Written $called[$name] | ForEach-Object { "$name -$_" })
    }
    return $audit
}
