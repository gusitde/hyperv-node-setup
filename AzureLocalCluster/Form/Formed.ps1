# What a cluster that Azure has formed shows, read by tasks 15.5 and 15.6: in Azure, the deployment, the record of
# the cluster, its place for VMs and its bridge to Azure; on the server, the nodes, the pool, the volumes, the witness and
# the virtual switches. A deployment that says Succeeded is proven by these reads, not taken on its word. Everything
# here reads. The server is reached as the new system was (NewSystem/Remote.ps1): as its local administrator, and
# proven by its service tag first. The deployment has given that account another name, and left its password.

# The names of the local administrator on a server of a formed cluster. Azure Local names it ASBuiltInAdmin at the
# deployment (Microsoft: Security features for Azure Local); one that was given its old name back is tried second.
$script:FormedAdministrators = @('ASBuiltInAdmin', 'Administrator')

# The read on a node of the cluster: its nodes, its pools, its virtual disks, its shared volumes, its witness and its
# switches.
$script:FormClusterRead = {
    $volume = { param($v) $info = @($v.SharedVolumeInfo)[0]
        @{ Name = "$($v.Name)"; State = "$($v.State)"; Path = "$($info.FriendlyVolumeName)"; Size = [long]$info.Partition.Size
            Free = [long]$info.Partition.FreeSpace } }
    $witness = (Get-ClusterQuorum -ErrorAction Stop).QuorumResource
    @{ Cluster = "$((Get-Cluster -ErrorAction Stop).Name)"
        Nodes = @(Get-ClusterNode -ErrorAction Stop | ForEach-Object { @{ Name = "$($_.Name)"; State = "$($_.State)" } })
        Pools = @(Get-StoragePool -IsPrimordial $false -ErrorAction Stop | ForEach-Object { @{ Name = "$($_.FriendlyName)"; Health = "$($_.HealthStatus)" } })
        Disks = @(Get-VirtualDisk -ErrorAction Stop | ForEach-Object { @{ Name = "$($_.FriendlyName)"; Health = "$($_.HealthStatus)" } })
        Volumes = @(Get-ClusterSharedVolume -ErrorAction Stop | ForEach-Object { & $volume $_ })
        Witness = @($witness | Where-Object { $_ } | ForEach-Object { @{ Name = "$($_.Name)"; State = "$($_.State)" } })
        Switches = @(Get-VMSwitch -ErrorAction SilentlyContinue | ForEach-Object { @{ Name = "$($_.Name)"; Kind = "$($_.SwitchType)" } }) }
}

# The cluster as its first server shows it. It is read once in a run of the step, and kept for the next task.
function Get-FormClusterRead {
    param($Ctx, $Place)
    if ($Ctx.Form -and $Ctx.Form.Cluster) { return $Ctx.Form.Cluster }
    $server = @($Place.Servers)[0]
    $Ctx.NewServer = $null
    $Ctx.Idrac = @{ Plan = $server; Index = "$($server.order)"; Session = $null }
    $opened = Open-ChapterTwoNewServer -Ctx $Ctx -Accounts $script:FormedAdministrators
    $read = Invoke-ChapterTwoOnNewServer -Server $opened -Script $script:FormClusterRead
    if (-not $Ctx.Form) { $Ctx.Form = @{} }
    $Ctx.Form.Cluster = $read
    return $read
}

# One line of a verification: OK with what was found, MISSING with what was found and what sets it right, or NOT
# CHECKED when the read failed. $Read: the name of the function that reads, called with $With; it returns
# @{ Ok; Found }.
function Get-FormLine {
    param([string]$Id, [string]$Text, [string]$Read, $With, [string]$Do = '')
    try { $found = & $Read $With }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $Text -Problem $_) }
    if ($found.Ok) { return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'OK' -Found "$($found.Found)") }
    return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'MISSING' -Found "$($found.Found)" -Do $Do)
}

# The deployment as Azure reports it.
function Get-FormFoundDeployment {
    param($Place)
    $now = Get-FormSettings -Place $Place
    if (-not $now.There) { return @{ Ok = $false; Found = 'Azure holds no deployment settings for the cluster' } }
    return @{ Ok = ($now.Mode -eq 'Deploy' -and $now.State -eq 'Succeeded'); Found = "Azure says $($now.State), in $($now.Mode) mode" }
}

# The record of the cluster in Azure: connected when Azure heard from the cluster lately.
function Get-FormFoundRecord {
    param($Place)
    $path = Get-FormClusterPath -Place $Place
    if (-not (Test-ChapterTwoAzureThere -Path $path)) { return @{ Ok = $false; Found = 'Azure has no record of the cluster' } }
    $properties = (Get-ChapterTwoAzureJson -Path $path).properties
    $ok = ("$($properties.status)" -eq 'ConnectedRecently' -or "$($properties.connectivityStatus)" -eq 'Connected')
    return @{ Ok = $ok; Found = "status $($properties.status), connection $($properties.connectivityStatus)" }
}

# The place of the cluster for VMs in Azure (its custom location), under the name of the validated settings.
function Get-FormFoundLocation {
    param($Place)
    $data = @((Get-FormSettings -Place $Place).Properties.deploymentConfiguration.scaleUnits)[0].deploymentData
    $name = "$($data.optionalServices.customLocation)"
    if (-not $name) { return @{ Ok = $false; Found = 'the settings name no place' } }
    $path = "$($Place.Scope)/providers/Microsoft.ExtendedLocation/customLocations/$($name)?api-version=2021-08-15"
    if (-not (Test-ChapterTwoAzureThere -Path $path)) { return @{ Ok = $false; Found = "$name is not there" } }
    $state = "$((Get-ChapterTwoAzureJson -Path $path).properties.provisioningState)"
    return @{ Ok = ($state -eq 'Succeeded'); Found = "$($name): $state" }
}

