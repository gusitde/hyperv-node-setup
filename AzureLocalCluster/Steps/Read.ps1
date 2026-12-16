# The entries of chapter 2 and their steps are data: one file per entry in this folder, Entry20.psd1 to
# Entry30.psd1. A file holds what the wizard shows for the entry and for each step: what it does, why, what
# it can cost, the command behind it, the question, and what the step must read back before it is done.

# The numbers of the entries are one list for the whole kit: $script:ChapterTwoKeys, in the shared part
# Start/ChapterTwo.ps1 of the module HyperVNode. The first page goes by the same list.

# The data of one entry. A file that is missing, cannot be read or is not the file of that entry is said in a
# plain sentence, never with the error text of PowerShell.
function Get-ChapterTwoEntry {
    param([int]$Key)
    $name = "AzureLocalCluster\Steps\Entry$Key.psd1"
    $file = Join-Path $PSScriptRoot "Entry$Key.psd1"
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "its steps are missing ($name). Copy the whole folder from the zip again." }
    $entry = $null
    try { $entry = Import-PowerShellDataFile -LiteralPath $file } catch { $entry = $null }
    if ($null -eq $entry -or [int]$entry.Key -ne $Key -or @($entry.Steps).Count -eq 0) {
        throw "its steps cannot be read ($name is not as the zip holds it). Copy the whole folder from the zip again."
    }
    return $entry
}

# The entries of chapter 2, in the order of the work.
function Get-ChapterTwoEntries {
    return @($script:ChapterTwoKeys | ForEach-Object { Get-ChapterTwoEntry -Key $_ })
}
