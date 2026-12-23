# One window at a time: what a task reads from a file of chapter 2, counts and writes back belongs together. Two windows of the
# wizard can run on one folder. When both write in the same moment, the one would put what it had counted on top of what the
# other has just written: a note would stand under another server (seen on 22 December 2026, with two real windows).

# The signs that this window holds now, an open file for each path, and how many seconds it waits for another window.
$script:ChapterTwoSigns = @{}
$script:ChapterTwoWait = 10

# Opens the sign: a file that nobody else can open meanwhile, and that Windows takes away when it is closed, also when this
# window ends in between. Another window that holds it is waited for. A folder in which nothing can be
# written is no matter of waiting: then what Windows says is thrown, a second after the sign was last seen as held, because
# until then it may still be the sign of the other window that is just going away.
function Open-ChapterTwoSign {
    param([string]$Path)
    # every value with its type: a bare 'DeleteOnClose' would be taken for a yes, and the file would stay
    $how = @($Path, [System.IO.FileMode]'OpenOrCreate', [System.IO.FileAccess]'ReadWrite', [System.IO.FileShare]'None', 1,
        [System.IO.FileOptions]'DeleteOnClose')
    $began = [DateTime]::UtcNow
    $seen = 0
    while ($true) {
        try { return (New-Object System.IO.FileStream $how) }
        catch { $why = $_.Exception.GetBaseException() }
        $waited = ([DateTime]::UtcNow - $began).TotalSeconds
        $held = ($why.HResult -eq -2147024864)
        if ($held) { $seen = $waited }
        $going = ($why -is [System.UnauthorizedAccessException] -and ($waited - $seen) -lt 1)
        if (-not $held -and -not $going) { throw $why }
        $file = $Path -replace '\.lock\z', ''
        $long = "another window of the wizard has been writing $file for more than $([int]$script:ChapterTwoWait) seconds"
        if ($waited -ge [double]$script:ChapterTwoWait) { throw "$($long): wait until it is done, then choose the task again" }
        Start-Sleep -Milliseconds 25
    }
}

# Runs $Work while no other window writes the file $Path, and returns what it returns. No question is ever asked inside. The
# same window can ask for it again inside.
function Invoke-ChapterTwoAlone {
    param([scriptblock]$Work, [string]$Path = (Get-ChapterTwoParametersPath))
    if ($script:ChapterTwoSigns[$Path]) { return (& $Work) }
    $script:ChapterTwoSigns[$Path] = Open-ChapterTwoSign -Path "$Path.lock"
    try { return (& $Work) }
    finally {
        $script:ChapterTwoSigns[$Path].Dispose()
        $script:ChapterTwoSigns.Remove($Path)
    }
}
