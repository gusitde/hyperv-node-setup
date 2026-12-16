# Chapter 2 on the first page. The first page of the wizard has two chapters: chapter 1 is everything it always
# showed, under the numbers and letters it always had; chapter 2 (the new cluster) is the folder AzureLocalCluster
# next to the folder HyperVNode. Its entries have the numbers 20 and up. This file reads their lines for the page
# and starts one of them. A kit without that folder shows the first page as it always was.

$script:ChapterOneHeading = 'Chapter 1 - The loaner: prepare it, scan the workloads, move the first workloads'
$script:ChapterTwoHeading = 'Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over'

# The folder of chapter 2: AzureLocalCluster, next to the folder HyperVNode.
function Get-ChapterTwoFolder {
    return (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'AzureLocalCluster')
}

# The entries of chapter 2 for the first page, in the order of their numbers (20 to 39): each with its line and
# its number. None when chapter 2 is not in the kit.
function Get-ChapterTwoPageEntries {
    $steps = Join-Path (Get-ChapterTwoFolder) 'Steps'
    $out = @()
    foreach ($key in 20..39) {
        $file = Join-Path $steps "Entry$key.psd1"
        if (-not [System.IO.File]::Exists($file)) { continue }
        $data = Import-PowerShellDataFile -LiteralPath $file
        $out += @{ Text = "$($data.Page)"; Phase = 0; Action = 'chapter2'; Key = [int]$key }
    }
    return $out
}

# The part files of chapter 2, by the list in its folder (Parts.psd1), after the same look as the wizard takes at
# its own folder: a part that is missing, or a script in the folder that is not on the list, stops here with a
# plain sentence, before anything of chapter 2 runs.
function Get-ChapterTwoParts {
    $folder = Get-ChapterTwoFolder
    $list = Join-Path $folder 'Parts.psd1'
    if (-not [System.IO.File]::Exists($list)) {
        throw 'the folder AzureLocalCluster is not next to the folder HyperVNode, or its list of parts is missing. Copy the whole folder from the zip again.'
    }
    $wanted = @((Import-PowerShellDataFile -LiteralPath $list).Parts)
    $found = @([System.IO.Directory]::GetFiles($folder, '*.ps1', [System.IO.SearchOption]::AllDirectories) |
        ForEach-Object { $_.Substring($folder.Length + 1).Replace('\', '/') })
    $missing = @($wanted | Where-Object { $found -notcontains $_ })
    $added = @($found | Where-Object { $wanted -notcontains $_ })
    if ($missing.Count -gt 0 -or $added.Count -gt 0) {
        $what = @()
        if ($missing.Count -gt 0) { $what += "missing: $($missing -join ', ')" }
        if ($added.Count -gt 0) { $what += "not a part of the wizard: $($added -join ', ')" }
        throw "the folder AzureLocalCluster is not as the zip holds it ($($what -join '; ')). Copy the whole folder from the zip again. Nothing was run."
    }
    return @($wanted | ForEach-Object { Join-Path $folder $_ })
}

# Runs one entry of chapter 2 from the first page, in this run: the same log, the same questions. The parts of
# chapter 2 are loaded here, when an entry of it is chosen, and not at the start of the wizard: chapter 1 starts
# and works whatever the state of that folder is. Returns the exit code of the entry.
function Invoke-ChapterTwoFromPage {
    param([int]$Key)
    try { $parts = @(Get-ChapterTwoParts) }
    catch { Write-Line 'FAIL' "Chapter 2 cannot start: $($_.Exception.Message)"; return 1 }
    foreach ($part in $parts) { . $part }
    return (Invoke-ChapterTwoEntry -Key $Key)
}
