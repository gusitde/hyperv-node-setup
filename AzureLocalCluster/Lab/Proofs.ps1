# Which of the tasks that cannot be taken back this version offers. A server that joined a cluster never leaves it, and an old cluster that
# was let go does not come back: a customer gets such a task only after a run on real servers has shown everything that it rests on
# (Lab/LabProofs.psd1). A list that cannot be read, or that does not name the task, is no yes: it throws, and the task fails before
# it asks anything.

function Get-LabList {
    return (Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'LabProofs.psd1'))
}

# The sentence that a build for the lab says at the head of every step; '' in a release. Without the list the head says nothing: the
# tasks that need it fail by themselves.
function Get-LabBuildText {
    try { $list = Get-LabList } catch { return '' }
    if (-not "$($list.Build)") { return '' }
    return "$($list.Build): a copy for test servers alone, never for a customer. It offers what no run on real servers has shown yet."
}

# The points that a task still waits for, as their texts, in their order.
function Get-LabOpen {
    param([string]$Id)
    $list = Get-LabList
    if ("$($list.Build)") { return @() }
    $points = @($list.Points | Where-Object { $_ -and @($_.Tasks) -contains $Id })
    if ($points.Count -eq 0) { throw "the list of what runs on real servers have shown does not name task $Id" }
    return @($points | Where-Object { "$($_.Shown)" -notmatch '\A\d{4}-\d{2}-\d{2}\z' } | ForEach-Object { "$($_.Text)" })
}

# Why this version does not offer a task, or ''.
function Get-LabLeftOut {
    param([string]$Id)
    $open = @(Get-LabOpen -Id $Id)
    if ($open.Count -eq 0) { return '' }
    $more = ''
    if ($open.Count -gt 1) { $more = " (and $($open.Count - 1) more)" }
    return "this version does not offer it yet: no run on real servers has shown $($open[0])$more"
}
