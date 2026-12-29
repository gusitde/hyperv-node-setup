# The stand-ins of option B of step 16 (Extra.AcrossSync.ps1 holds their world): the commands of Hyper-V for checkpoints and disks, and the ends of a
# cut-over, which stop a VM, register it and take it off. The copy itself is the wizard's own, on real files. ASCII only.

# What reads: a VM with what option B asks of it, its disks and its checkpoints.
function global:Install-HVSyncReads {
    Mock Get-MoveVM {
        if ($global:HVSync.Merged -and $global:HVSync.Silent -gt 0) { $global:HVSync.Silent--; throw 'The RPC server is unavailable.' }
        $vm = Get-HVAcrossVm -Id $Id -Fqdn $Fqdn
        if (-not $vm) { return $null }
        $vm | Add-Member -NotePropertyName CheckpointType -NotePropertyValue $global:HVSync.Type
        $vm | Add-Member -NotePropertyName ConfigurationLocation -NotePropertyValue "$($vm.Path)"
        $vm | Add-Member -NotePropertyName Node -NotePropertyValue (Get-HVAcrossNodeName $Fqdn)
        return $vm
    }
    Mock Get-MoveDiskFiles {
        $id = "$($Vm.VMId)"
        if ($global:HVSync.Slow -gt 0 -and $global:HVSync.Before[$id]) {
            $global:HVSync.Slow--
            $row = Get-HVSyncRow -Id $id
            if ($global:HVSync.Starts -and $row) { $row.state = 'Running'; $row.running = $true }
            return $global:HVSync.Before[$id]
        }
        return @(@($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq $id -and "$($_.computer)" -eq "$($Vm.Node)" })[0].files)
    }
    Mock Get-VMSnapshot { @($global:HVSync.Points["$($VM.VMId)"] | Where-Object { $_ }) }
    Mock Get-VM {
        $rows = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -eq (Get-HVAcrossNodeName "$ComputerName") })
        $rows | ForEach-Object { [pscustomobject]@{ Name = "$($_.name)"; VMId = [guid]$_.id; State = "$($_.state)"; Id = [guid]$_.id } }
    }
    Mock Get-MovePlannedVM { $null }
}

# What reads the places: the room of the volumes and the memory of the nodes (Room and Memory of the world), and the files behind the paths of the nodes.
function global:Install-HVSyncPlaces {
    Mock ConvertTo-NodeSharePath { Get-HVSyncOpen -Fqdn $Fqdn -Path $Path }
    Mock Get-ClusterVolumes {
        $volume = @{ Name = 'v'; Disk = 'UserStorage_1'; Path = 'C:\ClusterStorage\UserStorage_1'; State = 'Online'; SizeGB = 1000; Infra = $false }
        $volume.FreeGB = 500
        if ((Get-HVAcrossKey -Cluster "$Cluster") -ne 'AZL-OLD') { return @($volume) }
        $volume.FreeGB = Get-HVSyncNext -Key 'Room'
        $volume
        @{ Name = 'w'; Disk = 'UserStorage_2'; Path = 'C:\ClusterStorage\UserStorage_2'; State = 'Online'; SizeGB = 1000; Infra = $false; FreeGB = 500 }
    }
    $global:HVSyncChanges = ${function:Get-AcrossChangesNow}
    Mock Get-AcrossChangesNow {
        $said = $global:HVSync.Wrote[$Ctx.Name]
        if (-not $said) { return (& $global:HVSyncChanges -Ctx $Ctx -Places $Places) }
        if ($Places -and @($Places | Where-Object { Test-AcrossVmOn -Ctx $Ctx -Place $_ }).Count -eq 0) { return [double]0 }
        return [double]$said
    }
    Mock Get-NodeFreeMemoryGB { @{ GB = (Get-HVSyncNext -Key 'Memory'); Why = '' } }
    Mock Get-MoveKeptFile {
        $open = Get-HVSyncOpen -Fqdn $Fqdn -Path $Path
        $state = 'gone'
        if ([System.IO.File]::Exists($open)) { $state = 'there' }
        @{ Path = "$Path"; Open = $open; State = $state; Bytes = [int64]1024 }
    }
}

