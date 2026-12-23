# What steps 12 to 14 note of a server: the name under which it is reached today, and what the install read and did on it.
# In the parameters file a note stands under the service tag of its server, so that it stays with it when somebody changes the
# list of the servers by hand. The wizard counts the servers by their place in the list: each read gives a note the number
# that its server has now, and each write puts the tag back.

# The number of each service tag in the list: @{ tag = '1' }. A tag that stands there twice names no server.
function Get-ChapterTwoTagNumbers {
    param([object[]]$Servers)
    $numbers = @{}
    $place = 0
    foreach ($server in @($Servers | Where-Object { $_ })) {
        $place++
        $tag = "$($server.serviceTag)".Trim()
        if (-not $tag) { continue }
        if ($numbers.ContainsKey($tag)) { $numbers[$tag] = '' } else { $numbers[$tag] = "$place" }
    }
    return $numbers
}

# A section of notes (prepare or install) with other keys: $Key gives the new key for an old one, or '' for a note that goes
# away. When two notes get the same key, the later one stays.
function Get-ChapterTwoNotesUnder {
    param($Section, [scriptblock]$Key)
    $lists = [ordered]@{}
    foreach ($list in @($Section.PSObject.Properties | Where-Object { $_ })) {
        $notes = [ordered]@{}
        foreach ($note in @($list.Value.PSObject.Properties | Where-Object { $_ })) {
            $under = "$(& $Key $note.Name)"
            if ($under) { $notes[$under] = $note.Value }
        }
        $lists[$list.Name] = [pscustomobject]$notes
    }
    return [pscustomobject]$lists
}

# The sections as they were read from the file, with each note under the number that its server has in the list now. A note
# under a number was written by a version before 2.7.0: it stays under it, and it is newer than one under a tag, for this
# version writes tags. A note of a server that is not in the list goes away: a missing name makes task 14.7 ask more, a wrong
# one makes it ask less.
function ConvertTo-ChapterTwoNumberNotes {
    param([System.Collections.IDictionary]$Sections)
    $count = @($Sections['servers'] | Where-Object { $_ }).Count
    if ($count -eq 0) { return $Sections }
    $numbers = Get-ChapterTwoTagNumbers -Servers @($Sections['servers'])
    $under = { param($name) if ($name -notmatch '\A\d{1,2}\z') { $numbers[$name] } elseif ([int]$name -le $count) { $name } }
    foreach ($section in @('prepare', 'install' | Where-Object { $Sections[$_] })) {
        $Sections[$section] = Get-ChapterTwoNotesUnder -Section $Sections[$section] -Key $under
    }
    return $Sections
}

# The sections as they go into the file, with each note under the service tag of its server. $Servers: the list in which the
# numbers of these notes are the places. A server that has no tag of its own keeps its number.
function ConvertTo-ChapterTwoTagNotes {
    param([System.Collections.IDictionary]$Sections, [object[]]$Servers)
    $numbers = Get-ChapterTwoTagNumbers -Servers $Servers
    $tags = @{}
    foreach ($tag in @($numbers.Keys | Where-Object { $numbers[$_] })) { $tags[$numbers[$tag]] = $tag }
    $under = { param($name) if ($tags["$name"]) { $tags["$name"] } else { $name } }
    $out = [ordered]@{}
    foreach ($section in @($Sections.Keys)) {
        $out[$section] = $Sections[$section]
        if ($section -notin 'prepare', 'install' -or -not $Sections[$section]) { continue }
        $plain = ConvertTo-Json -InputObject $Sections[$section] -Depth 6 | ConvertFrom-Json
        $out[$section] = Get-ChapterTwoNotesUnder -Section $plain -Key $under
    }
    return $out
}

# Puts together what goes into the file, in $All: what the file says now ($Now), and what a task gives ($Given) in its place. A
# number in the file is a place in the list of the file; a number in what the task gives is a place in the list that the task
# gives with it, or else in that of the file. So a list alone, given without notes, leaves every note with its server.
function Join-ChapterTwoSections {
    param([System.Collections.IDictionary]$All, [System.Collections.IDictionary]$Now, [System.Collections.IDictionary]$Given)
    $old = ConvertTo-ChapterTwoTagNotes -Sections $Now -Servers @($Now['servers'])
    foreach ($name in @($old.Keys)) { $All[$name] = $old[$name] }
    $list = @($All['servers'])
    if ($Given.Contains('servers')) { $list = @($Given['servers']) }
    $new = ConvertTo-ChapterTwoTagNotes -Sections $Given -Servers $list
    foreach ($name in @($new.Keys)) { $All[$name] = $new[$name] }
}

# Notes the name under which a server is reached today, under the server of the plan that carries its service tag, and
# returns that server. The plan is read here once more: another window can have changed it since the questions. A name
# belongs to one server: where it still stands under another one, it goes away there.
function Save-ChapterTwoNameToday {
    param([string]$Tag, [string]$Node)
    return (Invoke-ChapterTwoAlone {
            Assert-ChapterTwoParametersWritable
            $file = Read-ChapterTwoParameters
            $server = Get-HandServerOfTag -File $file -Tag $Tag -Node $Node
            $first = ($Node -split '\.')[0]
            $others = @($file.prepare.namesToday.PSObject.Properties | Where-Object { $_ -and ("$($_.Value)" -split '\.')[0] -ne $first })
            $names = [ordered]@{}
            foreach ($known in $others) { $names[$known.Name] = "$($known.Value)" }
            $names["$($server.order)"] = $Node
            Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = $names } })
            $server
        })
}

# Writes a note without which the task can go on. When it cannot be written, $Lost says what is not noted, and what follows.
function Save-ChapterTwoNote {
    param([scriptblock]$Work, [string]$Lost)
    try { $null = Invoke-ChapterTwoAlone $Work }
    catch { Write-Line 'WARN' "$Lost (the reason: $((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()))" }
}
