# Task CU.2: the new cluster. It asks which one it is, finds one of its servers, and reads the cluster through it, as task 18.1 does
# (Cluster/Read.ps1), with four values more: the account of its witness, its own address, its time servers, and the management network
# of each of its servers. A cluster that is no Azure Local system is refused: the old cluster of a customer can be a Windows
# Server cluster, and it is never taken for the new one. Everything here reads.

# Which cluster is the new one. The one that is noted or planned stands first, and Enter takes it. A cluster that this wizard knows
# for sure as an old one is not in the list.
function Read-CatchUpNewChoice {
    param($Own, $Cfg)
    $names = @("$($Own.Sections.formed.cluster)", "$($Own.Sections.cluster.name)" | Where-Object { $_ })
    $old = @($Own.Olds | Where-Object { $_ -and $_.Sure } | ForEach-Object { $_.Name })
    $asked = @{ Question = 'Which cluster is the new one?'; Ask = 'The name of the new cluster'; First = (Get-CatchUpShort "$($names[0])") }
    $choice = Read-ClusterChoice @asked -Without $old
    Assert-CatchUpNewChoice -Own $Own -Cfg $Cfg -Name "$($choice.Name)"
    return $choice
}

# The newest copy of the parameters file that an earlier catch-up kept (CatchUp/Take.ps1) and that does not note the cluster $Noted as
# formed: the name of the file, or ''.
function Get-CatchUpKeptFile {
    param([string]$Noted)
    $path = Get-ChapterTwoParametersPath
    $like = [System.IO.Path]::GetFileName($path) -replace '(?i)\.json\z', '.before-catchup-*.json'
    $all = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetDirectoryName($path)) -Filter $like -File -ErrorAction SilentlyContinue)
    foreach ($copy in @($all | Sort-Object Name -Descending)) {
        try { $was = [System.IO.File]::ReadAllText($copy.FullName) | ConvertFrom-Json -ErrorAction Stop } catch { continue }
        if ((Get-CatchUpShort "$($was.formed.cluster)") -ne $Noted) { return $copy.Name }
    }
    return ''
}

# Why another cluster than the noted one is refused, with the way back when the note itself is wrong.
function Get-CatchUpSecondText {
    param([string]$Noted, [string]$Name)
    $said = "$Noted is noted as the new cluster of this work, and $Name is another one"
    $kept = Get-CatchUpKeptFile -Noted $Noted
    if (-not $kept) { return $said }
    $file = [System.IO.Path]::GetFileName((Get-ChapterTwoParametersPath))
    return "$said. If $Noted was taken over by mistake, put the kept file $kept back as $file, then choose C again"
}

# Refuses a cluster that cannot be the new one: one that the files name for sure as an old one, and every other cluster while one is
# noted as formed. The cluster of the settings is most often the old one: when nobody planned it as the new one, it is asked about.
function Assert-CatchUpNewChoice {
    param($Own, $Cfg, [string]$Name)
    $short = Get-CatchUpShort $Name
    $old = @($Own.Olds | Where-Object { $_ -and $_.Sure -and $_.Name -eq $short })[0]
    if ($old) { throw "$Name is the old cluster ($($old.From) names it): the new one is asked here" }
    $noted = Get-CatchUpShort "$($Own.Sections.formed.cluster)"
    if ($noted -and $noted -ne $short) { throw (Get-CatchUpSecondText -Noted $noted -Name $Name) }
    $plan = Get-CatchUpShort "$($Own.Sections.cluster.name)"
    if ($short -in $noted, $plan -or $short -ne (Get-CatchUpShort "$($Cfg.ClusterName)")) { return }
    $why = "The settings name $short as the cluster of the steps 2 to 5. Most often that is the old cluster, which the VMs leave."
    Write-ChapterTwoWrapped -Status 'WARN' -Text $why
    if (-not (Read-YesNo -Question "Is $short the new cluster, to which the VMs move?")) { throw "$short was not taken: the new cluster is asked here" }
}

# The server through which the new cluster is read: one that the plan or an earlier run names, else one that lies next to the name of
# the cluster in the directory, else one that is typed.
function Read-CatchUpNewNode {
    param($Choice, $Own)
    $names = @($Own.Sections.servers | Where-Object { $_ } | ForEach-Object { "$($_.name)" })
    $names += @($Own.Sections.prepare.namesToday.PSObject.Properties | Where-Object { $_ } | ForEach-Object { "$($_.Value)" })
    $names = @($names | Where-Object { $_ } | Select-Object -Unique)
    $node = ''
    try { $node = Find-ChapterTwoClusterNode -Cluster (Get-CatchUpShort "$($Choice.Name)") -Guesses $names } catch { $node = '' }
    if ($node) { return $node }
    return (Read-ClusterNode -Choice $Choice)
}

# What task 18.1 does not need of a cluster: the storage account of its witness, its own address, and where its server takes the time
# from (Type as Windows keeps it: NT5DS is the domain, NTP a list, AllSync both; the list with its flags).
function Get-CatchUpMore {
    param([string]$Node)
    $read = {
        $all = @(Get-ClusterResource -ErrorAction Stop)
        $witness = @($all | Where-Object { "$($_.ResourceType)" -eq 'Cloud Witness' })[0]
        $account = ''
        if ($witness) { $account = "$((Get-ClusterParameter -InputObject $witness -Name AccountName -ErrorAction Stop).Value)" }
        $core = @(Get-ClusterGroup -ErrorAction Stop | Where-Object { "$($_.GroupType)" -eq 'Cluster' })[0]
        $own = @($all | Where-Object { "$($_.ResourceType)" -eq 'IP Address' -and "$($_.OwnerGroup)" -eq "$($core.Name)" })[0]
        $address = ''
        if ($own) { $address = "$((Get-ClusterParameter -InputObject $own -Name Address -ErrorAction Stop).Value)" }
        $time = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters' -ErrorAction Stop
        @{ Witness = $account; Address = $address; TimeType = "$($time.Type)"; TimeList = "$($time.NtpServer)" }
    }
    return (Get-ChapterTwoFromNode -Node $Node -Script $read)
}

