# Names that come from outside the wizard: a cluster says how it and its nodes are called, Active
# Directory says the full name of a computer. Such a name is used to find a computer account, to
# build the names a delegation is written for, and in commands that a domain administrator runs. So
# it is checked where it comes in: a name that is not a computer name stops the reading there.

# True when the text is the short name of a computer: letters, digits, hyphen and underscore, at
# most 63, starting with a letter or a digit. No dot, no space, no quote, nothing else. The pattern
# ends with \z, not with $: a $ would let a line break at the end of the name pass. It is compared
# with regard to case (-cmatch): a sign that only looks like a letter when case is ignored (the
# Kelvin sign, the dotted capital I) does not pass.
function Test-ComputerName {
    param([string]$Name)
    return ("$Name" -cmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,62}\z')
}

# True when the text is a full computer or domain name: parts like a short name, joined by dots,
# at most 253 characters. Compared with regard to case, as Test-ComputerName.
function Test-ComputerFqdn {
    param([string]$Name)
    if ("$Name".Length -gt 253) { return $false }
    return ("$Name" -cmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,62}(\.[A-Za-z0-9][A-Za-z0-9_-]{0,62})+\z')
}

# A name that was refused, as it may stand in the message about it: without control characters and
# cut at 60 characters, so that the message shows what came and nothing in it can act.
function Get-RefusedNameText {
    param([string]$Name)
    $shown = ConvertTo-ShownText "$Name"
    if ($shown.Length -gt 60) { $shown = $shown.Substring(0, 60) + '...' }
    return $shown
}

# A text as a PowerShell literal between single quotes, for a command that is written into a file:
# every single quote in it is doubled, also the curved ones (PowerShell reads those as quotes too),
# and a control character becomes a question mark. What is inside can then only be text.
function ConvertTo-QuotedLiteral {
    param([string]$Text)
    $curved = [string][char]0x2018 + [char]0x2019 + [char]0x201A + [char]0x201B
    $doubled = (ConvertTo-ShownText "$Text") -replace "['$curved]", '$0$0'
    return "'$doubled'"
}
