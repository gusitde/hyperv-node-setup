# The first question of the guard (Guard/Guard.ps1): is the new cluster formed, and which servers are its nodes? From then on it
# carries the VMs, or is about to: none of its nodes is ever installed again or cleared, also when it is switched off and says
# nothing itself. While nobody can say which servers are its nodes, no server is. Everything here reads.

# The computer accounts of the domain that carry the name of the new cluster or belong to its domain controllers (their group is
# 516), each with Name and Group. It needs no tool of task 7.1, for steps 13 and 14 can be chosen before it.
function Get-GuardAccounts {
    param([string]$Cluster, [string]$Domain)
    $search = New-Object System.DirectoryServices.DirectorySearcher
    try {
        $search.SearchRoot = New-DirectoryRootEntry -Root $Domain
        $search.Filter = "(&(objectCategory=computer)(|(primaryGroupID=516)(sAMAccountName=$(ConvertTo-LdapValue $Cluster)`$)))"
        $search.PageSize = 200
        foreach ($name in 'samaccountname', 'primarygroupid') { $null = $search.PropertiesToLoad.Add($name) }
        foreach ($one in @($search.FindAll())) {
            @{ Name = "$(@($one.Properties['samaccountname'])[0])"; Group = "$(@($one.Properties['primarygroupid'])[0])" }
        }
    }
    finally { $search.Dispose() }
}

# Whether the directory of the domain holds an account with the name of the new cluster: a cluster that was formed has one.
# Every domain has domain controllers: an answer that shows none of them is no answer, and throws.
function Test-GuardInDirectory {
    param([string]$Cluster, [string]$Domain)
    $seen = @(Get-GuardAccounts -Cluster $Cluster -Domain $Domain)
    if (@($seen | Where-Object { $_.Group -eq '516' }).Count -eq 0) { throw "the directory of $Domain shows not even its domain controllers" }
    return (@($seen | Where-Object { $_.Name -eq "$Cluster`$" }).Count -gt 0)
}

# What Azure says of the new cluster at the place of the plan: $null when it has nothing there, else @{ Why }. Why the cluster counts as
# formed, or '': its deployment runs, or has ended well. A plan that was only validated has formed nothing, and after a deployment that
# failed the servers may be installed again. Throws when Azure does not answer.
function Get-GuardFormedAzure {
    param($Place)
    $now = Get-FormSettings -Place $Place
    if (-not $now.Mode) { return $null }
    if ($now.Mode -ne 'Deploy' -or $now.State -in 'Failed', 'Canceled', 'Error') { return @{ Why = '' } }
    return @{ Why = "Azure says of its deployment: $($now.State)" }
}

# The same question to the directory, where a cluster that was formed has an account. $Nothing: Azure answered, and has nothing at the
# place of the plan. That alone proves nothing: a cluster that was formed in the portal can stand in another resource group.
function Get-GuardFormedDirectory {
    param([string]$Cluster, [string]$Domain, [switch]$Nothing)
    $azure = 'Azure shows nothing of it at the place of the plan'
    try { $there = Test-GuardInDirectory -Cluster $Cluster -Domain $Domain }
    catch {
        $why = Get-GuardProblem -Problem $_
        if ($Nothing) { return "$azure, and the directory could not be asked ($why)" }
        return "neither Azure nor the directory says that it is not ($why)"
    }
    if (-not $there) { return '' }
    if ($Nothing) { return "$azure, but the directory holds an account of that name" }
    return 'the directory holds an account of that name'
}

# Why the new cluster counts as formed, or '' when it is proven that it is not. A note says so: task 15.5 or the catch-up read it formed,
# or step 16 began to move a VM to it. Without a note Azure is asked when this window is signed in there. The directory is asked when Azure
# is not (a window of steps 13 and 14 may have no sign-in, or not even the tools of task 7.1), and when Azure has nothing at the
# place of the plan. When neither can say it, the cluster counts as formed.
function Get-GuardFormedWhy {
    param($Place)
    if (-not $Place.Cluster) { return '' }
    $file = Read-ChapterTwoParameters
    $who = 'task 15.5'
    if ("$($file.formed.by)") { $who = "$($file.formed.by)" }
    if ("$($file.formed.cluster)" -eq $Place.Cluster) { return "$who read it as formed, $($file.formed.at)" }
    $moves = Read-AcrossRecord
    if ($moves.Doubt) { return "$($moves.Doubt)" }
    if (@($moves.Moves | Where-Object { "$($_.toCluster)" -eq $Place.Cluster }).Count -gt 0) { return 'step 16 began to move VMs to it' }
    $nothing = $false
    try {
        if (Test-ChapterTwoAzureWindow -Subscription "$($Place.Subscription)") {
            $azure = Get-GuardFormedAzure -Place $Place
            if ($azure) { return $azure.Why }
            $nothing = $true
        }
    }
    catch { $null = $_ }
    return (Get-GuardFormedDirectory -Cluster $Place.Cluster -Domain "$($file.cluster.domain)" -Nothing:$nothing)
}

