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

# Why the new cluster counts as formed by what Azure says, or '': its deployment runs, or has ended well. A plan that was only
# validated has formed nothing, and after a deployment that failed the servers may be installed again. Throws when Azure
# does not answer.
function Get-GuardFormedAzure {
    param($Place)
    $now = Get-FormSettings -Place $Place
    if ($now.Mode -ne 'Deploy' -or $now.State -in 'Failed', 'Canceled', 'Error') { return '' }
    return "Azure says of its deployment: $($now.State)"
}

# Why the new cluster counts as formed, or '' when it is proven that it is not. A note says so: task 15.5 or the catch-up read it formed,
# or step 16 began to move a VM to it. Without a note Azure is asked when this window is signed in there, and else the directory: a window
# of steps 13 and 14 may have no sign-in, or not even the tools of task 7.1. When neither answers, the cluster counts as formed.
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
    try { if (Test-ChapterTwoAzureWindow -Subscription "$($Place.Subscription)") { return (Get-GuardFormedAzure -Place $Place) } } catch { $null = $_ }
    try { $there = Test-GuardInDirectory -Cluster $Place.Cluster -Domain "$($file.cluster.domain)" }
    catch { return "neither Azure nor the directory says that it is not ($(Get-GuardProblem -Problem $_))" }
    if ($there) { return 'the directory holds an account of that name' }
    return ''
}

# The service tags of the nodes of the new cluster, read now through one of them. Throws when no server of the plan answers as its
# node, or when the tag of a node is not known. A node that is down is in the list as well. A node that does not say its tag has the
# one that the plan names for a server of that name.
function Get-GuardNewTags {
    param($Place)
    $servers = @((Read-ChapterTwoParameters).servers | Where-Object { $_ })
    $door = Find-ChapterTwoClusterNode -Cluster $Place.Cluster -Guesses @($servers | ForEach-Object { "$($_.name)" })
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
        $do = 'Its nodes must answer first. If it was never formed, sign in to Azure in this window (task 7.2): Azure says so'
        return "$($why): nobody knows whether $($Ask.Who) is one of them. $do"
    }
    $Ask.NewTags = @(@($Ask.NewTags | Where-Object { $_ }) + $tags)
    if ($tags -notcontains $Ask.Tag) { return '' }
    return "$($Ask.Who) is a node of $name, which carries the VMs. The repair of a node is work with Microsoft Support"
}

# Rule 1: the new cluster. Two names count: the one that is noted as formed, and the one of the plan. Most often they are the same; a plan
# that has got another name since does not free the servers of the cluster that stands.
function Get-GuardNewStop {
    param($Ask)
    $plan = Get-FormPlace
    $Ask.Formed = ''
    $Ask.NewTags = @()
    foreach ($name in @("$((Read-ChapterTwoParameters).formed.cluster)", "$($plan.Cluster)" | Where-Object { $_ } | Sort-Object -Unique)) {
        $place = @{} + $plan
        $place.Cluster = $name
        $stop = Get-GuardPlaceStop -Ask $Ask -Place $place
        if ($stop) { return $stop }
    }
    return ''
}
