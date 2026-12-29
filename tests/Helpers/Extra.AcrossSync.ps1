# The stand-in world of option B of step 16 (task 16.5), on top of that of step 16 (Extra.Across.ps1): the disks of the VMs are real small files below
# the folder of the test, one tree for each cluster, and the wizard's own copy copies and compares them. A disk file is text: its first line may name the
# file that it stands on ('#parent <path>'), every other line is one block (b3=17), and a later line for a block counts. A VM that runs writes blocks at
# every turn (Write-HVSyncGuest), so a copy that misses one is seen: at the end the disk on the other cluster holds what the old one held when the VM
# went off. $global:HVSync holds the world. Fictional names only. ASCII only.

$global:HVAcrossOwn = @($global:HVAcrossOwn) + @('New-AcrossSyncPoint', 'New-AcrossSyncFile', 'Copy-AcrossSyncFile', 'Copy-AcrossSyncFiles',
    'Invoke-AcrossSyncTry', 'Copy-AcrossNewest', 'Invoke-AcrossSyncRounds', 'Invoke-AcrossOldMerge', 'Set-AcrossCutTime',
    'Invoke-AcrossSync', 'Copy-AcrossLastChanges', 'Set-AcrossChain', 'Remove-AcrossSyncPoints', 'Invoke-AcrossCutSteps', 'Invoke-AcrossCut',
    'Clear-AcrossSyncPoints', 'Clear-AcrossSync', 'New-AcrossSyncVmStep', 'New-AcrossCutStep', 'Set-AcrossCutText', 'Invoke-AcrossCutFlow',
    'Invoke-AcrossSyncStep', 'Merge-AcrossCopies', 'Clear-AcrossMerged', 'Copy-MoveFiles', 'Stop-MoveCopyVM', 'Remove-MoveCopies')
# What the parts of option B may call: the checkpoints of the wizard and the copy; the cut-over, which stops the VM, puts the changes into the disks and
# registers it through the move by copy; and the clean-up.
$global:HVAcrossMay['Across/SyncCopy.ps1'] = @('Checkpoint-VM', 'Remove-Item')
$global:HVAcrossMay['Across/SyncCut.ps1'] = @('Merge-VHD', 'Remove-Item', 'Remove-VMSnapshot', 'Set-VHD')

function global:Checkpoint-VM { [CmdletBinding(SupportsShouldProcess)] param($VM, $SnapshotName) }
function global:Remove-VMSnapshot { [CmdletBinding(SupportsShouldProcess)] param($VMSnapshot, [switch]$IncludeAllChildSnapshots) }
function global:Merge-VHD { [CmdletBinding(SupportsShouldProcess)] param($ComputerName, $Path, $DestinationPath) }
function global:Set-VHD { [CmdletBinding(SupportsShouldProcess)] param($ComputerName, $Path, $ParentPath) }
function global:Test-VHD { [CmdletBinding()] param($ComputerName, $Path) }

# A path of a node as a file of the test: every node of a cluster sees the same volumes.
function global:Get-HVSyncOpen {
    param([string]$Fqdn, [string]$Path)
    $cluster = Get-HVAcrossClusterOf -Node (Get-HVAcrossNodeName $Fqdn)
    return (Join-Path (Join-Path $global:HVSync.Root $cluster) ("$Path" -replace '\A[A-Za-z]:\\', ''))
}

# Writes a disk file, or adds lines to one.
function global:Add-HVSyncLines {
    param([string]$Fqdn, [string]$Path, [string[]]$Lines)
    $open = Get-HVSyncOpen -Fqdn $Fqdn -Path $Path
    $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($open))
    [System.IO.File]::AppendAllText($open, ((@($Lines) -join "`n") + "`n"))
}

