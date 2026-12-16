# Reads which tools of chapter 2 are on this server (Tools/Catalog.ps1). It only reads.

# The modules of one name that PowerShell finds on this server, the newest first.
function Get-ChapterTwoModule {
    param([string]$Name)
    return @(Get-Module -ListAvailable -Name $Name -ErrorAction SilentlyContinue | Sort-Object Version -Descending)
}

# The Windows features of the catalogue as Windows reports them, by name: one read for all of them. The table is empty
# when this Windows has no Get-WindowsFeature or the read fails: a feature that was not read is never taken as there.
function Get-ChapterTwoFeatures {
    $names = @($script:ChapterTwoTools | Where-Object { $_.Kind -eq 'feature' } | ForEach-Object { $_.Name })
    $found = @{}
    try { foreach ($f in @(Get-WindowsFeature -Name $names -ErrorAction Stop)) { $found["$($f.Name)"] = $f } }
    catch { $null = $_ }
    return $found
}

# The state of one tool: there, missing, or unknown (Windows did not report the feature), with the text for the list.
function Get-ChapterTwoOneToolState {
    param($Tool, [hashtable]$Features)
    if ($Tool.Kind -eq 'gallery') {
        $have = @(Get-ChapterTwoModule -Name $Tool.Name)
        if ($have.Count -gt 0) { return @{ Tool = $Tool; State = 'there'; Text = "there $($have[0].Version)" } }
        return @{ Tool = $Tool; State = 'missing'; Text = 'MISSING' }
    }
    $feature = $Features[$Tool.Name]
    if (-not $feature) { return @{ Tool = $Tool; State = 'unknown'; Text = 'NOT READ by Windows' } }
    if ("$($feature.InstallState)" -eq 'Installed') { return @{ Tool = $Tool; State = 'there'; Text = 'there' } }
    return @{ Tool = $Tool; State = 'missing'; Text = 'MISSING' }
}

# The state of every tool of the catalogue, in its order.
function Get-ChapterTwoToolState {
    $features = Get-ChapterTwoFeatures
    return @($script:ChapterTwoTools | ForEach-Object { Get-ChapterTwoOneToolState -Tool $_ -Features $features })
}

# The rows of the list that step 20.1 shows: the tool, its state (with the version of a module), and what it brings,
# with the numbers of the entries that need it. Three short columns: the list fits a console of 100 columns.
function Get-ChapterTwoToolRows {
    param([object[]]$State)
    return @($State | ForEach-Object {
            $entries = "$($_.Tool.Need)" -replace '^entries ', ''
            [pscustomobject]@{ Tool = $_.Tool.Name; State = $_.Text; 'Brings (entries that need it)' = "$($_.Tool.Brings) ($entries)" } })
}

# A module that came from the gallery is Microsoft's own: the manifest of its newest version carries a valid signature
# of Microsoft. Returns '' when it does, or the sentence that says what is not so.
function Get-ChapterTwoModuleDoubt {
    param([string]$Name)
    $module = @(Get-ChapterTwoModule -Name $Name)[0]
    if (-not $module) { return "$Name is not on this server" }
    $signature = Get-AuthenticodeSignature -LiteralPath "$($module.Path)" -ErrorAction SilentlyContinue
    if (-not $signature -or "$($signature.Status)" -ne 'Valid') { return "$Name $($module.Version): its manifest carries no valid signature" }
    if ("$($signature.SignerCertificate.Subject)" -notmatch 'O=Microsoft Corporation') { return "$Name $($module.Version): it is not signed by Microsoft" }
    return ''
}
