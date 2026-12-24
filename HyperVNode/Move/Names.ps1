# Names, ids and paths that step 5 takes from outside: a VM says how it is called, the record of the
# moves says where a VM came from. They decide where the files of a VM go, so each is checked before
# it is used. What does not fit is never used: the flow then works without it.

# True when a name is a device name of Windows (CON, PRN, AUX, NUL, COM1 to COM9, LPT1 to LPT9), with
# or without an extension: Windows opens the device then, not a file or a folder of that name.
function Test-MoveDeviceName {
    param([string]$Name)
    $base = ("$Name" -split '\.')[0].TrimEnd(' ')
    return ($base -match '\A(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])\z')
}

# The id of a VM in the one way the wizard writes it (lower case, with hyphens), or '' when the text
# is no GUID.
function ConvertTo-MoveId {
    param([string]$Id)
    $guid = [guid]::Empty
    if (-not [guid]::TryParse("$Id".Trim(), [ref]$guid)) { return '' }
    return $guid.ToString()
}

# True when the text parses as a GUID. A VM is always taken by its id, never by its name: names repeat.
function Test-MoveId {
    param([string]$Id)
    return ((ConvertTo-MoveId -Id $Id) -ne '')
}

# The name of the folder that a VM gets at its destination: its own name when that is a plain folder
# name (letters, digits, space, dot, underscore, parentheses and hyphen; at most 80 characters; a
# letter or a digit first; no dot or space last; no device name of Windows), otherwise its id.
# Compared with regard to case, as Test-ComputerName does. '' when the id is no GUID either.
function Get-MoveFolderName {
    param([string]$Name, [string]$Id)
    $plain = ("$Name" -cmatch '\A[A-Za-z0-9][A-Za-z0-9 ._()-]{0,79}\z')
    if ($plain -and "$Name" -notmatch '[. ]\z' -and -not (Test-MoveDeviceName -Name $Name)) { return "$Name" }
    return (ConvertTo-MoveId -Id $Id)
}

# True when a text is a folder path that may be used: a drive path (X:\folder ...) of at most 240
# characters, without a control character or a character that hides or reorders text, without one of
# < > " | ? * and without a forward slash (Windows reads it as a separator), with a colon only after
# the drive letter, and with parts that are neither empty, nor . or .., nor a device name of
# Windows, and that do not end in a dot or a space (Windows drops those, so two texts would name one
# folder). It says nothing about where the folder is: the caller checks that it lies where it may.
function Test-MoveFolderPath {
    param([string]$Path)
    $text = "$Path"
    if ($text.Length -gt 240 -or $text -cnotmatch '\A[A-Za-z]:\\[^\\]') { return $false }
    if ($text -cne (ConvertTo-ShownText $text) -or $text -match '[<>"|?*/]' -or $text.IndexOf([char]':', 2) -ge 0) { return $false }
    foreach ($part in @($text.Substring(3).TrimEnd('\') -split '\\')) {
        if ($part -eq '' -or $part -match '\A\.{1,2}\z' -or $part -match '[. ]\z' -or (Test-MoveDeviceName -Name $part)) { return $false }
    }
    return $true
}

# True when a folder path lies inside another folder (compared without regard to case): the folder
# itself does not count. Both are paths that Test-MoveFolderPath took.
function Test-MoveFolderUnder {
    param([string]$Path, [string]$Root)
    $base = "$Root".TrimEnd('\')
    if (-not $base) { return $false }
    return "$Path".StartsWith($base + '\', [System.StringComparison]::OrdinalIgnoreCase) -and "$Path".Length -gt ($base.Length + 1)
}

# The folder above a folder path, by its text alone (no drive needs to be there): X:\a\b gives X:\a,
# X:\a gives X:\ and \\server\C$\a gives \\server\C$. '' when the path has no folder above it.
function Get-MoveParentPath {
    param([string]$Path)
    $text = "$Path".TrimEnd('\')
    $at = $text.LastIndexOf([char]'\')
    if ($at -lt 2) { return '' }
    $parent = $text.Substring(0, $at)
    if ($parent -match '\A[A-Za-z]:\z') { return ($parent + '\') }
    if ($parent -match '\A\\\\[^\\]+\z') { return '' }
    return $parent
}

# The first line of an error, as it stands in a sentence of the wizard.
function Get-MoveErrorLine {
    param($Problem)
    $text = "$Problem"
    if ($Problem -is [System.Management.Automation.ErrorRecord]) { $text = "$($Problem.Exception.Message)" }
    $line = ("$text" -split "`r?`n")[0].Trim()
    if ($line.Length -gt 300) { $line = $line.Substring(0, 300) }
    return $line
}

# A MAC address in the one way the wizard compares it: twelve hex digits in upper case, without
# separators. A text that is none comes back as it is, in upper case.
function ConvertTo-MoveMac {
    param([string]$Mac)
    return ("$Mac" -replace '[-:]', '').ToUpperInvariant()
}

# True for a card that has no MAC address yet: a dynamic one of a VM that was never turned on
# (Hyper-V shows twelve zeros for it).
function Test-MoveNoMac {
    param([string]$Mac)
    return ((ConvertTo-MoveMac $Mac) -match '\A0*\z')
}

# True when a text is a computer name that the record may hold: a short name or a full name.
function Test-MoveComputer {
    param([string]$Name)
    return ((Test-ComputerName $Name) -or (Test-ComputerFqdn $Name))
}

# True when a switch belongs to Azure Local itself (the switch of Azure verification for VMs and
# its kind): its name holds IMDS, DO_NOT_MODIFY or attestation, case ignored. Such a switch is never
# offered and never asked for; a card on it stays unconnected at a destination that lacks it.
function Test-MovePlatformSwitch {
    param([string]$Name)
    return ("$Name" -match '(?i)IMDS|DO_NOT_MODIFY|attestation')
}

# True when a drive path lies on a volume that Azure Local keeps for itself:
# <drive>:\ClusterStorage\Infrastructure_<number>, the volume itself or anything below it.
function Test-MoveInfraPath {
    param([string]$Path)
    return ("$Path" -match '(?i)\A[A-Z]:\\ClusterStorage\\Infrastructure_\d+(\\|\z)')
}