# The file that a disk file stands on, as Hyper-V finds it: where Set-VHD put it, beside it, else where the file says; '' for one that stands alone. In a
# world that is Astray a copied file leads to another folder until it is told better.
function global:Get-HVSyncParent {
    param([string]$Fqdn, [string]$Path)
    $head = @([System.IO.File]::ReadAllLines((Get-HVSyncOpen -Fqdn $Fqdn -Path $Path)))[0]
    if ("$head" -notlike '#parent *') { return '' }
    $said = "$head".Substring(8)
    $new = ((Get-HVAcrossClusterOf -Node (Get-HVAcrossNodeName $Fqdn)) -eq 'AZL-NEW')
    if ($new -and $global:HVSync.Put.ContainsKey($Path)) { return "$($global:HVSync.Put[$Path])" }
    if ($new -and $global:HVSync.Astray) { return "C:\Elsewhere\$([System.IO.Path]::GetFileName($said))" }
    $beside = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($Path), [System.IO.Path]::GetFileName($said))
    if ([System.IO.File]::Exists((Get-HVSyncOpen -Fqdn $Fqdn -Path $beside))) { return $beside }
    return $said
}

# The blocks of a disk with everything that it stands on, as one text: what a VM on it reads.
function global:Get-HVSyncBlocks {
    param([string]$Fqdn, [string]$Path)
    $blocks = @{}
    $chain = @()
    for ($at = $Path; $at; $at = (Get-HVSyncParent -Fqdn $Fqdn -Path $at)) { $chain = @($at) + $chain }
    $lines = @($chain | ForEach-Object { [System.IO.File]::ReadAllLines((Get-HVSyncOpen -Fqdn $Fqdn -Path $_)) } | Where-Object { $_ -like 'b*=*' })
    foreach ($line in $lines) { $blocks[("$line" -split '=')[0]] = ("$line" -split '=')[1] }
    return (@($blocks.Keys | Sort-Object | ForEach-Object { "$_=$($blocks[$_])" }) -join ' ')
}

# The row of a VM on the old cluster, or on the new one.
function global:Get-HVSyncRow {
    param([string]$Id, [string]$Cluster = 'AZL-OLD')
    return @($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq $Id -and (Get-HVAcrossClusterOf -Node "$($_.computer)") -eq $Cluster })[0]
}

# A VM that runs writes to every disk of it: new blocks, and old ones again.
function global:Write-HVSyncGuest {
    param([string]$Id, [int]$Count = 4)
    $row = Get-HVSyncRow -Id $Id
    if (-not $row -or -not $row.running) { return }
    foreach ($file in @($row.files)) {
        $lines = @(1..$Count | ForEach-Object { $global:HVSync.Turn++; "b$($global:HVSync.Turn % 23)=$($global:HVSync.Turn)" })
        Add-HVSyncLines -Fqdn "$($row.computer).corp.example" -Path "$($file.Path)" -Lines $lines
    }
}

# The world: every disk file and configuration of the VMs of Set-HVAcross, on the old cluster. Fails: the leaf of a file whose copy fails, or a word for
# a later step, and FailsLeft: how often (-1: every time); Astray: the copied changes do not find the disk beside them; Slow: how many looks Hyper-V
# takes to put the changes into a disk; Tidy: Hyper-V deletes the copied changes itself after a merge, as real servers do;
# Room and Memory: the GB free on the old volume and on the new node, one figure after the other, the last one for good; Starts: somebody starts the VM at
# its old place while Hyper-V works on its old disks; Wrote: the bytes in the files with changes of a VM, by its name (else their real size); Silent: how many
# reads of the old node fail once the changes are merged on the new one; Touch: what happens to the last file with changes in the middle of its copy.
function global:Set-HVSync {
    $global:HVSync = @{ Root = (Join-Path (Get-HVFolder) 'nodes'); Turn = 0; Points = @{}; Type = 'Production'; Fails = ''; FailsLeft = -1
        Astray = $false; Slow = 0; Tidy = $true; Room = @(500); Memory = @(64); Starts = $false; Wrote = @{}; Silent = 0; Merged = $false; Touch = ''
        Before = @{}; AtStop = @{}; Put = @{}; Slept = 0 }
    foreach ($row in @($global:HVAcross.Rows)) {
        $fqdn = "$($row.computer).corp.example"
        foreach ($file in @($row.files)) { Add-HVSyncLines -Fqdn $fqdn -Path "$($file.Path)" -Lines @(0..22 | ForEach-Object { "b$_=0" }) }
        Add-HVSyncLines -Fqdn $fqdn -Path "$($row.path)\Virtual Machines\$($row.id).vmcx" -Lines @("config of $($row.name)")
    }
}

