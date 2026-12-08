# The module behind Setup-HyperVNode.ps1. It only loads its parts: one file per subject, in the
# folders next to this file. A part holds functions and, at most, the fixed values they share; no
# part runs anything when it is loaded, so the order of loading does not matter. Where to start
# reading: Start (the run, the first page), Phases (one file per phase, its steps) and Flow (how a
# step is shown, asked, done and checked).
#
# The parts are named in Parts.psd1, and only those are loaded. A part that is missing (a copy that
# did not finish) or a script in these folders that is not on the list (a file that somebody added)
# stops the start with a plain sentence, before anything on the server is read or changed: the
# wizard runs as an administrator, so it runs nothing that it did not bring itself. Hidden files are
# looked at too (-Force): a hidden script is said as well.
# tools/build_release.py --parts writes the list; a test compares it with the files.

$listFile = Join-Path $PSScriptRoot 'Parts.psd1'
if (-not (Test-Path -LiteralPath $listFile -PathType Leaf)) {
    throw 'the list of its parts (HyperVNode\Parts.psd1) is missing. Copy the whole folder from the zip again.'
}
$wanted = @((Import-PowerShellDataFile -LiteralPath $listFile).Parts)
$found = @(Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -File -Force | Where-Object { $_.Extension -eq '.ps1' } |
    ForEach-Object { $_.FullName.Substring($PSScriptRoot.Length + 1).Replace('\', '/') })
$missing = @($wanted | Where-Object { $found -notcontains $_ })
$added = @($found | Where-Object { $wanted -notcontains $_ })
if ($missing.Count -gt 0 -or $added.Count -gt 0) {
    $what = @()
    if ($missing.Count -gt 0) { $what += "missing: $($missing -join ', ')" }
    if ($added.Count -gt 0) { $what += "not a part of the wizard: $($added -join ', ')" }
    throw "the folder HyperVNode is not as the zip holds it ($($what -join '; ')). Copy the whole folder from the zip again. Nothing was run."
}
foreach ($part in $wanted) { . (Join-Path $PSScriptRoot $part) }

Export-ModuleMember -Function 'Start-HyperVNode'