# The copy of one file is the wizard's own; it is noted with the state of the VM, and the VM goes on writing meanwhile. Fails ends it with an error.
function global:Install-HVSyncCopy {
    $global:HVSyncReal = ${function:Copy-MoveFile}
    Mock Copy-MoveFile {
        $row = @($global:HVAcross.Rows | Where-Object { "$($File.Source)" -like "*\$($_.name)\*" -or "$($File.Leaf)" -like "$($_.id).*" })[0]
        $kind = "$($File.Kind) of $($row.name) while $($row.state)"
        [void]$global:HVAcross.Calls.Add("copy the $kind")
        if ("$($global:HVSync.Fails)" -eq $kind -and $global:HVSync.FailsLeft -ne 0) {
            $global:HVSync.FailsLeft--
            # a copy that is broken off leaves a half file behind, and one that is there is never written over
            if ([System.IO.File]::Exists("$($File.To)")) { throw 'The file already exists.' }
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName("$($File.To)"))
            [System.IO.File]::WriteAllText("$($File.To)", 'half')
            $File.Made = $true
            throw 'The specified network name is no longer available.'
        }
        # the tests stand in for New-Item
        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName("$($File.To)"))
        $hash = & $global:HVSyncReal -File $File -What $What -PollSeconds $PollSeconds
        if ($global:HVSync.Touch -and $kind -like 'changes*while Off') { Set-HVSyncTouch -Path "$($File.From)" }
        Write-HVSyncGuest -Id "$($row.id)"
        return $hash
    }
}

# What changes the checkpoints and the disks.
function global:Install-HVSyncDisks {
    Mock Checkpoint-VM {
        $row = Get-HVSyncRow -Id "$($VM.VMId)"
        [void]$global:HVAcross.Calls.Add("checkpoint of $($row.name)")
        if ($global:HVSync.Fails -eq 'checkpoint') { throw 'Checkpoint operation failed.' }
        New-HVSyncPoint -Id "$($row.id)" -Name $SnapshotName
    }
    Mock Remove-VMSnapshot {
        [void]$global:HVAcross.Calls.Add("checkpoints deleted all=$([bool]$IncludeAllChildSnapshots)")
        Remove-HVSyncPoints -Point $VMSnapshot
    }
    Mock Get-VHD { [pscustomobject]@{ Path = "$Path"; ParentPath = (Get-HVSyncParent -Fqdn "$ComputerName" -Path "$Path") } }
    Mock Set-VHD {
        if ($global:HVSync.Fails -eq 'chain') { throw 'There exists ID mismatch between the differencing virtual hard disk and the parent disk.' }
        $global:HVSync.Put["$Path"] = "$ParentPath"
    }
    Mock Test-VHD { [System.IO.File]::Exists((Get-HVSyncOpen -Fqdn "$ComputerName" -Path "$Path")) }
    Mock Merge-VHD {
        [void]$global:HVAcross.Calls.Add("merge on $(Get-HVAcrossNodeName "$ComputerName")")
        if ($global:HVSync.Fails -eq 'merge') { throw 'The merge failed.' }
        $global:HVSync.Merged = $true
        $blocks = Get-HVSyncBlocks -Fqdn "$ComputerName" -Path "$Path"
        $chain = @()
        for ($at = "$Path"; $at -and $at -ne "$DestinationPath"; $at = (Get-HVSyncParent -Fqdn "$ComputerName" -Path $at)) { $chain += $at }
        [System.IO.File]::WriteAllText((Get-HVSyncOpen -Fqdn "$ComputerName" -Path "$DestinationPath"), (($blocks -replace ' ', "`n") + "`n"))
        if ($global:HVSync.Tidy) { foreach ($one in $chain) { [System.IO.File]::Delete((Get-HVSyncOpen -Fqdn "$ComputerName" -Path $one)) } }
    }
}

# A file or an empty folder of the world is deleted for real: the tests stand in for Remove-Item elsewhere.
function global:Install-HVSyncDelete {
    Mock Remove-Item -ParameterFilter { "$LiteralPath".StartsWith("$($global:HVSync.Root)") } {
        if ([System.IO.Directory]::Exists("$LiteralPath")) { [System.IO.Directory]::Delete("$LiteralPath"); return }
        # as the real command: a file that is not there is an error
        if (-not [System.IO.File]::Exists("$LiteralPath")) { Write-Error "Could not find file '$LiteralPath'."; return }
        [System.IO.File]::Delete("$LiteralPath")
    }
}

