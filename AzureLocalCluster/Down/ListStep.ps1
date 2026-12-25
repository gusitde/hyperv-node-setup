# Task 17.3 for real: the list of what the old cluster leaves behind (HyperV-Node.takedown.json), written while the old cluster still answers.
# It reads the old cluster through one of its servers and each server that is up, the directory, DNS and Azure, and who else uses what
# can be shared. It writes the list and changes nothing else. For an old cluster that was deployed from Azure the step ends here: the page
# of the list names every record for Microsoft Support.

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep17x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Doubts = @() }; Again = $true }
    $step.Ready = { param($c, $s) $null = $s; Get-DownListLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Write-DownListStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-DownListStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or ''. Throws when a list is there and cannot be read.
function Get-DownListLeftOut {
    param($Ctx)
    $down = Get-DownRun -Ctx $Ctx
    $why = Get-DownReleasedWhy
    if ($why) { return $why }
    if (-not $down.Name) { return 'task 17.1 did not name the old cluster in this run' }
    if (-not $down.Kind) { return "of which kind $($down.Name) is, is not known (line T-1 of task 17.1)" }
    $need = 'Az.Accounts', 'Az.Resources', 'RSAT-AD-PowerShell'
    $gone = @(Get-ChapterTwoToolState | Where-Object { $need -contains $_.Tool.Name -and $_.State -ne 'there' } | ForEach-Object { "$($_.Tool.Name)" })
    if ($gone.Count -gt 0) { return "a tool for it is not on this server ($($gone -join ', ')): task 7.1 installs it" }
    $place = Get-FormPlace
    if (@('Cluster', 'Tenant', 'Subscription', 'Group' | Where-Object { -not $place[$_] }).Count -eq 0) { return '' }
    return 'the parameters file does not name the new cluster and its place in Azure, so nothing of it could be kept from the list: the catch-up ' +
        '(letter C on the first page) writes them'
}

# Everything that this run reads for the list: @{ Old; World; New; Entries; Vms; Looked } (Save-DownListRead takes it as it is).
function Get-DownListRead {
    param($Down)
    Write-ChapterTwoWrapped -Status 'INFO' -Text "reads the old cluster $($Down.Name) through $($Down.Node), and each of its servers that is up"
    $was = Read-GuardFile -Kind 'takedown'
    $old = Get-DownListOld -Down $Down -Rows @($was['nodes'])
    Write-ChapterTwoWrapped -Status 'INFO' -Text 'reads what belongs to the new cluster, and the settings of every cluster that your account can see in Azure'
    $new = Get-DownListNew
    $world = Get-DownListWorld
    Write-ChapterTwoWrapped -Status 'INFO' -Text 'reads the accounts, the names in DNS, the records in Azure, and who else uses what can be shared'
    $own = @(Get-DownListClusterEntries -Old $old) + @(Get-DownListMachineEntries -Old $old -World $world)
    $own += @(Get-DownListWitnessEntry -Old $old -World $world) + @(Get-DownListVaultEntries -Old $old -World $world)
    $own += @(Get-DownListGroupEntries -Entries $own -World $world)
    $all = $own + @(Get-DownListLockEntries -Entries $own) + @(Get-DownListIdentityEntries -Entries $own)
    $all += @(Get-DownListAccountEntries -Old $old) + @(Get-DownListDnsEntries -Old $old)
    $groups = @($own | Where-Object { $_.kind -eq 'group' } | ForEach-Object { $_.id })
    if ($old.Kind -eq 'azure') { $all += @(Get-DownListSystemEntries -Groups $groups -Vms $Down.Vms -World $world) }
    # what an earlier run found and this one does not name any more is still the old cluster's own, and no other user
    $ids = @($all | ForEach-Object { "$($_.id)" })
    $before = @(Get-DownEntries | Where-Object { $ids -notcontains "$($_.id)" })
    $me = Get-DownListOwn -Cluster (Get-DownListClusterRow -Old $old -World $world -Was $was['cluster']) -Entries ($all + $before)
    $all = @($all | ForEach-Object { Get-DownListJudged -Entry $_ -World $world -Own $me -New $new })
    return @{ Old = $old; World = $world; New = $new; Entries = $all; Vms = @($Down.Vms); Looked = @(Get-DownListLooked -Old $old) }
}

# The things that this run looked for by a name, each as its kind and its name: when nothing was found for one, there is none.
function Get-DownListLooked {
    param($Old)
    $names = @(@($Old.Servers | ForEach-Object { $_.Name }) + @($Old.Names | ForEach-Object { $_.Name; $_.Dns }) | Where-Object { $_ } | Select-Object -Unique)
    foreach ($name in $names) { "account:$name"; "dns:$name" }
    foreach ($server in @($Old.Servers)) { "machine:$($server.Name)" }
}

# Says below the table which of its tasks are a dry run in this version: nobody may think that the wizard takes these things away.
function Write-DownListDry {
    param([object[]]$Entries)
    $tasks = @($Entries | Where-Object { $_ -and "$($_.says)" -eq 'remove' -and -not "$($_.goneAt)" } | ForEach-Object { "$($_.task)" } | Sort-Object -Unique)
    $dry = @($tasks | Where-Object { -not (Test-ChapterTwoTaskReal -Id $_) })
    if ($dry.Count -eq 0) { return }
    Write-ChapterTwoWrapped -Status 'WARN' -Text ("Dry run in this version: task $($dry -join ', '). The wizard removes nothing of this list. It is for the " +
        'people who run Azure, the directory and the DNS: they take each thing away once nobody needs the old cluster any more.')
}

# The work of the task: reads, writes, and shows what stands on the list. For a cluster that was deployed from Azure it writes the page as well.
function Write-DownListStep {
    param($Ctx, $Step)
    $down = Get-DownRun -Ctx $Ctx
    $down.Listed = $false
    Assert-DownListMine -Cluster $down.Name
    $null = Open-FormAzure -Place (Get-FormPlace)
    $read = Get-DownListRead -Down $down
    $Step.Data.Doubts = @($read.Old.Doubts)
    $all = @(Save-DownListRead -Read $read)
    $down.Listed = $true
    Write-Table @(Get-DownListRows -Entries $all)
    Write-DownListDry -Entries $all
    foreach ($text in @(Get-DownListReasons -Entries $all)) { Write-ChapterTwoWrapped -Status 'INFO' -Text $text }
    foreach ($text in $Step.Data.Doubts) { Write-ChapterTwoWrapped -Status 'WARN' -Text "NOT CHECKED: $text" }
    if ($down.Kind -ne 'azure') { return }
    Show-ReportPages -Paths @(Write-DownVerifyPage -Entries @($all | ForEach-Object { ConvertTo-DownVerifyEntry -Entry $_ }))
}

# Reads the list back: how many things are on it, how many of them a task removes, and what is open. A list with a gap says which; for a cluster
# that was deployed from Azure the step ends.
function Test-DownListStep {
    param($Ctx, $Step)
    $all = @(Get-DownEntries)
    if ($all.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'the list holds nothing, and an old cluster leaves at least its own account') }
    $mine = @($all | Where-Object { $_.says -eq 'remove' -and -not $_.goneAt })
    $text = "the list is there: $($all.Count) things"
    if ($mine.Count -gt 0) { $text += "; for tasks $(@($mine | ForEach-Object { $_.task } | Sort-Object -Unique) -join ', '): $($mine.Count)" }
    $text += "; left to you: $(@($all | Where-Object { $_.says -in 'left to you', 'do not delete' }).Count)"
    $open = @($all | Where-Object { $_.says -eq 'not checked' })
    if ($open.Count -gt 0) { $text += "; NOT CHECKED: $($open.Count)" }
    $bare = @((Read-GuardFile -Kind 'takedown')['nodes'] | Where-Object { $_ -and -not "$($_.tag)" } | ForEach-Object { "$($_.name)" })
    if ($bare.Count -gt 0) { $text += "; no service tag is known of $($bare -join ', '), so task 17.6 releases nothing" }
    if (@($Step.Data.Doubts).Count -gt 0) { $text += "; $(@($Step.Data.Doubts) -join '; ')" }
    $gaps = ($open.Count + $bare.Count + @($Step.Data.Doubts).Count) -gt 0
    if ((Get-DownRun -Ctx $Ctx).Kind -ne 'azure') { return (New-StepCheck -Ok $true -Good $text -Gaps:$gaps) }
    $end = 'Microsoft Support first: this cluster was deployed from Azure, and the step ends here. The page HyperV-Node.takedown.html names every record'
    return (New-StepCheck -Ok $true -Good "$end; $text" -Stops)
}
