# Task 17.1: what a person sees before the lines, and after them. The servers of the old cluster, every VM with the place where it was found,
# and two things that end nothing and are better mended now: a VM that is there twice, and a volume of the new cluster that stays without a
# second copy when a server joins later. Here is also the question about an old server that is down and that nobody knows by its service tag.

# The servers of the old cluster as a table.
function Write-DownCheckServers {
    param($Look)
    Write-Line 'INFO' "The servers of $($Look.Old.Name):"
    Write-Table @($Look.Nodes | ForEach-Object {
            $tag = $_.Tag; $vms = "$($_.VMs)"; $read = 'yes'
            if (-not $tag) { $tag = 'not known' }
            if ($_.VMs -lt 0) { $vms = 'not known' }
            if (-not $_.Read) { $read = 'NO' }
            [pscustomobject][ordered]@{ Server = $_.Name; 'Service tag' = $tag; State = $_.State; Read = $read; VMs = $vms }
        })
}

# Every VM of the lists as a table: those that are missing first, then those that are still on the old cluster. The last column has the steps whose
# scan or record names the VM.
function Write-DownCheckVms {
    param($Look)
    $words = @{ nowhere = 'FOUND NOWHERE'; '' = 'NOT KNOWN'; old = "STILL ON $($Look.Old.Name)"; 'given up' = 'given up'
        new = "on $($Look.New.Name)"; loaner = 'on this server' }
    $order = @('nowhere', '', 'old', 'given up', 'new', 'loaner')
    if (@($Look.Vms).Count -eq 0) { return }
    Write-Line 'INFO' "The $(@($Look.Vms).Count) VM(s) that the lists name, and where each is now:"
    Write-Table @($Look.Vms | Sort-Object { [array]::IndexOf($order, $_.Where) }, { $_.Name } | ForEach-Object {
            $by = @($_.From) -replace '\Athe (scan|record|file) of ', ''
            [pscustomobject][ordered]@{ VM = $_.Name; 'It is' = $words[$_.Where]; Server = $_.On; 'Named by' = ($by -join ', ') }
        })
}

# The servers of the new cluster that no old server is known to have become: only one of them can be an old server that is down.
function Get-DownCheckFree {
    param($Look, $Check)
    $tags = Get-DownCheckTags -Look $Look -Check $Check
    $known = @($tags.Values | ForEach-Object { $_ })
    @($Look.New.Servers | Where-Object { $_.Read -and $_.Tag -match $script:DownCheckTagForm -and $known -notcontains $_.Tag })
}

# Which of the servers it was: the one that is there, or chosen from more than one. Nothing when nobody knows.
function Read-DownCheckWhich {
    param($Look, [object[]]$Free, [string]$Name)
    Write-Table @($Free | ForEach-Object {
            [pscustomobject][ordered]@{ "Server of $($Look.New.Name)" = $_.Name; 'Service tag' = $_.Tag; 'Installed (UTC)' = $_.Installed } })
    if ($Free.Count -eq 1) { return $Free[0] }
    $options = @($Free | ForEach-Object { "$($_.Name), service tag $($_.Tag)" }) + @('none of them, or nobody knows')
    $pick = Read-Choice -Question "Which of them was $Name of $($Look.Old.Name)?" -Options $options
    if ($pick -ge 0 -and $pick -lt $Free.Count) { return $Free[$pick] }
}

