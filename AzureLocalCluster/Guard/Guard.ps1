# One guard for every task that takes a server out of its old life. Tasks 13.1, 14.1, 14.3, 14.4, 14.5 and 14.7 ask it before they do
# anything, and the ones that wait for a typed word ask it once more after it. It knows a server by its service tag, as the server
# or its iDRAC names it: a server that is switched off, or whose cluster service has stopped, gets the same answer as one that
# runs. Its rules, in this order: a node of the new cluster is refused (Guard/Formed.ps1); a server that joined it, or began to, is
# refused (Guard/Lists.ps1); a node of an old cluster needs the pause of step 11 or the release of step 17 (Guard/Old.ps1).

# What the guard says of a server: @{ Stop; Released }. Stop: why the server is not prepared, installed or cleared now, or ''. Released: step
# 17 has released it, and it is not cleared yet. A read that fails is a reason to stop, never a yes. $Facts: what the caller has just
# read of the server (Get-ChapterTwoServerFacts), when it has.
function Get-ServerGuard {
    param([string]$Tag, [string]$Name, $Facts = $null)
    $ask = @{ Tag = $Tag; Who = "$Name (service tag $Tag)"; Facts = $Facts; Formed = ''; NewTags = @(); Release = $null }
    $stop = ''
    try {
        foreach ($rule in 'Get-GuardNewStop', 'Get-GuardJoinStop', 'Get-GuardOldStop') {
            $stop = "$(& $rule -Ask $ask)"
            if ($stop) { break }
        }
    }
    catch { $stop = "nobody knows whether $($ask.Who) is still needed: $(Get-GuardProblem -Problem $_)" }
    return @{ Stop = $stop; Released = [bool]$ask.Release }
}

# The same for the server that task 14.1 named, for a task of step 14: it throws when the server is refused, so that the task
# fails and the step ends. Returns what the guard says.
function Assert-ServerGuard {
    param($Ctx)
    $plan = $Ctx.Idrac.Plan
    $guard = Get-ServerGuard -Tag "$($plan.serviceTag)" -Name "$($plan.name)"
    if ($guard.Stop) { throw "$($guard.Stop). Nothing was changed" }
    return $guard
}

# Notes in the release of the server that task 14.1 named that its install has begun, or that it is cleared. A server without a release has
# nothing to note.
function Save-GuardState {
    param($Ctx, [string]$State)
    $plan = $Ctx.Idrac.Plan
    $lost = "The list of step 17 could not be told '$State' of $($plan.name): steps 13, 14 and 17 go on taking it for an old server that is only released"
    try { Set-GuardRelease -Tag "$($plan.serviceTag)" -State $State }
    catch { Write-Line 'WARN' "$lost (the reason: $(Get-GuardProblem -Problem $_))" }
}
