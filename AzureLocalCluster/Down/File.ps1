# What the nine tasks of step 17 share: the list of step 17 (HyperV-Node.takedown.json, its path and its guard: Guard/Lists.ps1). It is
# written while the old cluster still answers, and is all that is left of it when its servers are erased. Its sections, each written
# as a whole by one task: cluster and nodes and list (17.3), files and backup (17.2), registered (17.5, 17.6) and released (17.6, then
# steps 13 and 14 through the guard). Reading a section is Read-GuardFile. What a task read in this run stays in $Ctx.Down.

# What this run knows of the old cluster: the table in $Ctx.Down, made when the first task asks for it.
function Get-DownRun {
    param($Ctx)
    if (-not $Ctx.Down) {
        $Ctx.Down = @{ Name = ''; Place = ''; Node = ''; Kind = ''; Nodes = @(); Vms = @(); Given = @{}; Lines = @(); New = $null; FileLines = @()
            Listed = $false }
    }
    return $Ctx.Down
}

# Writes sections of the list; every other section stays as it is. It throws when the file cannot be read, or is that of another server.
function Save-DownSections {
    param([System.Collections.IDictionary]$Sections)
    $path = Get-GuardFilePath -Kind 'takedown'
    $with = @{ Path = $path; What = $script:GuardFiles.takedown.What; Note = $script:GuardFiles.takedown.Note }
    Invoke-ChapterTwoAlone -Path $path { Save-ChapterTwoFile @with -Sections $Sections }
}

# The releases that task 17.6 wrote: @{ Tag; Name; State; ReadAt } each (the states: $script:GuardStates).
function Get-DownReleases {
    $released = (Read-GuardFile -Kind 'takedown')['released']
    if (-not $released) { return }
    foreach ($entry in @($released.PSObject.Properties | Where-Object { $_.Value })) {
        $one = Get-GuardRelease -Tag $entry.Name
        $one.Tag = $entry.Name
        $one
    }
}

# Why tasks 17.1 to 17.6 are left out, or '': the servers are released already, and what these tasks prove was proven then. What is left
# is the work of steps 13, 14 and 18, and of the tasks after them.
function Get-DownReleasedWhy {
    $all = @(Get-DownReleases)
    if ($all.Count -eq 0) { return '' }
    $said = @($all | ForEach-Object { "$($_.Name) ($($_.State))" }) -join ', '
    return "the servers are released already: $said. The step goes on with task 17.7"
}

# The servers of the list, each @{ Name; Tag; Gone; Why }. Gone: its old system is proven to be gone: its release says cleared, or its
# service tag is that of a node of the new cluster, read now. Why: what is not proven of a server, in a sentence. A new cluster that
# cannot be read proves nothing: the reason stands in Why of every server that is not cleared.
function Get-DownServers {
    $list = Read-GuardFile -Kind 'takedown'
    $nodes = @($list['nodes'] | Where-Object { $_ })
    $states = @{}
    foreach ($one in @(Get-DownReleases)) { $states["$($one.Tag)"] = "$($one.State)" }
    $tags = @(); $doubt = ''
    if (@($nodes | Where-Object { $states["$($_.tag)"] -ne 'cleared' }).Count -gt 0) {
        try { $tags = @(Get-GuardNewTags -Place (Get-FormPlace)) }
        catch { $doubt = "the new cluster could not be read ($(Get-GuardProblem -Problem $_))" }
    }
    foreach ($node in $nodes) {
        $tag = "$($node.tag)"
        $gone = $tag -and ($states[$tag] -eq 'cleared' -or $tags -contains $tag)
        @{ Name = "$($node.name)"; Tag = $tag; Gone = [bool]$gone; Why = (Get-DownServerWhy -Tag $tag -Gone $gone -State "$($states[$tag])" -Doubt $doubt) }
    }
}

# What is not proven of one old server, or ''.
function Get-DownServerWhy {
    param([string]$Tag, [bool]$Gone, [string]$State, [string]$Doubt)
    if ($Gone) { return '' }
    if (-not $Tag) { return 'its service tag is not known' }
    if ($Doubt) { return $Doubt }
    if ($State) { return "its release says '$State', not yet cleared" }
    return 'it is not released'
}