# The bridge of the cluster to Azure (its resource bridge): one of the resource group runs.
function Get-FormFoundBridge {
    param($Place)
    $path = "$($Place.Scope)/providers/Microsoft.ResourceConnector/appliances?api-version=2022-10-27"
    $all = @((Get-ChapterTwoAzureJson -Path $path).value | Where-Object { $_ })
    if ($all.Count -eq 0) { return @{ Ok = $false; Found = "none in $($Place.Group)" } }
    $said = @($all | ForEach-Object { "$($_.name): $($_.properties.status)" }) -join ', '
    return @{ Ok = (@($all | Where-Object { "$($_.properties.status)" -eq 'Running' }).Count -gt 0); Found = $said }
}

# The lines that Azure answers: F-1 the deployment, F-2 the record, F-3 the place for VMs, F-4 the bridge.
function Get-FormVerifyAzureLines {
    param($Place)
    $later = 'Azure shows it some minutes after the deployment: choose this step again.'
    $one = @{ Id = 'F-1'; Text = 'Azure reports the deployment as Succeeded'; Read = 'Get-FormFoundDeployment'; Do = 'Task 15.4 forms the cluster.' }
    $lines = @(Get-FormLine @one -With $Place)
    $lines += Get-FormLine -Id 'F-2' -Text 'Azure shows the cluster as connected' -Read 'Get-FormFoundRecord' -With $Place -Do $later
    $lines += Get-FormLine -Id 'F-3' -Text 'The place of the cluster for VMs in Azure is there' -Read 'Get-FormFoundLocation' -With $Place -Do $later
    $lines += Get-FormLine -Id 'F-4' -Text 'The bridge of the cluster to Azure runs' -Read 'Get-FormFoundBridge' -With $Place -Do $later
    return $lines
}

# The nodes: every server of the plan that starts the cluster is a node, and up.
function Get-FormFoundNodes {
    param($With)
    $nodes = @($With.Seen.Nodes)
    $up = @($nodes | Where-Object { "$($_.State)" -eq 'Up' } | ForEach-Object { "$($_.Name)" })
    $down = @($With.Place.Servers | Where-Object { $up -notcontains "$($_.name)" })
    return @{ Ok = ($down.Count -eq 0 -and $nodes.Count -gt 0); Found = (@($nodes | ForEach-Object { "$($_.Name): $($_.State)" }) -join ', ') }
}

# The pool, and the volumes on it: each must say that it is healthy, and there must be one at least.
function Get-FormFoundHealth {
    param($With)
    $all = @($With.Items)
    if ($all.Count -eq 0) { return @{ Ok = $false; Found = 'none' } }
    $bad = @($all | Where-Object { "$($_.Health)" -ne 'Healthy' })
    return @{ Ok = ($bad.Count -eq 0); Found = (@($all | ForEach-Object { "$($_.Name): $($_.Health)" }) -join ', ') }
}

# The witness of a cluster that started with two servers: without one that is online the whole cluster stops as soon as
# either server fails.
function Get-FormFoundWitness {
    param($With)
    $all = @($With.Items)
    if ($all.Count -eq 0) { return @{ Ok = $false; Found = 'the cluster has none' } }
    return @{ Ok = ("$($all[0].State)" -eq 'Online'); Found = "$($all[0].Name): $($all[0].State)" }
}

# The lines that the server answers: F-5 the nodes, F-6 the pool, F-7 the volumes and, for a cluster whose plan has a
# witness, F-8. A server that cannot be read gives the same lines as NOT CHECKED, never one that is OK.
function Get-FormVerifyClusterLines {
    param($Ctx, $Place)
    $texts = [ordered]@{ 'F-5' = 'Every server of the plan is a node of the cluster, and up'; 'F-6' = 'The pool of the cluster is healthy'
        'F-7' = 'Every volume of the cluster is healthy' }
    if ("$($Place.Witness)") { $texts['F-8'] = 'The witness of the cluster is online' }
    try { $seen = Get-FormClusterRead -Ctx $Ctx -Place $Place }
    catch {
        $problem = $_
        return @($texts.Keys | ForEach-Object { New-ChapterTwoLineUnread -Id $_ -Text $texts[$_] -Problem $problem })
    }
    $do = 'Read the cluster on the server (Get-ClusterNode, Get-StoragePool, Get-VirtualDisk): Azure shows the cause under the cluster.'
    $lines = @(Get-FormLine -Id 'F-5' -Text $texts['F-5'] -Read 'Get-FormFoundNodes' -With @{ Seen = $seen; Place = $Place } -Do $do)
    $lines += Get-FormLine -Id 'F-6' -Text $texts['F-6'] -Read 'Get-FormFoundHealth' -With @{ Items = @($seen.Pools) } -Do $do
    $lines += Get-FormLine -Id 'F-7' -Text $texts['F-7'] -Read 'Get-FormFoundHealth' -With @{ Items = @($seen.Disks) } -Do $do
    if (-not $texts['F-8']) { return $lines }
    $do = "Read it on the server (Get-ClusterQuorum): the servers must reach $($Place.Witness).blob.core.windows.net over HTTPS."
    return ($lines + (Get-FormLine -Id 'F-8' -Text $texts['F-8'] -Read 'Get-FormFoundWitness' -With @{ Items = @($seen.Witness) } -Do $do))
}
