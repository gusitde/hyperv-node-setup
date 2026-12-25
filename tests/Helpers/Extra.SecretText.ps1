# Where the code of the wizard gives a secret as text to a command or to a function. Windows can be told to write down what those
# are given (module logging): of a table or of a protected text it writes the kind alone, and what a method is given it does not
# write down. The code is read as syntax trees, nothing of it is run. The text of a secret comes from two places, the method
# PtrToStringBSTR and a member Password; a function that returns such a text is a place of its own, found by itself. ASCII only.

# The texts of the files below these folders: @{ path = text }.
function global:Get-HVSecretTexts {
    param([string[]]$Folders)
    $texts = @{}
    foreach ($folder in $Folders) {
        foreach ($file in [System.IO.Directory]::GetFiles($folder, '*.ps1', 'AllDirectories')) { $texts[$file] = [System.IO.File]::ReadAllText($file) }
    }
    return $texts
}

# The parts of the files that name a place of a secret: @{ File; Name; Node }, one for each function and for each statement that
# stands outside of the functions (a script that is sent to a server is one; its Name is '').
function global:Get-HVSecretParts {
    param([hashtable]$Texts, [string]$Pattern)
    $function = [System.Management.Automation.Language.FunctionDefinitionAst]
    foreach ($path in @($Texts.Keys | Where-Object { $Texts[$_] -match $Pattern })) {
        $tree = [System.Management.Automation.Language.Parser]::ParseInput($Texts[$path], [ref]$null, [ref]$null)
        $file = Split-Path -Leaf $path
        $own = @($tree.FindAll({ param($n) $n -is $function }, $true) | ForEach-Object { @{ File = $file; Name = $_.Name; Node = $_.Body } })
        $rest = @($tree.EndBlock.Statements | Where-Object { $_ -isnot $function } | ForEach-Object { @{ File = $file; Name = ''; Node = $_ } })
        $own + $rest | Where-Object { $_.Node.Extent.Text -match $Pattern }
    }
}

# True for a node that is the text of a secret by itself: $Names are the variables that hold one, $Functions return one.
function global:Test-HVSecretSource {
    param($Node, [string[]]$Names, [string[]]$Functions)
    $kind = $Node.GetType().Name
    if ($kind -eq 'CommandAst') { return ("$($Node.GetCommandName())" -in $Functions) }
    if ($kind -eq 'VariableExpressionAst') { return (-not $Node.Splatted -and $Node.VariablePath.UserPath -in $Names) }
    if ($kind -eq 'InvokeMemberExpressionAst') { return ("$($Node.Member)" -eq 'PtrToStringBSTR') }
    return ($kind -eq 'MemberExpressionAst' -and "$($Node.Member)" -eq 'Password')
}

# True for a node that makes something else of the text below it: a table or a script block that holds it, a comparison, a member of
# it (its length), and a command that is given it, which is looked at by itself.
function global:Test-HVSecretEnd {
    param($Node)
    $kind = $Node.GetType().Name
    if ($kind -in 'HashtableAst', 'ScriptBlockExpressionAst', 'CommandAst', 'MemberExpressionAst') { return $true }
    return ($kind -eq 'BinaryExpressionAst' -and "$($Node.Operator)" -notin 'Plus', 'Format', 'Join', 'Ireplace', 'Creplace', 'Isplit', 'Csplit')
}

# What a value holds: 'text' when the text of a secret goes into it as it is, 'table' when it is a table with one, else ''.
function global:Get-HVSecretKind {
    param($Value, [string[]]$Names, [string[]]$Functions)
    $kind = ''
    foreach ($node in @($Value.FindAll({ param($n) Test-HVSecretSource -Node $n -Names $Names -Functions $Functions }, $true))) {
        $end = $null
        for ($n = $node; -not $end -and -not [object]::ReferenceEquals($n, $Value); ) {
            $n = $n.Parent
            if (Test-HVSecretEnd -Node $n) { $end = $n }
        }
        if (-not $end) { return 'text' }
        if ($end -is [System.Management.Automation.Language.HashtableAst]) { $kind = 'table' }
    }
    return $kind
}

