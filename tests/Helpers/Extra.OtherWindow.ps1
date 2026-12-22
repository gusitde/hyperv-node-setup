# Another window of the wizard on the same folder: what task 9.2 saves there while a task of steps 9 to 14 works in this one,
# and what the parameters file then holds of the servers. The two functions use the product's own functions of the test file
# that calls them. Fictional names only. ASCII only.

# What task 9.2 in the other window saves: the plan with these servers, in this order, and the notes that go with them.
function global:Set-HVOtherWindow {
    param([int[]]$Numbers)
    $servers = @($Numbers | ForEach-Object { [ordered]@{ name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" } })
    for ($i = 0; $i -lt $servers.Count; $i++) { $servers[$i].order = $i + 1 }
    $sections = [ordered]@{ servers = $servers }
    $notes = Get-ParametersMovedNotes -File (Read-ChapterTwoParameters) -Servers $servers
    foreach ($name in @($notes.Keys)) { $sections[$name] = $notes[$name] }
    Save-ChapterTwoParameters -Sections $sections
}

# The other window saves its plan once, at the moment at which a mock calls this: $global:HVSwap holds the servers.
function global:Invoke-HVOtherWindow {
    if (-not $global:HVSwap) { return }
    $numbers = $global:HVSwap
    $global:HVSwap = $null
    Set-HVOtherWindow -Numbers $numbers
}

# The lists of the notes as one text: what each holds for server 1 and for server 2 of the plan.
function global:Get-HVNotesText {
    $file = Read-ChapterTwoParameters
    $lists = @($file.prepare.namesToday, $file.install.bootDisks, $file.install.readBefore, $file.install.started, $file.install.done)
    return (@($lists | ForEach-Object { "$($_.'1')+$($_.'2')" }) -join '|')
}
