# Task 7.5 for real: the rights of the Active Directory account. It reads, from the access list of the place that
# task 7.2 named, whether the account in Active Directory of the person who does the work may make units there: the
# right in the directory that step 8 gives in this version (task 8.6). It changes nothing and asks nothing. A right
# that is not held does not stop the step: the row of this task then reads GAPS. The rights on the old cluster (to
# delete its accounts and its DNS records) and the delegation of chapter 1 are not read in this version.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep7x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-RightsDirectoryLeftOut }
    $step.Action = { param($c, $s) Invoke-RightsDirectoryStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-RightsDirectoryStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it reads the account and the place that task 7.2 wrote, with the
# commands for Active Directory.
function Get-RightsDirectoryLeftOut {
    $tool = @(Get-ChapterTwoToolState | Where-Object { $_.Tool.Name -eq 'RSAT-AD-PowerShell' -and $_.State -ne 'there' })
    if ($tool.Count -gt 0) { return 'a tool for it is not on this server (RSAT-AD-PowerShell): task 7.1 installs it' }
    $file = Read-ChapterTwoParameters
    if ("$($file.who.worker.directoryAccount)" -and "$($file.directory.unitPlace)") { return '' }
    return 'task 7.2 has not said yet who does the work and where: it writes the account and the place that are read here'
}

# True when the account that runs the wizard is an administrator of the domain or of the forest: its groups, as
# Windows holds them for this session, end in -512 or -519.
function Test-ChapterTwoRunningAdmin {
    return (@(Get-ChapterTwoRunningGroups | Where-Object { $_ -match '-(512|519)\z' }).Count -gt 0)
}

# The line for an OU that was made for the new cluster beforehand (task 7.2): no right to make an OU is needed, so
# none is read or given; the OU is read to be there. Task 9.3 reads it as Microsoft's tool prepares one.
function Get-RightsDirectoryUnitLine {
    param($Directory)
    $path = "OU=$($Directory.unit),$($Directory.unitPlace)"
    $line = @{ Id = 'R-1'; Text = 'The OU made for the new cluster beforehand is there' }
    try { $there = [bool](Test-ChapterTwoDirectoryPath -Path $path) }
    catch { return (New-ChapterTwoLineUnread @line -Problem $_) }
    if (-not $there) { return (New-ChapterTwoLine @line -Result 'MISSING' -Found "Active Directory has no OU $path" -Do 'Task 7.2 names the OU again.') }
    $found = "$path is there: no right to make an OU is needed. Task 9.3 reads it as Microsoft's tool prepares one"
    return (New-ChapterTwoLine @line -Result 'OK' -Found $found)
}

# The lines about the rights in Active Directory of one account, by its name and its security identifier. A right
# counts when the access list of its object gives it to the account itself. An administrator of the domain who sits
# at this console holds every right through its group: its lines are OK without a look at the access lists. $Do: what
# gives a right that is missing.
function Get-RightsDirectoryLines {
    param($Directory, [string]$Name, [string]$Sid, [string]$Do)
    if ($Directory.unitThere) { return @(Get-RightsDirectoryUnitLine -Directory $Directory) }
    $give = @{ Directory = $Directory; Worker = @{ Directory = @{ Name = $Name; Sid = $Sid } } }
    $own = ($Sid -and $Sid -eq (Get-ChapterTwoRunningSid))
    $admin = ($own -and (Test-ChapterTwoRunningAdmin))
    if (-not $admin) { return @(Get-GiveDirectoryLines -Give $give -Do $Do) }
    $found = 'the account is an administrator of the domain: it may'
    return @(Get-GiveDirectoryRights -Give $give | ForEach-Object { New-ChapterTwoLine -Id $_.Id -Text $_.Text -Result 'OK' -Found $found })
}

# The lines for the account that task 7.2 wrote. An account that cannot be looked up (the directory does not answer),
# or that the directory does not have any more, makes every line NOT CHECKED with the reason: nothing can be said of
# its rights, and the step reads on.
function Get-RightsDirectoryAccountLines {
    param($File, [string]$Name)
    if ($File.directory.unitThere) { return @(Get-RightsDirectoryUnitLine -Directory $File.directory) }
    $rights = @(Get-GiveDirectoryRights -Give @{ Directory = $File.directory })
    try { $user = Get-ChapterTwoDirectoryUser -SignIn $Name }
    catch {
        $problem = $_
        return @($rights | ForEach-Object { New-ChapterTwoLineUnread -Id $_.Id -Text $_.Text -Problem $problem })
    }
    if (-not $user) {
        $gone = @{ Result = 'NOT CHECKED'; Found = "Active Directory has no account $Name"; Do = 'Task 7.2 names the account again.' }
        return @($rights | ForEach-Object { New-ChapterTwoLine -Id $_.Id -Text $_.Text @gone })
    }
    return @(Get-RightsDirectoryLines -Directory $File.directory -Name $Name -Sid "$($user.Sid)" -Do (Get-RightsDirectoryGiver -File $File))
}

# What gives a right in Active Directory that is missing: task 8.6 of step 8, for the account of another person.
# When one account gives the rights and does the work, step 8 gives it no right there: task 8.6 is then left out.
function Get-RightsDirectoryGiver {
    param($File)
    if ("$($File.who.answeredBy)" -ne 'both') { return 'Step 8 gives it (task 8.6).' }
    return 'An administrator of the domain gives it: for one account that gives the rights and does the work, step 8 gives none here.'
}

# The work of the task: whose rights, where, then the lines.
function Invoke-RightsDirectoryStep {
    param($Ctx, $Step)
    $file = Read-ChapterTwoParameters
    $name = "$($file.who.worker.directoryAccount)"
    $note = "The rights of $name in $($file.directory.unitPlace). $(Get-RightsDirectoryGiver -File $file)"
    if ($file.directory.unitThere) { $note = "The OU $($file.directory.unit) was made for the new cluster beforehand: no right to make one is needed." }
    else { Write-Line 'INFO' "The rights of $name in Active Directory are read. Where: $($file.directory.unitPlace)." }
    $Step.Data.Lines = @(Get-RightsDirectoryAccountLines -File $file -Name $name)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Add-ResultPart -Ctx $Ctx -Key 'directory' -Lines $Step.Data.Lines -Note $note
}

# Reads the task back: every right is held, or the task has gaps and says which lines.
function Test-RightsDirectoryStep {
    param($Step)
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good (Get-ChapterTwoLinesText -Lines $lines) -Gaps:($open -gt 0))
}
