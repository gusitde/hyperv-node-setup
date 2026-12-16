# The entries of chapter 2 and their steps are data: one file per entry in this folder, Entry20.psd1 to
# Entry30.psd1. A file holds what the wizard shows for the entry and for each step: what it does, why, what
# it can cost, the command behind it, the question, and what the step must read back before it is done.

$script:ChapterTwoKeys = @(20..30)

# The data of one entry. A file that is missing or cannot be read is said in a plain sentence.
function Get-ChapterTwoEntry {
    param([int]$Key)
    $file = Join-Path $PSScriptRoot "Entry$Key.psd1"
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw "the steps of entry $Key are missing (AzureLocalCluster\Steps\Entry$Key.psd1). Copy the whole folder from the zip again."
    }
    $entry = Import-PowerShellDataFile -LiteralPath $file
    if ([int]$entry.Key -ne $Key -or @($entry.Steps).Count -eq 0) { throw "the file of entry $Key does not hold the steps of entry $Key." }
    return $entry
}

# The entries of chapter 2, in the order of the work.
function Get-ChapterTwoEntries {
    return @($script:ChapterTwoKeys | ForEach-Object { Get-ChapterTwoEntry -Key $_ })
}
