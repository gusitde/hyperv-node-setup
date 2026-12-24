# Task 18.1 for real: the cluster that gets a new server. It asks which cluster is meant, from the list of the
# clusters that Active Directory knows, finds one of its nodes, and reads the cluster through that node: its nodes,
# the version of its system, where it lives in Azure, its networks, its storage, its witness (Cluster/Read.ps1). It
# judges what must hold before a server joins (Cluster/Lines.ps1) and shows what a new server must match
# (Cluster/Rows.ps1). What it read is kept for the tasks after it in this run: they take the facts of the cluster
# from the cluster, not from a text that was typed. The task changes nothing, on no server.

# The task, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep18x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Cluster = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-ClusterStepLeftOut }
    $step.Action = { param($c, $s) Invoke-ClusterStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': this session cannot ask.
function Get-ClusterStepLeftOut {
    if (Test-CanAsk) { return '' }
    return 'this session cannot ask: the cluster is chosen at the console of the server'
}

# Why a task ends that asked for a name and got none.
$script:ClusterNoName = 'no name was typed in a form that can be used'

# A name of a computer, typed: of a cluster or of one of its nodes. Three tries; then the task ends.
function Read-ClusterTypedName {
    param([string]$Ask)
    for ($try = 1; $try -le 3; $try++) {
        $typed = "$(Read-Answer "  $Ask, a computer name like AZL-N1 or azl-n1.corp.example")".Trim()
        if ($typed -match '\A[A-Za-z0-9]([A-Za-z0-9-]{0,62})(\.[A-Za-z0-9-]{1,63})*\z' -and $typed -notmatch '\A[\d.]+\z') { return $typed }
        Write-Line 'WARN' "'$typed' cannot be used: a computer name like AZL-N1 or azl-n1.corp.example, not an address."
    }
    throw $script:ClusterNoName
}

# The clusters that the directory knows, for the list of a question: without those of $Without, and with $First on
# top. None when the directory cannot be read (a WARN line says why).
function Get-ClusterChoices {
    param([string]$First, [string[]]$Without)
    try { $known = @(Get-ChapterTwoClusterNames | Where-Object { $Without -notcontains "$($_.Name)" }) }
    catch {
        Write-Line 'WARN' "The clusters of Active Directory could not be read ($((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()))."
        return
    }
    $known | Where-Object { "$($_.Name)" -eq $First }
    $known | Where-Object { "$($_.Name)" -ne $First }
}

# Which cluster is meant: chosen from the clusters that the directory knows. The last line of the list is for a
# cluster that the list does not have: its name is typed. A directory that cannot be read, or knows no cluster,
# leaves the typed name. $Question and $Ask: the question over the list, and the words before a typed name; they
# are those of task 18.1 unless a task gives its own. A task can say more: $First, the cluster that is the likely
# one, stands first and Enter takes it; the clusters of $Without are not in the list; $None is one more line, for
# the answer that there is no such cluster. Returns @{ Name; Place }; Place is '' for a typed name, and both are ''
# for the line $None.
function Read-ClusterChoice {
    param([string]$Question = 'Which cluster gets the new server?', [string]$Ask = 'The name of the cluster that gets the new server',
        [string]$First = '', [string[]]$Without = @(), [string]$None = '')
    $known = @(Get-ClusterChoices -First $First -Without $Without)
    if ($known.Count -eq 0 -and -not $None) { return @{ Name = (Read-ClusterTypedName -Ask $Ask); Place = '' } }
    $options = @($known | ForEach-Object { "$($_.Name)" }) + @('another cluster: its name is typed') + @($None | Where-Object { $_ })
    $default = -1
    if ($First -and $known.Count -gt 0 -and "$($known[0].Name)" -eq $First) { $default = 0 }
    $pick = Read-Choice -Question $Question -Options $options -Default $default
    if ($pick -lt 0) { throw 'no cluster was chosen' }
    if ($pick -lt $known.Count) { return $known[$pick] }
    if ($pick -gt $known.Count) { return @{ Name = ''; Place = '' } }
    return @{ Name = (Read-ClusterTypedName -Ask $Ask); Place = '' }
}

# The node through which the cluster is read: found among the computers that lie where the name of the cluster
# lies in the directory, or asked when none of them answers as a node of it.
function Read-ClusterNode {
    param($Choice)
    $node = ''
    if ("$($Choice.Place)") {
        Write-Line 'INFO' "A node of $($Choice.Name) is looked for among the computers that lie next to its name in the directory."
        try { $node = Find-ChapterTwoClusterNode -Cluster "$($Choice.Name)" -Guesses @(Get-ChapterTwoClusterNodeGuesses -Place "$($Choice.Place)") }
        catch { $node = '' }
    }
    if ($node) { return $node }
    Write-Explain @("A remote session reaches a node by the node's own name, not a cluster by the name of the cluster.",
        "No node of $($Choice.Name) was found by itself: name one.")
    return (Read-ClusterTypedName -Ask "The name of one node of $($Choice.Name)")
}

# Everything that is read from the cluster, through one node. The first read proves the node: it must name the
# cluster that was meant. Every further part is a read of its own: one that fails leaves the others standing, and
# is kept with its reason in Problems, so that its lines read NOT CHECKED.
function Get-ChapterTwoClusterFacts {
    param([string]$Name, [string]$Node)
    try { $base = Get-ChapterTwoClusterBase -Node $Node }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        throw "$Node could not be read as a node of a cluster ($why). It must answer by that name, and your account must be an administrator of it"
    }
    # A name that was typed may be the full name of the cluster: the cluster names itself by its first part alone.
    if ("$($base.Name)" -ne ("$Name" -split '\.')[0]) { throw "$Node is a node of the cluster $($base.Name), not of ${Name}: nothing more was read" }
    $cluster = @{ Name = "$($base.Name)"; Node = $Node; Base = $base; Problems = @{} }
    $parts = [ordered]@{ System = 'Get-ChapterTwoClusterSystem'; Azure = 'Get-ChapterTwoClusterAzure'
        Network = 'Get-ChapterTwoClusterNetwork'; Storage = 'Get-ChapterTwoClusterStorage' }
    foreach ($part in @($parts.Keys)) {
        try { $cluster[$part] = & $parts[$part] -Node $Node }
        catch { $cluster[$part] = $null; $cluster.Problems[$part] = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
    }
    return $cluster
}

# The work of the task: the cluster, one of its nodes, what that node answers, the lines, and what a new server
# must match. What was read is kept for the tasks after this one.
function Invoke-ClusterStep {
    param($Ctx, $Step)
    $choice = Read-ClusterChoice
    $node = Read-ClusterNode -Choice $choice
    Write-Line 'INFO' "$($choice.Name) is read through its node $node. Nothing is changed."
    $cluster = Get-ChapterTwoClusterFacts -Name "$($choice.Name)" -Node $node
    $Step.Data.Cluster = $cluster
    $Ctx.Cluster = $cluster
    Write-Table @(Get-ClusterRows -Cluster $cluster)
    $cluster.Lines = @(Get-ClusterLines -Cluster $cluster)
    $Step.Data.Lines = $cluster.Lines
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Write-Line 'INFO' 'What a new server must match, from what was read on the cluster:'
    Write-Table @(Get-ClusterNeedsRows -Cluster $cluster)
}
