# Whose files lie in the folder that a VM of step 16 is to fill, and who still uses the old disk files that a move kept. Every
# node of a cluster sees the same volumes: a folder that was looked at on AZN-01 can be that of a VM that is registered on AZN-02.
# So every node of that cluster is asked which of its VMs has something there. Files are called a part of a copy only when each
# of them answered and none has: whoever reads that deletes them. While one node is not asked, whose files these are is not
# known, and that is what the step says.

# The VMs that are registered on one node, each with every place that it uses (Paths): its folder, those of its checkpoints and of
# its paging file, its disk files, and the disks that these stand on. An error goes to the caller.
function Get-AcrossNodeVms {
    param([string]$Fqdn)
    foreach ($vm in @(Get-VM -ComputerName $Fqdn -ErrorAction Stop)) {
        $paths = @("$($vm.Path)", "$($vm.SnapshotFileLocation)", "$($vm.SmartPagingFilePath)")
        foreach ($disk in @(Get-MoveDiskFiles -Vm $vm -Fqdn $Fqdn)) { $paths += @("$($disk.Path)") + @($disk.Parents) }
        @{ Id = "$($vm.VMId)"; Name = "$($vm.Name)"; Paths = @($paths | Where-Object { $_ }) }
    }
}

# Whether a path is one of these places (a file or a folder), or lies in one of them.
function Test-AcrossPathIn {
    param([string]$Path, [string[]]$Places)
    $look = "$Path".TrimEnd('\')
    foreach ($place in @($Places | Where-Object { $_ })) {
        $root = "$place".TrimEnd('\')
        if ($look -eq $root -or $look.StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# Who uses these places of a cluster now: @{ Vms; Dark }. Vms: each VM that has something there, with the node that it is on (On).
# Dark: the nodes of which that is not known, as sentences: they were not asked for the VM ($Where: Find-AcrossVm), or their VMs
# could not be read.
function Read-AcrossUsers {
    param($Cluster, $Where, [string[]]$Places)
    $out = @{ Vms = @(); Dark = @() }
    $mute = @{}
    foreach ($one in @($Where.Unasked | Where-Object { $_ })) { $mute["$($one.Name)"] = "$($one.Why)" }
    foreach ($name in @($Where.Unread | Where-Object { $_ })) { $mute["$name"] = 'no answer' }
    foreach ($node in @($Cluster.Nodes | Where-Object { $_ })) {
        $name = "$($node.Name)"
        if ($mute.ContainsKey($name)) { $out.Dark += "$name did not say which VMs it has ($($mute[$name]))"; continue }
        try { $vms = @(Get-AcrossNodeVms -Fqdn "$($node.Fqdn)") }
        catch { $out.Dark += "the VMs of $name could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))"; continue }
        foreach ($vm in $vms) {
            if (@($vm.Paths | Where-Object { Test-AcrossPathIn -Path $_ -Places $Places }).Count -eq 0) { continue }
            $vm.On = $name
            $out.Vms += $vm
        }
    }
    return $out
}

# These VMs as names for a sentence.
function Get-AcrossUserText {
    param([object[]]$Vms)
    return (@($Vms | Where-Object { $_ } | ForEach-Object { "$($_.Name) on $($_.On)" }) -join ' and ')
}

# Whose the files in a folder of a cluster are, seen from one VM ($Id): @{ Of; Say }. Of: own (the VM itself has its folder or a
# disk there), other (another VM has: Say names it), unknown (Say: why), or nobody.
function Get-AcrossFolderOwner {
    param($Cluster, $Where, [string]$Folder, [string]$Id)
    $use = Read-AcrossUsers -Cluster $Cluster -Where $Where -Places @($Folder)
    if (@($use.Vms | Where-Object { "$($_.Id)" -eq $Id }).Count -gt 0) { return @{ Of = 'own'; Say = '' } }
    if ($use.Vms.Count -gt 0) { return @{ Of = 'other'; Say = (Get-AcrossUserText -Vms $use.Vms) } }
    $held = @($Where.Held | Where-Object { $_ -and "$($_.Cluster)" -eq "$($Cluster.Name)" })
    $dark = @($use.Dark) + @(Get-AcrossHeldSaid -Held $held)
    if ($dark.Count -gt 0) { return @{ Of = 'unknown'; Say = ($dark -join '; ') } }
    return @{ Of = 'nobody'; Say = '' }
}

# The old disk files of a VM that an earlier move kept in a folder of a cluster, by their names: from the record of this step (the
# move left that cluster) and from that of step 5 (it left a node of that cluster). The same folder on another cluster holds
# other files, and may hold the VM of today. $After: only the moves of this step that began after that time: a run that copies
# into a folder found it without files, so what was kept there before is gone.
function Get-AcrossKeptNames {
    param($Cluster, [string]$Id, [string]$Folder, [string]$After = '')
    $nodes = @($Cluster.Nodes | ForEach-Object { "$($_.Name)" })
    $moves = @((Read-AcrossRecord).Moves | Where-Object { "$($_.fromCluster)" -eq "$($Cluster.Name)" -and "$($_.startedAt)" -gt $After })
    if (-not $After) { $moves += @((Read-MoveRecord).Moves | Where-Object { $nodes -contains ("$($_.from)" -split '\.')[0] }) }
    $paths = @($moves | Where-Object { "$($_.id)" -eq $Id } | ForEach-Object { $_.kept } | Where-Object { $_ })
    return @($paths | Where-Object { Test-AcrossPathIn -Path "$_" -Places @($Folder) } | ForEach-Object { ("$_" -split '\\')[-1] })
}

# Whose files stop the move of a VM into its folder, as the end of that reason. A VM that has something there is named, and so is
# a node that did not say it: then nothing there is to be deleted. Else, when a record of the wizard knows them: the part of a copy
# that a run of this step left when it was cut off, or the old disk files that an earlier move of this VM kept there. '' when neither
# knows them. A file in the folder that is not one of these is named: it is not to be deleted with them.
function Get-AcrossFolderHint {
    param($Ctx, $Plan, $Where)
    $folder = "$($Plan.Folder)".TrimEnd('\')
    $owner = Get-AcrossFolderOwner -Cluster $Ctx.Scan.To -Where $Where -Folder $folder -Id $Ctx.Id
    if ($owner.Of -eq 'other') { return "They belong to $($owner.Say): delete nothing there, and choose another volume in task 16.2" }
    if ($owner.Of -eq 'unknown') { return "Whose they are is not known: $($owner.Say). Delete nothing there" }
    if ($owner.Of -eq 'own') { return 'They are its own: delete nothing there' }
    $cut = @($Ctx.Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq $Ctx.Id -and "$($_.Entry.toCluster)" -eq "$($Ctx.Scan.To.Name)" } |
            Where-Object { "$($_.Entry.toFolder)".TrimEnd('\') -eq $folder })[-1]
    $mine = @(Get-AcrossKeptNames -Cluster $Ctx.Scan.To -Id $Ctx.Id -Folder $folder -After "$($cut.Entry.startedAt)")
    $who = 'They are old disk files that an earlier move of it kept there'
    if ($cut -and $mine.Count -eq 0) {
        $who = "They are the part of its copy that the run of $($cut.Entry.startedAt) left when it was cut off"
        $mine = @($Ctx.Row.files | ForEach-Object { ("$($_.Path)" -split '\\')[-1] })
    }
    if ($mine.Count -eq 0) { return '' }
    $all = @((Get-NodeFolderFiles -Fqdn "$($Ctx.Scan.Node.Fqdn)" -Path $folder -Max 200).Files)
    $other = @($all | Where-Object { $mine -notcontains "$_" -and "$_" -notlike "$($Ctx.Id).*" })
    if ($other.Count -gt 0) { return "$who, but not $($other -join ', '): delete only what is no longer needed, then run this step again" }
    return "${who}: delete them there, then run this step again"
}

# The reasons of task V.1 with that hint at the end of the one that names the files in the folder.
function Add-AcrossFolderHint {
    param([object[]]$Reasons, [string]$Hint)
    foreach ($why in @($Reasons)) {
        if ($Hint -and "$why" -like 'the folder for it on * holds files*') { "$why. $Hint" } else { $why }
    }
}