# The time servers in a list as Windows keeps it: the names without their flags (time.example,0x8 is time.example). None when the
# server takes its time from the domain alone.
function Get-CatchUpTimeServers {
    param($More)
    if ("$($More.TimeType)" -notin 'NTP', 'AllSync') { return }
    @("$($More.TimeList)" -split '\s+' | ForEach-Object { ("$_" -split ',')[0].Trim() } | Where-Object { $_ } | Select-Object -Unique)
}

# The place of the cluster's name in the directory: its unit. '' when the directory does not say it.
function Get-CatchUpPlace {
    param($Choice)
    if ("$($Choice.Place)") { return "$($Choice.Place)" }
    try { return "$(@(Get-ChapterTwoClusterNames | Where-Object { "$($_.Name)" -eq (Get-CatchUpShort "$($Choice.Name)") })[0].Place)" }
    catch { return '' }
}

# Reads what comes on top of task 18.1 into the cluster: More, Place, and Address by the name of a server. A part that fails is kept
# with its reason in Problems (More, or Address with the names of the servers).
function Read-CatchUpExtra {
    param($Cluster, $Choice)
    $Cluster.Place = Get-CatchUpPlace -Choice $Choice
    $Cluster.Address = @{}
    try { $Cluster.More = Get-CatchUpMore -Node $Cluster.Node }
    catch { $Cluster.More = $null; $Cluster.Problems.More = Get-CatchUpWhy -Problem $_ }
    foreach ($node in @($Cluster.Base.Nodes)) {
        $name = "$($node.Name)"
        if ($Cluster.Network -and $name -eq (Get-CatchUpShort $Cluster.Node)) { $Cluster.Address[$name] = "$($Cluster.Network.Address)"; continue }
        try { $Cluster.Address[$name] = "$((Get-ChapterTwoClusterNetwork -Node $name).Address)" }
        catch { $Cluster.Problems.Address = @(@($Cluster.Problems.Address | Where-Object { $_ }) + "$name ($(Get-CatchUpWhy -Problem $_))") -join '; ' }
    }
}

# The rows of what comes on top of task 18.1.
function Get-CatchUpExtraRows {
    param($Cluster)
    if ("$($Cluster.Place)") { Get-ClusterRow -Read 'Its unit' -Value "$($Cluster.Place)" }
    foreach ($name in @($Cluster.Address.Keys | Sort-Object)) { Get-ClusterRow -Read "Address of $name" -Value "$($Cluster.Address[$name])" }
    if ($Cluster.Problems.Address) { Get-ClusterRow -Read 'Address' -Value "not read: $($Cluster.Problems.Address)" }
    if ($Cluster.Problems.More) { return (Get-ClusterRow -Read 'Witness, address, time' -Value "not read: $($Cluster.Problems.More)") }
    Get-ClusterRow -Read 'Address of the cluster' -Value "$($Cluster.More.Address)"
    $witness = "$($Cluster.More.Witness)"
    if (-not $witness) { $witness = 'none: it has no witness in Azure' }
    Get-ClusterRow -Read 'Account of the witness' -Value $witness
    $time = @(Get-CatchUpTimeServers -More $Cluster.More) -join ', '
    if (-not $time) { $time = 'the domain' }
    Get-ClusterRow -Read 'Time from' -Value $time
}

# The work of the task: the choice, one of its servers, everything that is read through it, its table and its lines.
function Read-CatchUpNew {
    param($Ctx, $Step)
    $own = $Ctx.CatchUp.Own
    $choice = Read-CatchUpNewChoice -Own $own -Cfg $Ctx.Cfg
    $node = Read-CatchUpNewNode -Choice $choice -Own $own
    Write-Line 'INFO' "$($choice.Name) is read through its server $node. Nothing is changed."
    $cluster = Get-ChapterTwoClusterFacts -Name "$($choice.Name)" -Node $node
    if (-not $cluster.Problems.System -and -not "$($cluster.System.Version)") {
        throw "$($cluster.Name) runs $($cluster.Base.Windows) and is no Azure Local system: it is not the new cluster of this work"
    }
    Read-CatchUpExtra -Cluster $cluster -Choice $choice
    $Ctx.CatchUp.New = $cluster
    $own.Old = Select-CatchUpOld -Names $own.Olds -New "$($cluster.Name)"
    Write-Table @(@(Get-ClusterRows -Cluster $cluster) + @(Get-CatchUpExtraRows -Cluster $cluster))
    $lines = @((Get-ClusterSystemLine -Cluster $cluster), (Get-ClusterNodesLine -Cluster $cluster), (Get-ClusterAzureLine -Cluster $cluster),
        (Get-ClusterStorageLine -Cluster $cluster))
    Write-CatchUpLines -Ctx $Ctx -Step $Step -Lines $lines
    $Step.Data.Said = "$($cluster.Name) with $(@($cluster.Base.Nodes).Count) server(s) is read; $(Get-ChapterTwoLinesText -Lines $lines)"
}
