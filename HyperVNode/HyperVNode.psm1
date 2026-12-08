# The module behind Setup-HyperVNode.ps1. It only loads its parts: one file per subject, in the
# folders next to this file (every *.ps1 below this folder is a part). A part holds functions and,
# at most, the fixed values they share; no part runs anything when it is loaded, so the order of
# loading does not matter. Where to start reading: Start (the run, the first page), Phases (one
# file per phase, its steps) and Flow (how a step is shown, asked, done and checked).

$parts = Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -Filter '*.ps1' | Sort-Object FullName
foreach ($part in $parts) { . $part.FullName }

Export-ModuleMember -Function 'Start-HyperVNode'
