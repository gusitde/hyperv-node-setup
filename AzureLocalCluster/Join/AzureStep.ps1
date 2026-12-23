# Task 16.3 for real: what the new server needs in Azure before it joins. The registration (task 14.9) gave it an identity of its own in
# Azure. That identity gets the three roles on the resource group of the cluster that Microsoft's page on adding a node names, each one
# noted at once in the record of what was given. Then the task waits for the four extensions of Azure Local on that server and
# judges three lines (Join/AzureLines.ps1). It installs no extension and raises none. A line that is not OK keeps the join from being
# begun (task 16.6).

# The task, from its texts in the data file. Until it is prepared its question is a short one, for the list of the tasks.
function New-ChapterTwoRealStep16x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'azure'; Ask = 'Give the new server the roles that it lacks?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Place = $null; Roles = @() }; Again = $true }
    $step.Ready = { param($c, $s) Set-JoinAzurePlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-JoinAzureStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# The place of the cluster in Azure, with the joining server as its only server: the shared reads go by that list.
function Get-JoinAzurePlace {
    param($Join)
    $place = $Join.Place.Clone()
    $place.Servers = @($Join.Plan)
    return $place
}

# What the node that was read holds of the three roles, in words: the new server gets what a node that runs has.
function Get-JoinNodeRolesText {
    param($Join, $Place)
    try {
        $node = Get-FormMachine -Place $Place -Name $Join.On
        if (-not "$($node.Identity)") { return "Azure shows no identity of the node $($Join.On), so its roles are not compared." }
        $lacks = @(Get-FormRolesMissing -Place $Place -Principal "$($node.Identity)" -For 'server')
    }
    catch { return "The roles of the node $($Join.On) could not be read ($(Get-GuardProblem -Problem $_)), so they are not compared." }
    if ($lacks.Count -eq 0) { return "The node $($Join.On) holds all three." }
    return "The node $($Join.On) itself does not hold: $($lacks -join ', '). Microsoft's page names it for a new node all the same."
}

# Prepares the task: which of the three roles the identity of the server lacks now. With nothing to give it asks nothing. Returns why the
# task is left out, or ''.
function Set-JoinAzurePlan {
    param($Ctx, $Step)
    $leftOut = Get-JoinGate -Ctx $Ctx -Id '16.3' -Network
    if ($leftOut) { return $leftOut }
    $join = $Ctx.Join
    $name = "$($join.Plan.name)"
    if (-not "$($join.Machine.Identity)") { throw "Azure shows no identity of $name, and a role is given to that identity (task 14.9 registers it)" }
    $place = Get-JoinAzurePlace -Join $join
    $null = Open-FormAzure -Place $place
    $roles = @(Get-FormRolesMissing -Place $place -Principal "$($join.Machine.Identity)" -For 'server')
    $Step.Data.Place = $place
    $Step.Data.Roles = $roles
    $now = "Now: $name holds all three roles on $($place.Group)."
    if ($roles.Count -gt 0) { $now = "Now: $name lacks on $($place.Group): $($roles -join ', ')." }
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text "$now $(Get-JoinNodeRolesText -Join $join -Place $place)" -Width 88)
    $Step.Command = 'the machine and its extensions in Azure (reads only: no role is missing)'
    if ($roles.Count -eq 0) { $Step.Changes = ''; $Step.Marks = @(); return '' }
    $Step.Ask = "Give $($roles.Count) role(s) to $name on the resource group $($place.Group)?"
    $Step.Command = "New-AzRoleAssignment -RoleDefinitionName <each> ($($roles.Count)); its extensions in Azure (read)"
    return ''
}

# Gives the roles that the question named and that are still missing, and notes each one at once.
function Add-JoinRoles {
    param($Join, $Step, [string]$By)
    if (@($Step.Data.Roles).Count -eq 0) { return }
    $place = $Step.Data.Place
    $identity = "$($Join.Machine.Identity)"
    $to = "the identity of $($Join.Plan.name)"
    Assert-ChapterTwoGivenWritable
    $missing = @(Get-FormRolesMissing -Place $place -Principal $identity -For 'server')
    foreach ($role in @($Step.Data.Roles | Where-Object { $missing -contains $_ })) {
        if (-not (Add-FormRole -Place $place -Principal $identity -Role "$role")) { Write-Line 'INFO' "is there already: $role, for $to"; continue }
        Add-ChapterTwoGiven -What 'role' -Name "$role" -Where "resource group $($place.Group)" -To $to -Id $identity -By $By
        Write-Line 'OK' "given: $role, to $to"
    }
}

# The work of the task: the roles, the wait for the extensions, and the lines. A wait that ends without them is no end of the task: its line
# then says which one is missing.
function Invoke-JoinAzureStep {
    param($Ctx, $Step)
    $join = $Ctx.Join
    $place = $Step.Data.Place
    $join.Azure = @()
    $by = Open-FormAzure -Place $place
    Add-JoinRoles -Join $join -Step $Step -By $by
    try { Wait-FormExtensions -Place $place }
    catch { Write-ChapterTwoWrapped -Status 'WARN' -Text "$(Get-GuardProblem -Problem $_)" }
    $Step.Data.Lines = @(Get-JoinAzureLines -Join $join -Place $place)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    $join.Azure = $Step.Data.Lines
}