# The service tags of the nodes of the new cluster, read now through one of them. Throws when no server of the plan answers as its
# node, and none that step 16 moved a VM to, or when the tag of a node is not known. A node that is down is in the list as well. A node
# that does not say its tag has the one that the plan names for a server of that name.
function Get-GuardNewTags {
    param($Place)
    $servers = @((Read-ChapterTwoParameters).servers | Where-Object { $_ })
    $names = @($servers | ForEach-Object { "$($_.name)" })
    $names += @((Read-AcrossRecord).Moves | Where-Object { "$($_.toCluster)" -eq $Place.Cluster } | ForEach-Object { "$($_.toNode)" })
    $door = Find-ChapterTwoClusterNode -Cluster $Place.Cluster -Guesses @($names | Where-Object { $_ } | Select-Object -Unique)
    if (-not $door) { throw 'no server of the plan answers as a node of it; letter C of the first page reads its servers into the plan' }
    $all = @()
    foreach ($node in @((Get-ChapterTwoClusterBase -Node $door).Nodes)) {
        $tags = @("$($node.Serial)" | Where-Object { $_ })
        $plan = @($servers | Where-Object { "$($_.name)" -eq "$($node.Name)" -and "$($_.serviceTag)" })
        if ($tags.Count -eq 0) { $tags = @($plan | ForEach-Object { "$($_.serviceTag)" }) }
        if ($tags.Count -eq 0) { throw "the service tag of its node $($node.Name) is not known" }
        $all += $tags
    }
    return $all
}

# What frees a server while the new cluster only counts as formed and nobody can read its nodes: each reason has a way of its own.
function Get-GuardFormedDo {
    param([string]$Formed)
    $do = 'Its nodes must answer first'
    if ($Formed -like 'step 16*') { return "$do. If that cluster is gone for good, put the record of its moves aside ($(Get-AcrossRecordPath))" }
    if ($Formed -like '*, but the directory holds*') {
        return "$do. If it was never formed, that account is left over from a deployment that failed: whoever runs the directory takes it away"
    }
    if ($Formed -like '*, and the directory could not be asked*') { return "$do. If it was never formed, the directory says so once it answers" }
    return "$do. If it was never formed, sign in to Azure in this window (task 7.2): Azure says so"
}

# Rule 1 for one cluster that counts as new ($Place.Cluster): a node of it is refused, and every server while its nodes cannot be read.
# What was found is added to $Ask for the rules after it: Formed (why it counts as formed) and NewTags.
function Get-GuardPlaceStop {
    param($Ask, $Place)
    $formed = Get-GuardFormedWhy -Place $Place
    if (-not $formed) { return '' }
    $Ask.Formed = $formed
    $name = "the new cluster $($Place.Cluster)"
    try { $tags = @(Get-GuardNewTags -Place $Place) }
    catch {
        $why = "$name counts as formed ($formed), and its nodes could not be read now ($(Get-GuardProblem -Problem $_))"
        return "$($why): nobody knows whether $($Ask.Who) is one of them. $(Get-GuardFormedDo -Formed $formed)"
    }
    $Ask.NewTags = @(@($Ask.NewTags | Where-Object { $_ }) + $tags)
    if ($tags -notcontains $Ask.Tag) { return '' }
    return "$($Ask.Who) is a node of $name, which carries the VMs. The repair of a node is work with Microsoft Support"
}

# The clusters that step 16 moved VMs to, or began to: each carries VMs, whoever formed it. One that a file names as an old one is not among
# them, for a VM can have been moved back to it: the one of the parameters, the one on the list of step 17, and every cluster of which
# step 11 paused a node, also when it was taken down since. Throws when the record of those moves cannot be read.
function Get-GuardMovedTo {
    $record = Read-AcrossRecord
    if ($record.Doubt) { throw "$($record.Doubt)" }
    $old = @("$((Read-ChapterTwoParameters).oldCluster.name)", "$((Read-GuardFile -Kind 'takedown')['cluster'].name)")
    $old += @((Read-ChapterTwoDrainRecords).Values | ForEach-Object { ("$($_.Cluster)" -split '/')[0] })
    return @($record.Moves | ForEach-Object { "$($_.toCluster)" } | Where-Object { $_ -and $old -notcontains $_ } | Sort-Object -Unique)
}

# Rule 1: the new cluster. These names count: the one that is noted as formed, the one of the plan, and every cluster that step 16 moved VMs
# to. Most often they are the same; a plan that has got another name since does not free the servers of the cluster that stands, and
# neither does one that was formed by hand under a name that no plan knows. A cluster that only the moves name keeps its own nodes back
# and no more: the node that step 11 holds paused in the old one can still become the first server of the plan.
function Get-GuardNewStop {
    param($Ask)
    $plan = Get-FormPlace
    $Ask.Formed = ''
    $Ask.NewTags = @()
    $noted = @("$((Read-ChapterTwoParameters).formed.cluster)", "$($plan.Cluster)" | Where-Object { $_ } | Sort-Object -Unique)
    foreach ($name in @($noted + @(Get-GuardMovedTo | Where-Object { $noted -notcontains $_ }))) {
        $place = @{} + $plan
        $place.Cluster = $name
        $formed = $Ask.Formed
        $stop = Get-GuardPlaceStop -Ask $Ask -Place $place
        if ($stop) { return $stop }
        if ($noted -notcontains $name) { $Ask.Formed = $formed }
    }
    return ''
}
