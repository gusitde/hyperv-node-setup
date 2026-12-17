# Start over, in the settings helper of the first page: the wizard forgets how every step ended, and asks its
# questions again. It is for a run that is done once more from step 1: every step then shows as not run yet. The
# values of today stay, as the proposals in [brackets]: a server that is in use is not set up differently by a
# typing mistake. Every file of what the wizard keeps next to the script (the notes, the answers, the parameters,
# the records, the reports: the files named HyperV-Node.<something>) is copied into a folder of its own first,
# each copy is proven, and only then the notes on the steps are taken away from next to the script. The logs of
# the runs (HyperV-Node_<stamp>...) and the folder of the environment checker are not copied: start over does not
# touch them, and nothing deletes them. Nothing else is deleted, and nothing on any server is changed. What the
# wizard changed on real systems stays in its records (the VMs that were moved, the rights that were given): they
# are copied, and stay where they are.

# The folder next to the script in which the wizard keeps its files.
function Get-StartOverFolder {
    return [System.IO.Path]::GetDirectoryName((Get-PhaseStatePath))
}

# What the wizard keeps next to the script: every file whose name begins with HyperV-Node and a dot. The logs of
# the runs begin with HyperV-Node and an underscore and are none of them; a folder of that name (the copies of an
# earlier start over, the folder of the environment checker) is none of them either.
function Get-StartOverFiles {
    $paths = @([System.IO.Directory]::GetFiles((Get-StartOverFolder), 'HyperV-Node.*') | Sort-Object)
    return @($paths | ForEach-Object { New-Object System.IO.FileInfo -ArgumentList $_ })
}

# The print of a file: the SHA-256 of its content. Two files with the same print hold the same.
function Get-StartOverPrint {
    param([string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToBase64String($sha.ComputeHash([System.IO.File]::ReadAllBytes($Path))) }
    finally { $sha.Dispose() }
}

# Copies the files into a new folder next to the script, and proves each copy by its print. Returns the folder.
# Throws when a copy is not whole: nothing was taken away then.
function Copy-StartOverFiles {
    param([object[]]$Files)
    $to = [System.IO.Path]::Combine((Get-StartOverFolder), ('HyperV-Node.before-start-over-{0}' -f (Get-Date -Format 'yyyyMMdd-HHmmss')))
    $null = [System.IO.Directory]::CreateDirectory($to)
    foreach ($file in @($Files)) {
        $copy = [System.IO.Path]::Combine($to, $file.Name)
        [System.IO.File]::Copy($file.FullName, $copy, $false)
        if ((Get-StartOverPrint -Path $copy) -ne (Get-StartOverPrint -Path $file.FullName)) { throw "the copy of $($file.Name) in $to is not whole" }
    }
    return $to
}

# The work: every file is copied and proven, then the notes on the steps are taken away, and the questions of the
# wizard's own answers are asked again. Settings that come from a settings file are not the wizard's to ask.
function Invoke-StartOver {
    param($Cfg)
    $files = @(Get-StartOverFiles)
    $to = Copy-StartOverFiles -Files $files
    [System.IO.File]::Delete((Get-PhaseStatePath))
    Write-Line 'OK' "Started over: every step shows as not run yet. $($files.Count) file(s) that the wizard kept are copied, as they were, to:"
    Write-Line 'INFO' "  $to"
    if (-not (Test-AnswersRun $Cfg)) { return }
    Reset-AnswersGiven -Cfg $Cfg
    Write-Line 'INFO' 'Step 1 asks its questions again, and step 2 the cluster, with the values of today in [brackets]: Enter keeps each.'
}

# The question of the settings helper. It is asked when the wizard holds notes on its steps: without them every
# step shows as not run yet already. Returns $true when the wizard started over. A copy that fails stops it
# before anything is taken away, and says so.
function Read-StartOver {
    param($Cfg)
    if (-not [System.IO.File]::Exists((Get-PhaseStatePath))) { return $false }
    $why = 'Every step of chapter 1 and of chapter 2 then shows as not run yet, and step 1 asks its questions again, with the',
    'values of today in [brackets]. What the wizard keeps next to the script (notes, answers, parameters, records,',
    'reports) is copied into a folder of its own first; then the notes on how the steps ended are taken away. The logs',
    'of the runs stay where they are. Nothing else is deleted, and nothing on any server is changed. The records of',
    'what the wizard changed stay: the VMs that were moved, the rights that were given.'
    if (-not (Read-YesNo -Question 'Start over: show every step as not run yet?' -Why $why)) { return $false }
    try { Invoke-StartOver -Cfg $Cfg }
    catch {
        Write-Line 'FAIL' "Not started over: $((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()). The notes on the steps are as they were."
        return $false
    }
    return $true
}
