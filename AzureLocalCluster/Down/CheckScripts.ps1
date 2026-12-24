# The three scripts of task 17.1 that run on a server, each in a remote session of its own (Down/CheckRead.ps1); the third runs on this
# server too. They only read, and none opens a file share. A script that reads one server says first who answers: the name of the
# computer, its service tag, and the cluster that it is a server of. So a name that leads to another server is seen. What cannot be
# read throws, or stands with its reason in Problems or in Why: nothing is taken as read.

# Runs on one server of a cluster: what the cluster itself names, whichever server holds it. Roles: every role with its kind (the word
# and the number of Windows for it; an older Windows has no word for some numbers), its state and its server. Vms: the virtual
# machine resources, each with the id of its VM: a role that was stopped takes its VM out of Hyper-V, and only the cluster still
# names it. Volumes: the folders of its shared volumes.
$script:DownCheckClusterRead = {
    $named = { param($thing) if ($thing -and $thing -isnot [string] -and $thing.PSObject.Properties['Name']) { "$($thing.Name)" } else { "$thing" } }
    $roles = @()
    foreach ($group in @(Get-ClusterGroup -ErrorAction Stop)) {
        $number = 0
        try { $number = [int]$group.GroupType } catch { $number = 0 }
        $roles += @{ Name = "$($group.Name)"; Kind = "$($group.GroupType)"; Number = $number; State = "$($group.State)"; Owner = (& $named $group.OwnerNode) }
    }
    $vms = @()
    foreach ($one in @(Get-ClusterResource -ErrorAction Stop | Where-Object { (& $named $_.ResourceType) -eq 'Virtual Machine' })) {
        $id = "$((Get-ClusterParameter -InputObject $one -Name VmID -ErrorAction Stop).Value)"
        $vms += @{ Id = $id; Role = (& $named $one.OwnerGroup); State = "$($one.State)" }
    }
    $volumes = @(Get-ClusterSharedVolume -ErrorAction Stop | ForEach-Object { "$(@($_.SharedVolumeInfo)[0].FriendlyVolumeName)" } | Where-Object { $_ })
    @{ Roles = $roles; Vms = $vms; Volumes = $volumes }
}

# Runs on a server of the old cluster: who it is, its Windows (its edition by the number of Windows for it), its VMs as Hyper-V shows them,
# its own addresses, and the sessions and files that other computers have open on it. Windows keeps the traffic of the cluster's own
# storage out of these two lists. Problems: a part that could not be read, by its name (Vms, Shares), with the reason.
$script:DownCheckServerRead = {
    $out = @{ Name = "$env:COMPUTERNAME"; Cluster = ''; Vms = @(); Addresses = @(); Sessions = @(); Files = @(); Problems = @{} }
    $out.Tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim()
    try { $out.Cluster = "$((Get-Cluster -ErrorAction Stop).Name)" } catch { $out.Cluster = '' }
    $windows = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
    $out.Windows = "$($windows.ProductName) $($windows.DisplayVersion)".Trim()
    $out.Build = "$($windows.CurrentBuild).$($windows.UBR)"
    $out.Sku = "$((Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).OperatingSystemSKU)"
    $part = { param($name, $work) try { & $work } catch { $out.Problems[$name] = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim().TrimEnd('.') } }
    & $part 'Vms' {
        if (Get-Command -Name Get-VM -ErrorAction SilentlyContinue) {
            $out.Vms = @(Get-VM -ErrorAction Stop | ForEach-Object { @{ Id = "$($_.VMId)"; Name = "$($_.Name)"; State = "$($_.State)" } })
        }
        elseif (Get-Service -Name vmms -ErrorAction SilentlyContinue) { throw 'it has Hyper-V, and no commands of Hyper-V to read its VMs with' }
    }
    & $part 'Shares' {
        $out.Addresses = @(Get-NetIPAddress -ErrorAction Stop | ForEach-Object { "$($_.IPAddress)" })
        $session = { @{ From = "$($_.ClientComputerName)"; Account = "$($_.ClientUserName)"; Opens = [int]$_.NumOpens } }
        $out.Sessions = @(Get-SmbSession -ErrorAction Stop | ForEach-Object $session)
        $file = { @{ Path = "$($_.Path)"; From = "$($_.ClientComputerName)"; Account = "$($_.ClientUserName)" } }
        $out.Files = @(Get-SmbOpenFile -ErrorAction Stop | ForEach-Object $file)
    }
    $out
}