# The ends of a cut-over: the VM goes off after its last writes, is registered on the other node beside the old one, and the old one is taken off.
function global:Install-HVSyncEnds {
    Mock Stop-MoveCopyVM {
        $row = Get-HVSyncRow -Id "$($Plan.Row.id)"
        if ($global:HVSync.Fails -eq 'stop') { throw "$($row.name) is not off after 60 minutes (it is Running). Nothing was moved." }
        Write-HVSyncGuest -Id "$($row.id)"
        [void]$global:HVAcross.Calls.Add("stop $($row.name)")
        $row.state = 'Off'; $row.running = $false
        $blocks = @($row.files | ForEach-Object { Get-HVSyncBlocks -Fqdn "$($row.computer).corp.example" -Path "$($_.Path)" })
        $global:HVSync.AtStop["$($row.id)"] = $blocks -join '|'
        return @{ Vm = (Get-MoveVM -Id "$($row.id)" -Fqdn "$($Plan.From)"); Ran = $true; Beat = 'OkApplicationsHealthy' }
    }
    Mock Import-MoveCopy {
        [void]$global:HVAcross.Calls.Add("register $($Plan.Row.name) on $($Plan.ToLabel)")
        if ($global:HVSync.Fails -eq 'register') { throw 'The operation cannot be performed.' }
        Add-HVSyncTwin -Plan $Plan -Leafs @($List | Where-Object { $_.Kind -eq 'disk' } | ForEach-Object { "$($_.Leaf)" })
    }
    Install-HVSyncStarts
}

# The VM as it is registered on the other node, beside the old one: on the copied disks, off. Its configuration must be there.
function global:Add-HVSyncTwin {
    param($Plan, [string[]]$Leafs)
    $config = Get-HVSyncOpen -Fqdn "$($Plan.To)" -Path "$($Plan.Folder)\Virtual Machines\$($Plan.Row.id).vmcx"
    if (-not [System.IO.File]::Exists($config)) { throw 'no configuration' }
    $new = (Get-HVSyncRow -Id "$($Plan.Row.id)") | Select-Object *
    $new.computer = "$($Plan.ToLabel)"; $new.path = "$($Plan.Folder)"
    $new.files = @($Leafs | ForEach-Object { @{ Path = "$($Plan.Folder)\Virtual Hard Disks\$_"; Parents = @() } })
    $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($new)
    return $new
}

# The end of the old VM, its start again at its old place, and its start on the other node.
function global:Install-HVSyncStarts {
    Mock Remove-VM {
        [void]$global:HVAcross.Calls.Add("taken off $($VM.Node)")
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { "$($_.id)" -ne "$($VM.VMId)" -or "$($_.computer)" -ne "$($VM.Node)" })
    }
    Mock Start-VM {
        $row = Get-HVSyncRow -Id "$($VM.VMId)"
        [void]$global:HVAcross.Calls.Add("start $($row.name) again on $($row.computer)")
        $row.state = 'Running'; $row.running = $true
    }
    Mock Start-MoveCopyVM {
        $row = Get-HVSyncRow -Id "$($Plan.Row.id)" -Cluster 'AZL-NEW'
        [void]$global:HVAcross.Calls.Add("start $($row.name) on $($row.computer)")
        $row.state = 'Running'; $row.running = $true
    }
}

# Every stand-in of option B, over those of step 16.
function global:Install-HVSyncMocks {
    Install-HVAcrossMocks
    Set-HVSync
    # the real one: it looks whether the VM is still the one that was asked about, and lists its files
    Mock Get-MoveCopyReady {
        [void]$global:HVAcross.Calls.Add("ready $($Plan.Row.name)")
        Get-MoveCopyList -Plan $Plan -ConfigFolder "$($Plan.Row.path)"
    }
    # nobody waits in a test: the seconds are counted
    Mock Start-Sleep { $global:HVSync.Slept += [int]$Seconds }
    Install-HVSyncReads; Install-HVSyncPlaces; Install-HVSyncCopy; Install-HVSyncDisks; Install-HVSyncDelete; Install-HVSyncEnds
}
