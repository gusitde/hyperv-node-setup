# The module behind Setup-AzureLocalCluster.ps1: chapter 2 of the kit (the new cluster). It loads two things
# and runs nothing when it is loaded.
#
# First the parts of the module HyperVNode, from the folder next to this one, by that module's own list
# (HyperVNode\Parts.psd1). They are the shared pieces of the kit: how a line is written, a question asked, a
# step shown, run and logged. Nothing of them is copied here: chapter 2 looks and asks as chapter 1 does
# because it runs the same code.
#
# Then its own parts, by the list next to this file (Parts.psd1). A part that is missing (a copy that did not
# finish) or a script in this folder that is not on the list (a file that somebody added) stops the start
# with a plain sentence, before anything is read or changed: the wizard runs as an administrator, so it runs
# nothing that it did not bring itself.

$shared = Join-Path (Split-Path -Parent $PSScriptRoot) 'HyperVNode'
$sharedList = Join-Path $shared 'Parts.psd1'
$ownList = Join-Path $PSScriptRoot 'Parts.psd1'
foreach ($list in $sharedList, $ownList) {
    if (-not (Test-Path -LiteralPath $list -PathType Leaf)) {
        throw "a list of parts is missing ($list). Copy the whole folder from the zip again. Nothing was run."
    }
}
$wanted = @((Import-PowerShellDataFile -LiteralPath $ownList).Parts)
$found = @(Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -File -Force | Where-Object { $_.Extension -eq '.ps1' } |
    ForEach-Object { $_.FullName.Substring($PSScriptRoot.Length + 1).Replace('\', '/') })
$missing = @($wanted | Where-Object { $found -notcontains $_ })
$added = @($found | Where-Object { $wanted -notcontains $_ })
if ($missing.Count -gt 0 -or $added.Count -gt 0) {
    $what = @()
    if ($missing.Count -gt 0) { $what += "missing: $($missing -join ', ')" }
    if ($added.Count -gt 0) { $what += "not a part of the wizard: $($added -join ', ')" }
    throw "the folder AzureLocalCluster is not as the zip holds it ($($what -join '; ')). Copy the whole folder from the zip again. Nothing was run."
}
foreach ($part in @((Import-PowerShellDataFile -LiteralPath $sharedList).Parts)) {
    $file = Join-Path $shared $part
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw "the folder HyperVNode is not as the zip holds it (missing: $part). Copy the whole folder from the zip again. Nothing was run."
    }
    . $file
}
foreach ($part in $wanted) { . (Join-Path $PSScriptRoot $part) }

Export-ModuleMember -Function 'Start-AzureLocalCluster'
