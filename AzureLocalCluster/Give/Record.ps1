# The record of what step 8 made and gave: one file next to the script, HyperV-Node.rights-given.json. A thing is
# noted in it at once when it is made or given, before the next one: what was given for the work is taken back after
# the work, and only the record says exactly what that is. No password is in it. Like the parameters file it names
# the server that wrote it, and it is never written over when it cannot be read.

function Get-ChapterTwoGivenPath {
    return (Get-OutputPath -Name 'HyperV-Node.rights-given.json')
}

# What the record holds, as a list in the order it was noted: empty when there is no record.
function Read-ChapterTwoGiven {
    return @(@((Get-ChapterTwoFileState -Path (Get-ChapterTwoGivenPath)).Sections.given) | Where-Object { $_ })
}

# Throws, with what to do, when the record is there and may not be written over. A task that gives asks this before
# its first change: nothing is given that could not be noted.
function Assert-ChapterTwoGivenWritable {
    Assert-ChapterTwoFileWritable -Path (Get-ChapterTwoGivenPath) -What 'the record of the rights'
}

# Notes one thing that was made or given: What ('resource group', 'provider', 'role', 'directory right', and from
# step 15 'vault', 'witness', 'device' or 'cluster'), its Name,
# Where it holds, To which account ('' when it is given to nobody), and the Id that Azure gave it (for a right in
# Active Directory: the entry of the access list, in the directory's words). When, and By whom, are noted with it.
# A thing is in the record once: when it is noted again (a task that was tried again), the new note takes the place
# of the old one.
function Add-ChapterTwoGiven {
    param([string]$What, [string]$Name, [string]$Where, [string]$To = '', [string]$Id = '', [string]$By = '')
    $entry = [ordered]@{ what = $What; name = $Name; where = $Where; to = $To; id = $Id; at = (Get-TimeStamp); by = $By }
    $same = { param($old) "$($old.what)|$($old.name)|$($old.where)|$($old.to)" -eq "$What|$Name|$Where|$To" }
    $note = 'What step 8 of Setup-HyperVNode made and gave, noted at once, so that it can be taken back. No password is in this file.'
    Invoke-ChapterTwoAlone -Path (Get-ChapterTwoGivenPath) {
        $all = @(Read-ChapterTwoGiven | Where-Object { -not (& $same $_) }) + @([pscustomobject]$entry)
        Save-ChapterTwoFile -Path (Get-ChapterTwoGivenPath) -What 'the record of the rights' -Note $note -Sections ([ordered]@{ given = $all })
    }
}
