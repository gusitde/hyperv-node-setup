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
# nothing that it did not bring itself. The same parts are loaded by the first page of Setup-HyperVNode.ps1
# when an entry of chapter 2 is chosen there: chapter 2 is reached both ways.

# Windows PowerShell 5.1 takes 4096 functions in one scope, and here the parts of both chapters are in one: this module may hold more.
# It counts for this module alone; PowerShell 7 has no such limit.
$MaximumFunctionCount = 8192

$shared = Join-Path (Split-Path -Parent $PSScriptRoot) 'HyperVNode'
$sharedList = Join-Path $shared 'Parts.psd1'
$ownList = Join-Path $PSScriptRoot 'Parts.psd1'
foreach ($list in $sharedList, $ownList) {
    if (-not (Test-Path -LiteralPath $list -PathType Leaf)) {
        throw "a list of parts is missing ($list). Copy the whole folder from the zip again. Nothing was run."
    }
}
foreach ($part in @((Import-PowerShellDataFile -LiteralPath $sharedList).Parts)) {
    $file = Join-Path $shared $part
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw "the folder HyperVNode is not as the zip holds it (missing: $part). Copy the whole folder from the zip again. Nothing was run."
    }
    . $file
}
# The parts of this folder, after the look at it that the shared part Start/ChapterTwo.ps1 takes (Get-ChapterTwoParts):
# the first page of Setup-HyperVNode.ps1 loads chapter 2 through the same function.
foreach ($part in @(Get-ChapterTwoParts)) { . $part }

Export-ModuleMember -Function 'Start-AzureLocalCluster'