# The variables of one part that hold the text of a secret (text), and those that hold a table with one (table).
function global:Get-HVSecretNames {
    param($Part, [string[]]$Functions)
    $names = @{ text = @(); table = @(); '' = @() }
    $sets = @($Part.Node.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true))
    do {
        $before = $names.text.Count + $names.table.Count
        foreach ($set in $sets) {
            $kind = Get-HVSecretKind -Value $set.Right -Names $names.text -Functions $Functions
            $name = ("$($set.Left)" -replace '^\[[^\]]*\]', '').TrimStart('$')
            if ($name -notin $names[$kind]) { $names[$kind] += $name }
        }
    } while ($names.text.Count + $names.table.Count -gt $before)
    return $names
}

# The functions that return the text of a secret, by their names.
function global:Get-HVSecretFunctions {
    param([hashtable]$Texts)
    $known = @()
    do {
        $before = $known.Count
        $parts = @(Get-HVSecretParts -Texts $Texts -Pattern (Get-HVSecretPattern -Functions $known))
        foreach ($part in @($parts | Where-Object { $_.Name -and $_.Name -notin $known })) {
            $names = Get-HVSecretNames -Part $part -Functions $known
            $back = @($part.Node.FindAll({ param($n) $n -is [System.Management.Automation.Language.ReturnStatementAst] -and $n.Pipeline }, $true))
            $text = @($back | Where-Object { (Get-HVSecretKind -Value $_.Pipeline -Names $names.text -Functions $known) -eq 'text' })
            if ($text.Count -gt 0) { $known += $part.Name }
        }
    } while ($known.Count -gt $before)
    return $known
}

# What the text of a part must name before it is looked at: a place of a secret, or a function that returns one.
function global:Get-HVSecretPattern {
    param([string[]]$Functions)
    return ((@('PtrToStringBSTR', '\.Password\b') + @($Functions | Where-Object { $_ } | ForEach-Object { "\b$([regex]::Escape($_))\b" })) -join '|')
}

# True when a command is given the text of a secret: as a value, in a table that is spread over its parameters, or by the pipe.
function global:Test-HVSecretGiven {
    param($Command, $Names, [string[]]$Functions)
    foreach ($element in @($Command.CommandElements | Select-Object -Skip 1)) {
        if ($element -is [System.Management.Automation.Language.CommandParameterAst]) { $element = $element.Argument }
        if (-not $element) { continue }
        $spread = $element -is [System.Management.Automation.Language.VariableExpressionAst] -and $element.Splatted
        if ($spread -and $element.VariablePath.UserPath -in $Names.table) { return $true }
        if ((Get-HVSecretKind -Value $element -Names $Names.text -Functions $Functions) -eq 'text') { return $true }
    }
    $line = $Command.Parent
    if ($line -isnot [System.Management.Automation.Language.PipelineAst]) { return $false }
    $first = $line.PipelineElements[0]
    if ([object]::ReferenceEquals($first, $Command)) { return $false }
    return ((Get-HVSecretKind -Value $first -Names $Names.text -Functions $Functions) -eq 'text')
}

# Every command that is given a secret as text, as "file: command", sorted. $Texts: @{ name = text of the file }.
function global:Get-HVSecretFaults {
    param([hashtable]$Texts)
    $known = @(Get-HVSecretFunctions -Texts $Texts)
    $faults = foreach ($part in @(Get-HVSecretParts -Texts $Texts -Pattern (Get-HVSecretPattern -Functions $known))) {
        $names = Get-HVSecretNames -Part $part -Functions $known
        $all = @($part.Node.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))
        @($all | Where-Object { Test-HVSecretGiven -Command $_ -Names $names -Functions $known } | ForEach-Object { "$($part.File): $($_.GetCommandName())" })
    }
    return @($faults | Sort-Object -Unique)
}
