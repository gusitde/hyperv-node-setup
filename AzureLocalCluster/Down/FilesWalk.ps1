# The walk of one volume of an old server, for task 17.2. The script runs on that server itself, folder by folder, and only reads the lists of
# the folders: no file is opened, and nothing is written. It gives back sums and a short list, never the whole list: a volume can hold a
# million files. A link to another folder is not followed: what it points to is read where it lies, and no file counts twice. A folder that
# cannot be opened is named. The script takes only what the restricted mode of PowerShell allows, which application control forces on a
# server of Azure Local: Get-ChildItem, and no part of .NET beyond dates and texts.

# For how many minutes one volume is read at most, and how many of its biggest and of its newest files are listed.
$script:DownFileMinutes = 30
$script:DownFileBig = 8
$script:DownFileNew = 5

# The files that Windows and programs write about themselves all the time: they are counted, and never compared with a yes.
$script:DownFileQuiet = '\.(log|etl|evtx|tmp)\z|(\A|\\)PowerShell_transcript'

# What the walk is asked ($Ask): Root, the start with a backslash at its end; Leave, the folders below it that are not entered; Enter, the links
# that are entered all the same; Own, a pattern for the folders of Windows and of programs, OwnFiles, one for the files of Windows; Whole: the
# whole volume belongs to the system; Deep: the folders whose sums are kept for each folder in them; Picks, a pattern for the files that count
# as those of a person wherever they lie (virtual disks), Huge, the size from which a file of a program is listed too; Quiet, a pattern for the
# files that a program writes about itself; Known, the files that a record names; Minutes, Big and New, the limits; Since and Busy, from the yes
# that is on file: when its read began, and the folders that something wrote to all the time then; Loose: it is the volume of the system, and
# such folders are looked for; Heavy, the size from which a file counts also in such a folder.
$script:DownFileWalk = {
    param($Ask)
    # A time as the answer gives it: UTC, or '' when the file has none.
    function Get-WalkTime {
        param([datetime]$Time)
        if ($Time -lt [datetime]'1900-01-01') { return '' }
        return $Time.ToString('yyyy-MM-ddTHH:mm:ssZ', [cultureinfo]::InvariantCulture)
    }
    # What one folder holds, before it is read: Files, Bytes and Newest of what stands for itself; Held, HeldBytes and Stamp of what is
    # compared with a yes; Newer, how many of those came or were written since the yes. Stamp is a number made of the dates of the files: it
    # differs when one file was exchanged for another.
    function Get-WalkZero {
        return @{ Files = [long]0; Bytes = [long]0; Newest = [datetime]::MinValue; Held = [long]0; HeldBytes = [long]0; Stamp = [long]0; Newer = [long]0 }
    }
    # The sums of that name, made when it comes up for the first time.
    function Get-WalkSumOf {
        param($Walk, [string]$Name, [bool]$Own)
        $key = "$Own|$Name"
        if (-not $Walk.Sums.ContainsKey($key)) {
            $Walk.Sums[$key] = (Get-WalkZero) + @{ Name = $Name; Own = $Own; Names = @(); Heavy = [long]0; HeavyNames = @() }
        }
        return $Walk.Sums[$key]
    }
    # The sums that the files of a folder go into: those of the folder at the top of the volume in which it lies.
    function Get-WalkSum {
        param($Walk, $Ask, [string]$Folder)
        $name = ''; $own = [bool]$Ask.Whole
        if ($Folder -and -not $own -and $Folder -match $Ask.Own) { return (Get-WalkSumOf -Walk $Walk -Name "$($Matches[1])" -Own $true) }
        if ($Folder) {
            $parts = @($Folder.TrimEnd('\') -split '\\')
            $name = $parts[0]
            if ($parts.Count -gt 1 -and @($Ask.Deep) -contains $name) { $name = "$name\$($parts[1])" }
        }
        return (Get-WalkSumOf -Walk $Walk -Name $name -Own $own)
    }
    # Adds what one folder, or one file, holds to the sums that it belongs to.
    function Save-WalkSum {
        param($Sum, $Here)
        foreach ($key in 'Files', 'Bytes', 'Held', 'HeldBytes', 'Stamp', 'Newer') { $Sum[$key] += $Here[$key] }
        if ($Here.Newest -gt $Sum.Newest) { $Sum.Newest = $Here.Newest }
    }
    # Puts a file into the list of the biggest (Big) or of the newest (New), or of the biggest of programs (Huge). A list that has grown is cut, and
    # from then on says what is too small, or too old, for it.
    function Save-WalkFile {
        param($Walk, [string]$List, [int]$Keep, [string]$Path, $Item, [bool]$Own = $false)
        $Walk.$List += @{ Path = $Path; Bytes = [long]$Item.Length; Written = $Item.LastWriteTimeUtc; Own = $Own }
        if ($Walk.$List.Count -lt 8 * $Keep) { return }
        $by = @{ Big = 'Bytes'; New = 'Written'; Huge = 'Bytes' }[$List]
        $Walk.$List = @($Walk.$List | Sort-Object { $_[$by] } -Descending | Select-Object -First $Keep)
        $Walk."Floor$List" = $Walk.$List[-1][$by]
    }
    # Keeps the names of the first few files that came or were written since the yes that is on file. One that is big, or a virtual disk, is
    # counted apart too: it is told also when it lies in a folder that something writes to all the time.
    function Save-WalkNewer {
        param($Ask, $Sum, [string]$Path, [long]$Size)
        if ($Sum.Names.Count -lt 3) { $Sum.Names += $Path }
        if ($Size -lt $Ask.Heavy -and $Path -notmatch $Ask.Picks) { return }
        $Sum.Heavy++
        if ($Sum.HeavyNames.Count -lt 3) { $Sum.HeavyNames += $Path }
    }
    # Counts a file that is looked at by itself. One that a record names is kept apart, with its size and date. A virtual disk in a folder of
    # a program counts as a file of a person. A file of Windows goes into the sums of Windows.
    function Save-WalkOdd {
        param($Walk, $Ask, $Sum, [string]$Path, $Item)
        $size = [long]$Item.Length; $time = $Item.LastWriteTimeUtc; $here = Get-WalkZero
        $known = $Walk.Known.ContainsKey($Path)
        if (-not $known) { $here.Files = [long]1; $here.Bytes = $size }
        if (-not $known -and $Path -match $Ask.OwnFiles) { Save-WalkSum -Sum (Get-WalkSumOf -Walk $Walk -Name '' -Own $true) -Here $here; return }
        $to = Get-WalkSumOf -Walk $Walk -Name $Sum.Name -Own $false
        $here.Held = [long]1; $here.HeldBytes = $size; $here.Stamp = $time.Ticks % 1000000007
        if ($known) { $Walk.Found += @{ Path = $Path; Bytes = $size; Written = $time } }
        else {
            $here.Newest = $time
            Save-WalkFile -Walk $Walk -List 'Big' -Keep $Ask.Big -Path $Path -Item $Item
            Save-WalkFile -Walk $Walk -List 'New' -Keep $Ask.New -Path $Path -Item $Item
        }
        $new = $time -ge $Walk.Since -or $Item.CreationTimeUtc -ge $Walk.Since
        if ($new) { $here.Newer = [long]1; Save-WalkNewer -Ask $Ask -Sum $to -Path $Path -Size $size }
        Save-WalkSum -Sum $to -Here $here
    }
    # The folder itself when it is read in the next round. Nothing when it is left out, or is a link (1024 marks one). A link is named, but for
    # those that Windows makes for old programs: they are hidden and belong to the system (2 and 4).
    function Get-WalkNext {
        param($Walk, $Ask, [string]$Path, $Item)
        if (@($Ask.Leave) -contains $Path) { return }
        $bits = [int]$Item.Attributes
        if (($bits -band 1024) -eq 0 -or @($Ask.Enter) -contains $Path) { return "$Path\" }
        if (($bits -band 6) -ne 6) { $Walk.Links += $Path }
    }
    # Ends the walk when its time is over: it throws, and Cut says why.
    function Test-WalkTime {
        param($Walk)
        if ([datetime]::UtcNow -le $Walk.Until) { return }
        $Walk.Cut = $true
        throw 'the time is over'
    }
    # Reads one folder: its files into the sums and the lists, its folders to the pipeline for the next round. This runs once for each file, up
    # to a million times: what is asked of every file stands here, and is not handed to a function.
    function Read-WalkFolder {
        param($Walk, $Ask, [string]$Folder, $Sum)
        $here = Get-WalkZero
        $own = $Sum.Own; $known = $Walk.Known; $since = $Walk.Since; $odd = $Ask.OwnFiles; $in = @{ Walk = $Walk; Own = $own }
        if ($own) { $odd = "$odd|$($Ask.Picks)" }
        try {
            Get-ChildItem -LiteralPath "$($Ask.Root)$Folder" -Force -ErrorAction Stop | ForEach-Object {
                $path = "$Folder$($_.Name)"
                if ($_.PSIsContainer) { Get-WalkNext -Walk $Walk -Ask $Ask -Path $path -Item $_; return }
                if ($known.ContainsKey($path) -or $path -match $odd) { Save-WalkOdd -Walk $Walk -Ask $Ask -Sum $Sum -Path $path -Item $_; return }
                $size = $_.Length; $time = $_.LastWriteTimeUtc
                $here.Files++; $here.Bytes += $size
                if ($time -gt $here.Newest) { $here.Newest = $time }
                if ($here.Files % 5000 -eq 0) { Test-WalkTime -Walk $Walk }
                if ($own -and $size -gt $Walk.FloorHuge) { Save-WalkFile @in -List 'Huge' -Keep $Ask.Big -Path $path -Item $_ }
                if ($own) { return }
                if ($size -gt $Walk.FloorBig) { Save-WalkFile @in -List 'Big' -Keep $Ask.Big -Path $path -Item $_ }
                if ($time -gt $Walk.FloorNew) { Save-WalkFile @in -List 'New' -Keep $Ask.New -Path $path -Item $_ }
                if ($path -match $Ask.Quiet) { return }
                $here.Held++; $here.HeldBytes += $size; $here.Stamp += $time.Ticks % 1000000007
                if ($time -lt $since -and $_.CreationTimeUtc -lt $since) { return }
                $here.Newer++
                if ($Sum.Names.Count -lt 3 -or $size -ge $Ask.Heavy -or $path -match $Ask.Picks) { Save-WalkNewer -Ask $Ask -Sum $Sum -Path $path -Size $size }
            }
        }
        finally { Save-WalkSum -Sum $Sum -Here $here }
    }
    # Reads the folders of one round, and gives back those of the next one: the folders in them. One that cannot be read is noted.
    function Read-WalkLevel {
        param($Walk, $Ask, [string[]]$Level)
        foreach ($folder in $Level) {
            if ($Walk.Cut) { return }
            $to = Get-WalkSum -Walk $Walk -Ask $Ask -Folder $folder
            try { Test-WalkTime -Walk $Walk; Read-WalkFolder -Walk $Walk -Ask $Ask -Folder $folder -Sum $to }
            catch { Save-WalkClosed -Walk $Walk -Ask $Ask -Folder $folder -Problem $_ }
        }
    }
    # Whether a folder is still in the list of the folder above it. A list that cannot be read does not say that it is gone.
    function Test-WalkThere {
        param($Ask, [string]$Folder)
        $parts = @($Folder.TrimEnd('\') -split '\\')
        $above = (@($parts | Select-Object -First ($parts.Count - 1)) -join '\') + '\'
        try { $names = @(Get-ChildItem -LiteralPath "$($Ask.Root)$($above.TrimStart('\'))" -Force -ErrorAction Stop | ForEach-Object { $_.Name }) }
        catch { return $true }
        return ($names -contains $parts[-1])
    }
    # Notes a folder that could not be read. One that went away meanwhile is none. The start itself is no volume then: the read ends.
    function Save-WalkClosed {
        param($Walk, $Ask, [string]$Folder, $Problem)
        if ($Walk.Cut) { return }
        if (-not $Folder) { throw $Problem }
        if ("$($Problem.CategoryInfo.Category)" -eq 'ObjectNotFound' -and -not (Test-WalkThere -Ask $Ask -Folder $Folder)) { return }
        if ($Ask.Whole -or $Folder -match $Ask.Own) { $Walk.Shut += $Folder.TrimEnd('\'); return }
        $Walk.Closed += @{ Path = $Folder.TrimEnd('\'); Why = "$("$($Problem.Exception.Message)" -replace '\s+', ' ')" }
    }
    # The answer about the sums: the files that stand for themselves by folder, those of Windows and of programs as one sum, and what is
    # compared with a yes. $Busy: the folders of the system's volume that something was written to in the day before.
    function Get-WalkAnswer {
        param($Ask, $Mine, $Own, [string[]]$Busy)
        $sum = { param($list, $key) $n = [long]0; foreach ($one in @($list)) { $n += $one.$key }; $n }
        $held = { param($list) @{ Files = (& $sum $list 'Held'); Bytes = (& $sum $list 'HeldBytes'); Stamp = (& $sum $list 'Stamp') } }
        $row = { param($one) @{ Name = $one.Name; Files = $one.Files; Bytes = $one.Bytes; Newest = (Get-WalkTime -Time $one.Newest) } }
        $sorted = @($Mine | Where-Object { $_.Files -gt 0 } | Sort-Object { $_.Bytes } -Descending)
        $more = @($sorted | Select-Object -Skip 12)
        $quiet = @($Mine | Where-Object { @($Ask.Busy) -notcontains $_.Name })
        $loud = @($Mine | Where-Object { @($Ask.Busy) -contains $_.Name })
        $then = & $held $quiet
        $then.Newer = (& $sum $quiet 'Newer') + (& $sum $loud 'Heavy')
        $then.Names = @(@($quiet | ForEach-Object { $_.Names }) + @($loud | ForEach-Object { $_.HeavyNames }) | Select-Object -First 3)
        $names = @($Own | ForEach-Object { $_.Name } | Where-Object { $_ } | Sort-Object)
        return @{ Files = (& $sum $Mine 'Files'); Bytes = (& $sum $Mine 'Bytes'); Folders = @($sorted | Select-Object -First 12 | ForEach-Object { & $row $_ })
            More = @{ Folders = $more.Count; Files = (& $sum $more 'Files'); Bytes = (& $sum $more 'Bytes') }
            Own = @{ Files = (& $sum $Own 'Files'); Bytes = (& $sum $Own 'Bytes'); Names = $names }
            Busy = $Busy; Held = (& $held @($Mine | Where-Object { $Busy -notcontains $_.Name })); Then = $then }
    }
    # The files that are listed: the biggest and the newest, or all of them when there are no more than both lists would hold, and after them the
    # biggest of programs.
    function Get-WalkList {
        param($Walk, $Ask)
        $keep = $Ask.Big
        if ($Walk.Big.Count -le $Ask.Big + $Ask.New) { $keep = $Walk.Big.Count }
        $list = @($Walk.Big | Sort-Object { $_.Bytes } -Descending | Select-Object -First $keep)
        $there = @($list | ForEach-Object { $_.Path })
        $list += @($Walk.New | Sort-Object { $_.Written } -Descending | Select-Object -First $Ask.New | Where-Object { $there -notcontains $_.Path })
        return @($list) + @($Walk.Huge | Sort-Object { $_.Bytes } -Descending | Select-Object -First $Ask.Big)
    }
    $begin = [datetime]::UtcNow
    $walk = @{ Sums = @{}; Known = @{}; Found = @(); Big = @(); New = @(); Huge = @(); FloorBig = [long]-1; FloorNew = [datetime]::MinValue
        FloorHuge = $Ask.Huge - 1; Links = @(); Closed = @(); Shut = @(); Cut = $false; Since = [datetime]::MaxValue; Until = $begin.AddMinutes($Ask.Minutes) }
    foreach ($path in @($Ask.Known | Where-Object { $_ })) { $walk.Known["$path"] = $true }
    if ("$($Ask.Since)") { $walk.Since = ([datetime]"$($Ask.Since)").ToUniversalTime() }
    $level = @('')
    while ($level.Count -gt 0 -and -not $walk.Cut) { $level = @(Read-WalkLevel -Walk $walk -Ask $Ask -Level $level) }
    $mine = @($walk.Sums.Values | Where-Object { -not $_.Own })
    $busy = @()
    if ($Ask.Loose) { $busy = @($mine | Where-Object { $_.Name -and $_.Newest -ge $begin.AddDays(-1) } | ForEach-Object { $_.Name }) }
    $out = Get-WalkAnswer -Ask $Ask -Mine $mine -Own @($walk.Sums.Values | Where-Object { $_.Own }) -Busy $busy
    $file = { param($one) @{ Path = $one.Path; Bytes = $one.Bytes; Written = (Get-WalkTime -Time $one.Written); Own = [bool]$one.Own } }
    $out += @{ At = (Get-WalkTime -Time $begin); Cut = $walk.Cut; List = @(Get-WalkList -Walk $walk -Ask $Ask | ForEach-Object { & $file $_ })
        Found = @($walk.Found | ForEach-Object { & $file $_ }); Links = @($walk.Links | Select-Object -First 20); LinkCount = $walk.Links.Count
        Shut = @($walk.Shut | Select-Object -First 20); ShutCount = $walk.Shut.Count
        Closed = @($walk.Closed | Select-Object -First 20); ClosedCount = $walk.Closed.Count }
    $out
}

# How a person names a place: a cluster disk by its name, a shared volume by its folder, a drive with its server.
function Get-DownFilePlaceName {
    param($Place)
    if ($Place.Kind -eq 'disk') { return "the cluster disk $($Place.Name)" }
    if ($Place.Kind -eq 'shared') { return "$($Place.Name)" }
    if ($Place.System) { return "$($Place.System) of $($Place.On)" }
    return "$($Place.Name) of $($Place.On)"
}

# Reads one place, on the first of its servers that can: @{ Place; Name; Through; Seen; Why; Was; Kept; Late }. Seen: the answer of the walk, or
# $null when no server gave one: Why says it then. Was: what the yes on file ($Yes) says of this place, or $null. Kept and Late: the files that
# a record names (Get-DownFileSorted). It throws nothing.
function Read-DownFilePlace {
    param($Place, $Known, $Yes)
    $mine = @(Get-DownFileKnownIn -Place $Place -Known $Known)
    $was = @($Yes.places | Where-Object { $_ -and "$($_.key)" -eq $Place.Key })[0]
    $out = @{ Place = $Place; Name = (Get-DownFilePlaceName -Place $Place); Through = ''; Seen = $null; Why = 'no server of the old cluster can read it now'
        Was = $was; Kept = @(); Late = @() }
    $ask = @{ Minutes = $script:DownFileMinutes; Big = $script:DownFileBig; New = $script:DownFileNew; Quiet = $script:DownFileQuiet; Heavy = [long]100MB
        Deep = @('Users'); Known = @($mine | ForEach-Object { $_.Short }); Since = (ConvertTo-DrainTime $was.readAt)
        Busy = @("$($was.busy)" -split '\|' | Where-Object { $_ }) }
    foreach ($key in 'Root', 'Leave', 'Enter', 'Own', 'OwnFiles', 'Whole', 'Picks', 'Huge', 'Loose') { $ask[$key] = $Place[$key] }
    foreach ($door in @($Place.At)) {
        try {
            $answer = Invoke-ChapterTwoOnServer -Server $door.Fqdn -Script $script:DownFileWalk -Arguments @($ask)
            $out.Seen = @($answer | Where-Object { $_ -is [System.Collections.IDictionary] -and $_.At })[0]
            if (-not $out.Seen) { throw 'it gave no answer' }
            $out.Through = $door.Name; $out.Why = ''
            break
        }
        catch { $out.Why = "$($door.Name): $(Get-GuardProblem -Problem $_)" }
    }
    $sorted = Get-DownFileSorted -Place $Place -Mine $mine -Found $out.Seen.Found
    $out.Kept = $sorted.Kept; $out.Late = $sorted.Late
    return $out
}
