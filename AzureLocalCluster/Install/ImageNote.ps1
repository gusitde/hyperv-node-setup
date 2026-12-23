# From which install image this wizard installed a server: the name of the file, its size and its SHA-256, under install.image in
# the parameters file. Two versions of Azure Local can carry the same number of Windows, so that number alone does not say that
# two servers are of one version. The same file does. Task 14.4 reads the file that it builds from, task 14.5 notes it for the
# server from the moment on at which the old system is gone, and step 16 compares the notes before a server joins a cluster.

# What is noted of an image file: @{ file; bytes; sha256 }. The whole file is read for its SHA-256.
function Get-InstallImageFacts {
    param([string]$Path)
    $file = [System.IO.FileInfo]$Path
    Write-Line 'INFO' "The SHA-256 of $($file.Name) is read: about a minute."
    $hash = "$((Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash)"
    return [ordered]@{ file = $file.Name; bytes = [long]$file.Length; sha256 = $hash }
}

# Puts what was read of the image into the notes of the install ($Kept), with the time. An older note of the server goes away in any
# case: what runs there from now on is not from that image.
function Set-InstallImageKept {
    param($Kept, [string]$Index, $Image)
    $Kept.image.Remove("$Index")
    if (-not $Image) { return }
    $Kept.image["$Index"] = [ordered]@{ file = "$($Image.file)"; bytes = [long]$Image.bytes; sha256 = "$($Image.sha256)"
        at = "$([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm')) UTC" }
}

# The image file that the parameters name, when it lay there before the install of server $Index began; else ''. A file that was put
# there since can be another version, and proves nothing.
function Get-InstallImageOld {
    param($Kept, [string]$Index)
    $done = ConvertTo-InstallTime -Note "$($Kept.done["$Index"])"
    $path = "$((Read-ChapterTwoParameters).cluster.installImage)"
    if (-not $done -or -not $path -or -not [System.IO.File]::Exists($path)) { return '' }
    $began = $done.AddMinutes(-[int]$script:InstallWatch.Minutes)
    $file = [System.IO.FileInfo]$path
    if ($file.LastWriteTimeUtc -ge $began -or $file.CreationTimeUtc -ge $began) { return '' }
    return $path
}

# What is noted of the image of server $Index, or $null. A server that a version before this one installed has no note: it gets one
# now, from the image file that the parameters name, when that file is older than the install.
function Get-InstallImageNote {
    param([string]$Index)
    if (-not $Index) { return $null }
    $kept = Invoke-ChapterTwoAlone { Get-InstallKept }
    if ($kept.image["$Index"]) { return $kept.image["$Index"] }
    $path = Get-InstallImageOld -Kept $kept -Index $Index
    if (-not $path) { return $null }
    $facts = Get-InstallImageFacts -Path $path
    $facts.at = "$($kept.done["$Index"])"
    $lost = 'It could not be noted from which image the server was installed: the file is read again the next time'
    Save-ChapterTwoNote -Lost $lost -Work {
        $now = Get-InstallKept
        $now.image["$Index"] = $facts
        Save-ChapterTwoParameters -Sections ([ordered]@{ install = $now })
    }
    return $facts
}
