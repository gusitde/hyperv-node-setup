# The page of chapter 2: its steps, chosen by their number (7 to 18). Enter never starts a step: a
# number is always typed. X ends the script. The lines of the page and the start of a step are those of the
# first page of Setup-HyperVNode.ps1 (the shared part Start/ChapterTwo.ps1): both pages offer the same steps,
# and a step whose file cannot be read ends with one sentence on both.

# Shows the list and takes the choice. Returns the key of the chosen step, or 0 for X and for no usable
# answer.
function Read-ChapterTwoChoice {
    $entries = @(Get-ChapterTwoPageEntries)
    Write-Title 'Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over'
    $options = @($entries | ForEach-Object { "$($_.Text)" })
    $first = [int]$script:ChapterTwoKeys[0]
    $mark = @{}
    for ($i = 0; $i -lt $entries.Count; $i++) { if ("$($entries[$i].Mark)") { $mark["$($i + $first)"] = "$($entries[$i].Mark)" } }
    $foot = @((Get-ChoiceMarkLegend), "Status: $(Get-ChapterTwoStatusText -Entries $entries)")
    $state = @{ Mark = $mark; Foot = $foot }
    $pick = Read-Choice -Question 'What would you like to do?' -Options $options -Default -1 -From $first -Key @('X') -KeyText @('Exit') @state
    if ($pick -lt 0 -or $pick -ge $entries.Count) { return 0 }
    return [int]$entries[$pick].Key
}

# The list alone, for a session that cannot ask.
function Write-ChapterTwoList {
    Write-Title 'Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over'
    foreach ($entry in @(Get-ChapterTwoPageEntries)) {
        Write-Host (Format-ScreenText -Text ('    {0,2}) {1}' -f $entry.Key, (ConvertTo-ShownText "$($entry.Text)")) -Indent 8)
    }
    Write-Line 'INFO' 'This session cannot ask: start Setup-AzureLocalCluster.ps1 at the console of the server to choose a step.'
    Write-Line 'INFO' 'With -Step 7 to 18 one step is shown and the script ends. A task that would install or change something is left out here.'
}

# The page, shown again after each step, until X is chosen or nobody answers any more. Returns the exit
# code of the last step that ran.
function Invoke-ChapterTwoPage {
    $code = 0
    while (Test-CanAsk) {
        $key = Read-ChapterTwoChoice
        if ($key -eq 0) { return $code }
        $code = [int]@(Invoke-ChapterTwoFromPage -Key $key)[-1]
        Write-Host ''
        $null = Read-Answer '  Enter = back to the page of chapter 2'
    }
    return $code
}
