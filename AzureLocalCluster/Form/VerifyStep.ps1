# Tasks 15.5 and 15.6 for real: the cluster that Azure formed is read, and judged in lines that are OK, MISSING or
# NOT CHECKED (Form/Formed.ps1). Task 15.5, Verify: Azure reports the deployment as Succeeded and shows the
# cluster as connected, its place for VMs and its bridge to Azure are there; on the server every node is up, the
# pool and every volume are healthy, and the witness of two servers is online. Task 15.6, Places for the VMs: the volume for the workloads that Azure made at
# the deployment, and the virtual switch for the VMs, are read and kept in the parameters file: the move of the
# VMs reads them there. Both tasks only read the cluster, and write the parameters file and nothing else: task 15.5 notes
# there that the cluster is formed, and from then on steps 13 and 14 refuse its servers (Guard/Formed.ps1).

# Task 15.5, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep15x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Place = $null }; Again = $true }
    $step.Ready = { param($c, $s) Set-FormFormedPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-FormVerifyStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Task 15.6, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep15x6 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Place = $null }; Again = $true }
    $step.Ready = { param($c, $s) Set-FormFormedPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-FormPlacesStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Prepares a task that reads the formed cluster. Returns why it is left out, or '': a tool or a parameter is
# missing, or a window that is signed in to Azure reads that the deployment has not succeeded yet. A window that
# is not signed in says nothing before the task: the task signs in, and its first line says where Azure stands.
function Set-FormFormedPlan {
    param($Ctx, $Step)
    $place = Get-FormPlace
    $leftOut = Get-FormBasicsLeftOut -Place $place -Need 'Az.Accounts', 'Az.Resources'
    if ($leftOut) { return $leftOut }
    $Step.Data.Place = $place
    if (-not (Test-ChapterTwoAzureWindow -Subscription "$($place.Subscription)")) { return '' }
    $found = Get-FormFoundDeployment -Place $place
    if ($found.Ok) { return '' }
    return "Azure does not report the deployment of $($place.Cluster) as Succeeded ($($found.Found)): task 15.4 forms the cluster"
}

# Notes in the parameters file that the cluster is formed, once: the first time that task 15.5 saw it.
function Save-FormFormed {
    param($Place)
    if ("$((Read-ChapterTwoParameters).formed.cluster)" -eq "$($Place.Cluster)") { return }
    $note = [ordered]@{ cluster = "$($Place.Cluster)"; at = "$([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm')) UTC" }
    $lost = "It could not be noted that $($Place.Cluster) is formed: steps 13 and 14 ask Azure or the directory each time before they touch a server"
    Save-ChapterTwoNote -Work { Save-ChapterTwoParameters -Sections ([ordered]@{ formed = $note }) } -Lost $lost
}

# The work of task 15.5: the sign-in, the lines of Azure, then the lines of the server. A cluster that Azure does
# not report as formed is not read on the server: one line then says so, and nobody is asked a password.
function Invoke-FormVerifyStep {
    param($Ctx, $Step)
    $place = $Step.Data.Place
    $null = Open-FormAzure -Place $place
    $lines = @(Get-FormVerifyAzureLines -Place $place)
    $formed = (@($lines | Where-Object { "$($_.Id)" -eq 'F-1' -and "$($_.Result)" -eq 'OK' }).Count -eq 1)
    if ($formed) { Save-FormFormed -Place $place }
    if ($formed) { $lines += @(Get-FormVerifyClusterLines -Ctx $Ctx -Place $place) }
    $none = @{ Id = 'F-5'; Text = 'The cluster on the server'; Result = 'NOT CHECKED'; Found = 'the cluster is not formed'; Do = 'Task 15.4 forms it.' }
    if (-not $formed) { $lines += New-ChapterTwoLine @none }
    $Step.Data.Lines = $lines
    Write-ChapterTwoLines -Lines $lines
}

# The volume for the workloads: a shared volume of the cluster that is online and is not the volume of the system.
function Get-FormFoundVolume {
    param($Seen)
    $work = @($Seen.Volumes | Where-Object { "$($_.Path)" -and "$($_.Path)" -notmatch 'Infrastructure' -and "$($_.State)" -eq 'Online' })[0]
    if (-not $work) { return @{ Ok = $false; Found = "none ($(@($Seen.Volumes).Count) shared volume(s) in all)"; Path = '' } }
    $said = "$($work.Path), $(Format-Size ([double]$work.Size)), $(Format-Size ([double]$work.Free)) free"
    return @{ Ok = $true; Found = $said; Path = "$($work.Path)" }
}

# The virtual switch for the VMs: the external switch that Azure Local made on the ports for management and VMs.
function Get-FormFoundSwitch {
    param($Seen)
    $outer = @($Seen.Switches | Where-Object { "$($_.Kind)" -eq 'External' })[0]
    if (-not $outer) { return @{ Ok = $false; Found = 'none'; Name = '' } }
    return @{ Ok = $true; Found = "$($outer.Name)"; Name = "$($outer.Name)" }
}

# The work of task 15.6: the cluster is read on the server (once in a run), the two places are judged and kept.
function Invoke-FormPlacesStep {
    param($Ctx, $Step)
    $place = $Step.Data.Place
    Assert-ChapterTwoParametersWritable
    $seen = Get-FormClusterRead -Ctx $Ctx -Place $place
    $volume = Get-FormFoundVolume -Seen $seen
    $switch = Get-FormFoundSwitch -Seen $seen
    $make = 'Azure makes it at the deployment. Make a volume for workloads in the Azure portal, at the cluster, then choose this step again.'
    $lines = @(Get-FormLine -Id 'P-1' -Text 'The cluster has a volume for the workloads' -Read 'Get-FormFoundVolume' -With $seen -Do $make)
    $two = @{ Id = 'P-2'; Text = 'The cluster has a virtual switch for the VMs'; Read = 'Get-FormFoundSwitch'; Do = 'Azure Local makes it at the deployment.' }
    $lines += Get-FormLine @two -With $seen
    $Step.Data.Lines = $lines
    Write-ChapterTwoLines -Lines $lines
    $places = [ordered]@{ cluster = "$($seen.Cluster)"; volume = "$($volume.Path)"; switch = "$($switch.Name)" }
    Save-ChapterTwoParameters -Sections ([ordered]@{ places = $places })
    $both = "Kept in the parameters file: the volume for the workloads and the switch for the VMs of $($seen.Cluster)."
    if ($volume.Ok -and $switch.Ok) { Write-Line 'INFO' $both; return }
    Write-Line 'INFO' "Kept in the parameters file for $($seen.Cluster): what was found. A place that is missing is kept as empty, never as an older value."
}