# Runs on a server of the new cluster and on this server: who it is, when its system was installed, and its VMs, each with every path that
# it uses: @{ Kind; Path; Why; Setting }. Kind: what lies there, in words. Why: why that is not known, else ''. Setting: only the
# name of a folder, where no file of the VM has to lie yet (its checkpoints when it has none, its paging file). The saved state of a VM lies
# with its configuration. A disk is followed through every disk that it stands on. A share is not opened: its path is enough to judge it.
# A path that leads over a link says so: where the link leads is not followed. The folder of a cluster volume is such a link by its nature.
$script:DownCheckVmRead = {
    $say = { param($fault) (("$($fault.Exception.Message)" -split "`r?`n")[0]).Trim().TrimEnd('.') }
    $out = @{ Name = "$env:COMPUTERNAME"; Cluster = ''; Vms = @() }
    $out.Tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim()
    $out.Installed = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).InstallDate.ToUniversalTime().ToString('yyyy-MM-dd HH:mm')
    try { $out.Cluster = "$((Get-Cluster -ErrorAction Stop).Name)" } catch { $out.Cluster = '' }
    if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) {
        if (Get-Service -Name vmms -ErrorAction SilentlyContinue) { throw 'it has Hyper-V, and no commands of Hyper-V to read its VMs with' }
        return $out
    }
    $note = { param($kind, $path, $why, $setting) $null = $paths.Add(@{ Kind = "$kind"; Path = "$path"; Why = "$why"; Setting = [bool]$setting }) }
    $chain = { param($kind, $path)
        $at = "$path" -replace '\A\\\\\?\\(?=[A-Za-z]:\\)', ''
        & $note $kind $at
        for ($level = 1; $at -and $at -notlike '\\*'; $level++) {
            if ($level -gt 64) { & $note $kind $at 'it stands on more than 64 disks, one on the other'; return }
            try { $at = "$((Get-VHD -Path $at -ErrorAction Stop).ParentPath)" }
            catch { & $note $kind $at "whether it stands on another disk could not be read ($(& $say $_))"; return }
            if ($at) { & $note "the disk under $kind" $at }
        }
    }
    $drives = { param($of, $kind)
        foreach ($drive in @(Get-VMHardDiskDrive @of -ErrorAction Stop)) {
            if ($null -ne $drive.DiskNumber) { & $note $kind '' "it is the disk $($drive.DiskNumber) of the server itself, and no file" }
            elseif (-not "$($drive.Path)") { & $note $kind '' 'it names no file' }
            else { & $chain $kind $drive.Path }
        }
        foreach ($dvd in @(Get-VMDvdDrive @of -ErrorAction Stop | Where-Object { "$($_.Path)" -and "$($_.DvdMediaType)" -ne 'PassThrough' })) {
            & $note 'the image in its DVD drive' $dvd.Path
        }
        if ([int]$vm.Generation -ne 1) { return }
        foreach ($floppy in @(Get-VMFloppyDiskDrive @of -ErrorAction Stop | Where-Object { "$($_.Path)" })) {
            & $note 'the image in its floppy drive' $floppy.Path
        }
    }
    $folders = { param($thing, $shots)
        foreach ($field in @($thing.PSObject.Properties | Where-Object { "$($_.Name)" -match '(Path|Location)\z' -and "$($_.Value)" })) {
            $kind = 'its configuration'; $setting = $false
            if ($field.Name -match '\A(Snapshot|Checkpoint)') { $kind = 'its checkpoints'; $setting = ($shots -eq 0) }
            if ($field.Name -match '\ASmartPaging') { $kind = 'its paging file'; $setting = $true }
            $same = @($paths | Where-Object { $_.Kind -eq $kind -and $_.Path -eq "$($field.Value)" -and $_.Setting -eq $setting })
            if ($same.Count -eq 0) { & $note $kind $field.Value '' $setting }
        }
    }
    $links = @{}
    $look = { param($at)
        if ($links.ContainsKey($at)) { return }
        $links[$at] = ''
        try { $kind = "$((Get-Item -LiteralPath $at -Force -ErrorAction Stop).LinkType)" }
        catch [System.Management.Automation.ItemNotFoundException] { return }
        catch { $links[$at] = "whether $at is a link could not be read ($(& $say $_))"; return }
        if ($kind -and $kind -ne 'HardLink') { $links[$at] = "it lies behind the link $at, and where that leads was not followed" }
    }
    $link = { param($path)
        $at = "$path".TrimEnd('\')
        while ($at -match '\A[A-Za-z]:\\.' -and $at -notmatch '\A[A-Za-z]:\\ClusterStorage\\[^\\]+\z') {
            & $look $at
            if ($links[$at]) { return $links[$at] }
            $at = [System.IO.Path]::GetDirectoryName($at)
        }
    }
    foreach ($vm in @(Get-VM -ErrorAction Stop)) {
        $paths = New-Object System.Collections.ArrayList
        try {
            $shots = @(Get-VMSnapshot -VM $vm -ErrorAction Stop)
            & $folders $vm $shots.Count
            & $drives @{ VM = $vm } 'a disk of it'
            foreach ($shot in $shots) { & $folders $shot 1; & $drives @{ VMSnapshot = $shot } 'a disk of a checkpoint of it' }
        }
        catch { & $note 'its files' '' "they could not be read ($(& $say $_))" }
        foreach ($entry in @($paths | Where-Object { -not $_.Why -and -not $_.Setting })) { $entry.Why = "$(& $link $entry.Path)" }
        $out.Vms += @{ Id = "$($vm.VMId)"; Name = "$($vm.Name)"; State = "$($vm.State)"; Paths = @($paths) }
    }
    $out
}