# A checkpoint: each disk gets a new file on top, which the VM writes to from then on.
function global:New-HVSyncPoint {
    param([string]$Id, [string]$Name)
    $row = Get-HVSyncRow -Id $Id
    Write-HVSyncGuest -Id $Id
    $row.files = @(foreach ($file in @($row.files)) {
            $base = [System.IO.Path]::GetFileNameWithoutExtension("$(@(@($file.Path) + @($file.Parents))[-1])")
            $new = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName("$($file.Path)"), "${base}_$([guid]::NewGuid()).avhdx")
            Add-HVSyncLines -Fqdn "$($row.computer).corp.example" -Path $new -Lines @("#parent $($file.Path)")
            @{ Path = $new; Parents = @("$($file.Path)") + @($file.Parents | Where-Object { $_ }) }
        })
    $below = "$(@($global:HVSync.Points[$Id])[-1].Id)"
    $global:HVSync.Points[$Id] = @($global:HVSync.Points[$Id] | Where-Object { $_ }) +
        @([pscustomobject]@{ Id = "$([guid]::NewGuid())"; Name = $Name; ParentSnapshotId = $below; VMId = $Id })
    Write-HVSyncGuest -Id $Id
}

# The end of a checkpoint and of all below it: the changes go into the first file of each disk, and the other files are gone.
function global:Remove-HVSyncPoints {
    param($Point)
    $row = Get-HVSyncRow -Id "$($Point.VMId)"
    $fqdn = "$($row.computer).corp.example"
    $global:HVSync.Before["$($row.id)"] = @($row.files)
    $row.files = @(foreach ($file in @($row.files)) {
            $base = "$(@(@($file.Path) + @($file.Parents))[-1])"
            $blocks = Get-HVSyncBlocks -Fqdn $fqdn -Path "$($file.Path)"
            [System.IO.File]::WriteAllText((Get-HVSyncOpen -Fqdn $fqdn -Path $base), (($blocks -replace ' ', "`n") + "`n"))
            $else = @(@($file.Path) + @($file.Parents) | Where-Object { "$_" -ne $base })
            foreach ($gone in $else) { [System.IO.File]::Delete((Get-HVSyncOpen -Fqdn $fqdn -Path $gone)) }
            @{ Path = $base; Parents = @() }
        })
    $global:HVSync.Points["$($row.id)"] = @()
}

# The next figure of a list of the world: each but the last one is taken once.
function global:Get-HVSyncNext {
    param([string]$Key)
    $list = @($global:HVSync[$Key])
    if ($list.Count -gt 1) { $global:HVSync[$Key] = @($list | Select-Object -Skip 1) }
    return $list[0]
}

# Somebody starts the VM and turns it off again while its last file is read: that file has another time, and other blocks of the same length (Touch: 'write').
function global:Set-HVSyncTouch {
    param([string]$Path)
    if ($global:HVSync.Touch -eq 'write') {
        $text = [System.IO.File]::ReadAllText($Path)
        [System.IO.File]::WriteAllText($Path, ($text -replace '=\d', '=9'))
    }
    [System.IO.File]::SetLastWriteTimeUtc($Path, [DateTime]::UtcNow.AddHours(1))
}
