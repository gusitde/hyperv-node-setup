# The page of chapter 2: its entries, chosen by their number (20 to 30). Enter never starts an entry: a
# number is always typed. X ends the script.

# Shows the list and takes the choice. Returns the key of the chosen entry, or 0 for X and for no usable
# answer.
function Read-ChapterTwoChoice {
    $entries = @(Get-ChapterTwoEntries)
    Write-Title 'Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over'
    $options = @($entries | ForEach-Object { "$($_.Page)" })
    $first = [int]$script:ChapterTwoKeys[0]
    $pick = Read-Choice -Question 'What would you like to do?' -Options $options -Default -1 -From $first -Key @('X') -KeyText @('Exit')
    if ($pick -lt 0 -or $pick -ge $entries.Count) { return 0 }
    return [int]$entries[$pick].Key
}

# The list alone, for a session that cannot ask.
function Write-ChapterTwoList {
    Write-Title 'Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over'
    foreach ($entry in @(Get-ChapterTwoEntries)) { Write-Host ('    {0,2}) {1}' -f $entry.Key, (ConvertTo-ShownText "$($entry.Page)")) }
    Write-Line 'INFO' 'This session cannot ask: start Setup-AzureLocalCluster.ps1 at the console of the server to choose an entry.'
    Write-Line 'INFO' 'With -Entry 20 to 30 one entry is shown as a dry run and the script ends.'
}

# The page, shown again after each entry, until X is chosen or nobody answers any more. Returns the exit
# code of the last entry that ran.
function Invoke-ChapterTwoPage {
    $code = 0
    while (Test-CanAsk) {
        $key = Read-ChapterTwoChoice
        if ($key -eq 0) { return $code }
        $code = [int]@(Invoke-ChapterTwoEntry -Key $key)[-1]
        Write-Host ''
        $null = Read-Answer '  Enter = back to the page of chapter 2'
    }
    return $code
}