# Asks of each old server that is down, and whose service tag nothing names, whether it is a server of the new cluster by now. The servers of the
# new cluster are shown with their service tags, and the name of the old server is typed: a key that is pressed by mistake says nothing.
# What was said is kept with the time and the account, for this run.
function Read-DownCheckSaid {
    param($Look, $Check)
    foreach ($server in @($Look.Old.Servers | Where-Object { -not $_.Read -and $_.State -eq 'Down' })) {
        $free = @(Get-DownCheckFree -Look $Look -Check $Check)
        if (@((Get-DownCheckTags -Look $Look -Check $Check)[$server.Name]).Count -gt 0 -or $free.Count -eq 0) { continue }
        Write-ChapterTwoWrapped -Status 'WARN' -Text ("$($server.Name) of $($Look.Old.Name) is down, and nothing names its service tag. When it was " +
            "installed again for $($Look.New.Name), it is one of these. The service tag stands on the server itself, and in its iDRAC.")
        $now = Read-DownCheckWhich -Look $Look -Free $free -Name $server.Name
        if (-not $now) { continue }
        $ask = "Take it as known that $($now.Name) (service tag $($now.Tag)) is the server that was $($server.Name) of $($Look.Old.Name)?"
        if (-not (Read-TypedWord -Question $ask -Hint "the old name ($($server.Name))" -Word $server.Name)) { continue }
        $Check.Said[$server.Name] = @{ Tag = $now.Tag; New = $now.Name; At = (Get-ChapterTwoDrainNow); By = (Get-CurrentAccount) }
    }
}

# A VM that is on this server and on the new cluster at once. Both have the same id: started together, they are one computer twice.
function Write-DownCheckTwice {
    param($Look)
    foreach ($vm in @($Look.Seen | Where-Object { $_.Where -eq 'loaner' -and $_.Id })) {
        $other = @($Look.Seen | Where-Object { $_.Where -eq 'new' -and $_.Id -eq $vm.Id })[0]
        if (-not $other) { continue }
        Write-ChapterTwoWrapped -Status 'WARN' -Text ("$($vm.Name) is on this server ($("$($vm.State)".ToLowerInvariant())) and on $($other.On) " +
            "($("$($other.State)".ToLowerInvariant())) at once. Never start both. Steps 5 and 16 show which one a move left behind.")
    }
}

# The volumes that the deployment of an Azure Local system makes. After a join the system itself gives them a copy on the other server.
$script:DownCheckMade = '\A(Infrastructure_\d+|UserStorage_\d+|ClusterPerformanceHistory)\z'

# The names of the VMs that have a file on each volume of the new cluster, by the folder of the volume.
function Get-DownCheckVolumeVms {
    param($Look)
    $on = @{}
    foreach ($vm in @($Look.Seen | Where-Object { $_.Where -eq 'new' })) {
        $found = @($vm.Paths | ForEach-Object { [regex]::Match("$($_.Path)", '(?i)\A[a-z]:\\ClusterStorage\\([^\\]+)').Groups[1].Value })
        foreach ($folder in @($found | Where-Object { $_ } | Sort-Object -Unique)) {
            $on[$folder] = @(@($on[$folder]) + @($vm.Name) | Where-Object { $_ } | Sort-Object -Unique)
        }
    }
    return $on
}

# The volumes of the new cluster that a server which joins later does not protect: those that somebody made by hand. Each with its VMs and with the
# room that a new volume takes for them.
function Write-DownCheckVolumes {
    param($Look)
    $new = $Look.New
    if ($new.Why) { return }
    if ($new.StorageWhy) { Write-ChapterTwoWrapped -Status 'WARN' -Text "The volumes of $($new.Name) could not be read ($($new.StorageWhy))."; return }
    $vms = @{ On = (Get-DownCheckVolumeVms -Look $Look); Unread = @() }
    $seen = @{ Look = $new.Storage; Vms = $vms; Volumes = @(Get-JoinVolumes -Look $new.Storage -Vms $vms) }
    $hand = @($seen.Volumes | Where-Object { $_.Open -eq 'server' -and $_.Name -notmatch $script:DownCheckMade })
    if ($hand.Count -eq 0) { return }
    Write-ChapterTwoWrapped -Status 'WARN' -Text ("A server that joins $($new.Name) later does not protect every volume: only those that the deployment made " +
        "get a copy on it. These stay as they are. The pool has $(Format-GB ($new.Storage.Free / 1GB)) free.")
    foreach ($volume in $hand) { Write-ChapterTwoWrapped -Status 'WARN' -Text "$(Get-JoinVolumeText -Seen $seen -Volume $volume)." }
}
