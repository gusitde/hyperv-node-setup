# The wait of task 18.4 for the storage network, and what the tasks after it go by then. The command at the node makes the network,
# waits for it, and writes last into the system's own definition that storage goes through switches: a third server is taken by
# that word alone (line C-6).

$script:JoinNetSeconds = 20
$script:JoinNetMinutes = 30
$script:JoinNetComesMinutes = 10
$script:JoinNetMisses = 6

# One look at the networks. A look that fails is counted: the node can be away for a moment while its network is made. Several in
# a row end the wait with the reason.
function Read-JoinNetLook {
    param([string]$Node, $Wait)
    try { $state = Get-JoinNetState -Node $Node; $Wait.Misses = 0; return $state }
    catch {
        $Wait.Misses++
        $why = Get-GuardProblem -Problem $_
        if ($Wait.Misses -ge $script:JoinNetMisses) { throw "the networks of the node could not be read $($Wait.Misses) times in a row: $why" }
        Write-Line 'WARN' "The networks could not be read ($why). They are read again."
        return $null
    }
}

# What the wait says of one look: '' when the storage network is ready.
function Get-JoinNetWaitText {
    param($State)
    if (@($State.Storage).Count -eq 0) { return 'There is no storage network yet.' }
    $open = @(Get-JoinNetOpen -State $State -Names @($State.Storage))
    if ($open.Count -eq 0) { return '' }
    return "Not ready yet: $($open -join '; ')."
}

# Waits until every node says Completed and Success of the storage network. A network that does not come at all, or does not get ready, is
# no reason to type the command again: the window at the node says what it did.
function Wait-JoinNet {
    param($Cluster)
    $node = "$($Cluster.Node)"
    $name = Get-JoinNodeName -Cluster $Cluster
    $wait = @{ Misses = 0; Said = '' }
    $tries = [int]($script:JoinNetMinutes * 60 / $script:JoinNetSeconds)
    for ($try = 1; $try -le $tries; $try++) {
        $state = Read-JoinNetLook -Node $node -Wait $wait
        if ($state) {
            $say = Get-JoinNetWaitText -State $state
            if (-not $say) { return }
            if ($say -ne $wait.Said) { Write-ChapterTwoWrapped -Status 'INFO' -Text $say }
            $wait.Said = $say
            $late = @($state.Storage).Count -eq 0 -and $try * $script:JoinNetSeconds -ge $script:JoinNetComesMinutes * 60
            if ($late) { throw "after $script:JoinNetComesMinutes minutes there is no storage network: read what the window on $name says" }
        }
        if ($try -lt $tries) { Start-Sleep -Seconds $script:JoinNetSeconds }
    }
    throw "after $script:JoinNetMinutes minutes the storage network is not ready. $($wait.Said) Read what the window on $name says"
}

# What the system says of itself once the network is ready: whether storage is cabled server to server. The command says it at its very end,
# so it is asked again for two minutes. $null when it could not be read.
function Wait-JoinNetSaid {
    param($Cluster)
    $system = $null
    for ($try = 1; $try -le 7; $try++) {
        try { $system = Get-ChapterTwoClusterSystem -Node "$($Cluster.Node)" } catch { $system = $null }
        if ("$($system.Switchless)") { return $system }
        if ($try -lt 7) { Start-Sleep -Seconds $script:JoinNetSeconds }
    }
    return $system
}

# Takes the new network into what this run knows of the cluster, and judges the lines again that name it: C-6 of task 18.1, N-4 and N-5 of
# task 18.2. One that is not OK now keeps the server from joining.
function Set-JoinNetSeen {
    param($Ctx, $Step)
    $cluster = $Ctx.Cluster
    $cluster.Network = Get-ChapterTwoClusterNetwork -Node "$($cluster.Node)"
    $system = Wait-JoinNetSaid -Cluster $cluster
    if ($system) { $cluster.System = $system }
    $cluster.Lines = @(Get-ClusterLines -Cluster $cluster)
    if ($Ctx.Join) { $Ctx.Join.Lines = @(Get-JoinLines -Join $Ctx.Join) }
    $again = @(@($cluster.Lines) + @($Ctx.Join.Lines) | Where-Object { $_ -and 'C-6', 'N-4', 'N-5' -contains $_.Id -and $_.Result -ne 'OK' })
    if ($again.Count -gt 0) { Write-ChapterTwoLines -Lines $again }
    $said = "$($cluster.Name) has its storage network, Success and Completed: $(Get-ClusterStorageWhere -Cluster $cluster)"
    if ($again.Count -gt 0) { $said += "; now open: $(@($again | ForEach-Object { $_.Id }) -join ', ')" }
    if (-not "$($cluster.System.Switchless)") { $said += '; the system does not say yet that storage goes through switches' }
    $Step.Data.Said = $said
    $Step.Data.Gaps = ($again.Count -gt 0 -or -not "$($cluster.System.Switchless)")
}
