# Whose files lie in the folder that a VM of step 16 is to fill, and who still uses the old disk files that a move kept. Every
# node of a cluster sees the same volumes: a folder that was looked at on AZN-01 can be that of a VM that is registered on AZN-02.
# So every node of that cluster is asked which of its VMs has something there, and the cluster whether it has a role whose VM no
# node shows. Files are called a part of a copy only when each of them answered and none has: whoever reads that deletes them.
# While one node is not asked, or one VM is hidden, whose files these are is not known, and that is what the step says.

# How many names of the files in a folder are read. There may be more: then the rest is named as files that nobody knows.
$script:AcrossFolderMax = 200

# The VMs that are registered on one node, each with every place that it uses (Paths): its folder, those of its checkpoints and of
# its paging file, its disk files and those of its checkpoints, and the disks that these stand on. An error goes to the caller.
function Get-AcrossNodeVms {
    param([string]$Fqdn)
    foreach ($vm in @(Get-VM -ComputerName $Fqdn -ErrorAction Stop)) {
        $paths = @("$($vm.Path)", "$($vm.SnapshotFileLocation)", "$($vm.SmartPagingFilePath)")
        foreach ($disk in @(Get-MoveUsedFiles -Vm $vm -Fqdn $Fqdn)) { $paths += @("$($disk.Path)") + @($disk.Parents) }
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

# The roles of a cluster whose VM none of its nodes shows, as a sentence without its full stop, or ''. $Seen: the ids of the VMs that
# its nodes showed. $Mute: the nodes that did not say theirs; a role on one of them is said with that node. Which files the VM of
# such a role uses, nobody sees until the role is started again.
function Get-AcrossHiddenSaid {
    param($Cluster, [string[]]$Seen, [string[]]$Mute)
    try { $all = @(Get-ClusterHiddenVMs -Cluster "$($Cluster.Address)" -Seen $Seen) }
    catch { return "the roles of $($Cluster.Name) could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))" }
    $all = @($all | Where-Object { $_ -and $Mute -notcontains (Get-AcrossNameOf -Cluster $Cluster -Own "$($_.Owner)") })
    if ($all.Count -eq 0) { return '' }
    $names = @($all | ForEach-Object { "'$($_.Role)'" }) -join ', '
    return "$($Cluster.Name) has $($all.Count) role(s) whose VM none of its nodes shows: $names (a role that is stopped hides its VM)"
}

# Who uses these places of a cluster now: @{ Vms; Dark; Held }. Vms: each VM that has something there, with the node that it is on
# (On). Dark: the nodes of which that is not known, as sentences: they were not asked for the VM ($Where: Find-AcrossVm), or their
# VMs could not be read. Held: the roles whose VM no node shows, or that the roles could not be read (Get-AcrossHiddenSaid), or ''.
function Read-AcrossUsers {
    param($Cluster, $Where, [string[]]$Places)
    Write-Line 'INFO' "Reading which files the VMs of $($Cluster.Name) use: every disk of every VM, which takes some time ..."
    $out = @{ Vms = @(); Dark = @(); Held = '' }
    $mute = @{}
    $seen = @()
    foreach ($one in @($Where.Unasked | Where-Object { $_ })) { $mute["$($one.Name)"] = "$($one.Why)" }
    foreach ($name in @($Where.Unread | Where-Object { $_ })) { $mute["$name"] = 'no answer' }
    foreach ($node in @($Cluster.Nodes | Where-Object { $_ -and -not "$($_.Now)" })) {
        $name = "$($node.Name)"
        if ($mute.ContainsKey($name)) { $out.Dark += "$name did not say which VMs it has ($($mute[$name]))"; continue }
        try { $vms = @(Get-AcrossNodeVms -Fqdn "$($node.Fqdn)") }
        catch { $mute[$name] = 'unread'; $out.Dark += "the VMs of $name could not be read ($((Get-MoveErrorLine $_).TrimEnd('.')))"; continue }
        $seen += @($vms | ForEach-Object { "$($_.Id)" })
        foreach ($vm in @($vms | Where-Object { @($_.Paths | Where-Object { Test-AcrossPathIn -Path $_ -Places $Places }).Count -gt 0 })) {
            $vm.On = $name
            $out.Vms += $vm
        }
    }
    $out.Held = Get-AcrossHiddenSaid -Cluster $Cluster -Seen $seen -Mute @($mute.Keys)
    return $out
}

# These VMs as names for a sentence.
function Get-AcrossUserText {
    param([object[]]$Vms)
    return (@($Vms | Where-Object { $_ } | ForEach-Object { "$($_.Name) on $($_.On)" }) -join ' and ')
}

# Whose the files in a folder of a cluster are, seen from one VM ($Id): @{ Of; Say }. Of: own (the VM itself has its folder or a
# disk there), other (another VM has: Say names it), unknown (Say: why: a node did not answer, or a role hides its VM, which can
# be this one), or nobody.
function Get-AcrossFolderOwner {
    param($Cluster, $Where, [string]$Folder, [string]$Id)
    $use = Read-AcrossUsers -Cluster $Cluster -Where $Where -Places @($Folder)
    if (@($use.Vms | Where-Object { "$($_.Id)" -eq $Id }).Count -gt 0) { return @{ Of = 'own'; Say = '' } }
    if ($use.Vms.Count -gt 0) { return @{ Of = 'other'; Say = (Get-AcrossUserText -Vms $use.Vms) } }
    $dark = @(@($use.Dark) + @($use.Held) | Where-Object { $_ })
    if ($dark.Count -gt 0) { return @{ Of = 'unknown'; Say = ($dark -join '; ') } }
    return @{ Of = 'nobody'; Say = '' }
}

# The old disk files of a VM that an earlier move kept in a folder of a cluster, by their names: from the record of this step (the
# move left that cluster) and from that of step 5 (it left a node of that cluster). The same folder on another cluster holds
# other files, and may hold the VM of today: a move of step 5 names no cluster, so it counts only for the one that the proof of the path
# names, when it was made after that proof, and not for a node whose name stands in both clusters. $After: only the moves of this step
# that began after that time: a run that copies into a folder found it without files, so what was kept there before is gone.
function Get-AcrossKeptNames {
    param($Cluster, [string]$Id, [string]$Folder, [string]$After = '')
    $nodes = @($Cluster.Nodes | Where-Object { $_ -and -not $_.Twin } | ForEach-Object { Get-AcrossOwn -Node $_ })
    $moves = @((Read-AcrossRecord).Moves | Where-Object { "$($_.fromCluster)" -eq "$($Cluster.Name)" -and "$($_.startedAt)" -gt $After })
    $five = Read-MoveRecord
    if (-not $After -and "$($five.Proof.cluster)" -eq "$($Cluster.Name)") {
        $moves += @($five.Moves | Where-Object { $nodes -contains ("$($_.from)" -split '\.')[0] -and "$($_.at)" -ge "$($five.Proof.at)" })
    }
    $paths = @($moves | Where-Object { "$($_.id)" -eq $Id } | ForEach-Object { $_.kept } | Where-Object { $_ })
    return @($paths | Where-Object { Test-AcrossPathIn -Path "$_" -Places @($Folder) } | ForEach-Object { ("$_" -split '\\')[-1] })
}

# Whether a file holds changes of one of these disks, as a checkpoint makes it: <the disk>_<an id>.avhdx. Option B copies such files.
function Test-AcrossChanges {
    param([string]$File, [string[]]$Disks)
    if ("$File" -notmatch '\A(.+)_[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\.avhdx?\z') { return $false }
    $of = $Matches[1]
    return (@($Disks | Where-Object { [System.IO.Path]::GetFileNameWithoutExtension("$_") -eq $of }).Count -gt 0)
}

# The files of a folder that no VM uses, by what the records say of them: @{ Kept; Copy; Other }. Kept: an old disk file that an
# earlier move of the VM left there ($Kept: their names). Copy: a file that the copy of the VM brings there: its disks by their
# names ($Disks), its configuration by its id. Other: nobody knows it: it is never to be deleted with the others.
function Split-AcrossFolder {
    param([string[]]$Files, [string[]]$Kept, [string[]]$Disks, [string]$Id)
    $out = @{ Kept = @(); Copy = @(); Other = @() }
    foreach ($file in @($Files | Where-Object { $_ })) {
        $of = 'Other'
        if ($Disks -contains $file -or $file -like "$Id.*" -or (Test-AcrossChanges -File $file -Disks $Disks)) { $of = 'Copy' }
        if ($Kept -contains $file) { $of = 'Kept' }
        $out[$of] += $file
    }
    if (@($Files).Count -ge $script:AcrossFolderMax) { $out.Other += "whatever lies there beyond the first $script:AcrossFolderMax files" }
    return $out
}

# Whose files stop the move of a VM into its folder, as the end of that reason. A VM that has something there is named, and so is
# a node that did not say it: then nothing there is to be deleted. Else, when a record of the wizard knows them: the part of a copy
# that a run of this step left when it was cut off, or the old disk files that an earlier move of this VM kept there. '' when neither
# knows them. A file in the folder that is not one of these is named. The scan sorts them alike (Across/LeftRead.ps1).
function Get-AcrossFolderHint {
    param($Ctx, $Plan, $Where)
    $folder = "$($Plan.Folder)".TrimEnd('\')
    $owner = Get-AcrossFolderOwner -Cluster $Ctx.Scan.To -Where $Where -Folder $folder -Id $Ctx.Id
    if ($owner.Of -eq 'other') { return "They belong to $($owner.Say): delete nothing there, and choose another volume in task 16.2" }
    if ($owner.Of -eq 'unknown') { return "Whose they are is not known: $($owner.Say). Delete nothing there" }
    if ($owner.Of -eq 'own') { return 'They are its own: delete nothing there' }
    $cut = @($Ctx.Scan.Left | Where-Object { $_ -and "$($_.Entry.id)" -eq $Ctx.Id -and "$($_.Entry.toCluster)" -eq "$($Ctx.Scan.To.Name)" } |
            Where-Object { "$($_.Entry.toFolder)".TrimEnd('\') -eq $folder })[-1]
    $kept = @(Get-AcrossKeptNames -Cluster $Ctx.Scan.To -Id $Ctx.Id -Folder $folder -After "$($cut.Entry.startedAt)")
    $disks = @()
    if ($cut) { $disks = @($Ctx.Row.files | ForEach-Object { ("$($_.Path)" -split '\\')[-1] }) }
    $all = @((Get-NodeFolderFiles -Fqdn "$($Ctx.Scan.Node.Fqdn)" -Path $folder -Max $script:AcrossFolderMax).Files)
    $sort = Split-AcrossFolder -Files $all -Kept $kept -Disks $disks -Id $Ctx.Id
    if ($cut -and $sort.Copy.Count -gt 0) {
        $who = "They are the part of its copy that the run of $($cut.Entry.startedAt) left when it was cut off"
        return "$who$(Get-AcrossDeleteEnd -Other (@($sort.Other) + @($sort.Kept)))"
    }
    if ($sort.Kept.Count -eq 0) { return '' }
    return "They are old disk files that an earlier move of it kept there$(Get-AcrossDeleteEnd -Other $sort.Other)"
}

# What is to be done with files that are not needed any more, as the end of a sentence that says whose they are: the others in that
# folder, which are not theirs, stay ($Other: their names).
function Get-AcrossDeleteEnd {
    param([string[]]$Other)
    $names = @($Other | Where-Object { $_ })
    if ($names.Count -eq 0) { return ': delete them there, then run this step again' }
    return ", but not $(Get-FirewallFew -Items $names): delete only what is no longer needed, then run this step again"
}

# The reasons of task V.1 with that hint at the end of the one that names the files in the folder.
function Add-AcrossFolderHint {
    param([object[]]$Reasons, [string]$Hint)
    foreach ($why in @($Reasons)) {
        if ($Hint -and "$why" -like 'the folder for it on * holds files*') { "$why. $Hint" } else { $why }
    }
}
