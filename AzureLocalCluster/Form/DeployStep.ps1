# Task 15.4 for real: Azure forms the cluster. The task sends the settings that Azure validated, as Azure holds
# them, in deploy mode: not one value is typed or built again between the validation and the deployment. What
# Azure added to the settings on its own is left out: it is not part of what a deployment is asked with. Azure
# then works alone for two to three hours: it joins a server that is not in the domain yet, makes the pool on the data drives
# and the volumes of the system, forms the cluster and brings up its services in Azure. The task shows each part
# as Azure reports it. A window that is closed does not stop Azure: the task finds the deployment again and goes
# on watching. A deployment that stopped at a part goes on from that part when the same settings are sent again.
# From the first part on the data drives of the server belong to the new cluster: the question is answered with
# the name of the cluster, and only for the plan that this window has shown.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep15x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'azure'; Ask = 'Form the cluster now?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Place = $null; End = $null; Kind = ''; Asked = ''; Shown = ''; Failed = 0 } }
    $step.Ready = { param($c, $s) Set-FormDeployPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-FormDeployStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FormDeployStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Where the deployment stands, from what Azure holds: none (no plan has passed the validation), start (a plan has
# passed and waits), running (Azure deploys), again (a deployment stopped before its end), formed (it succeeded).
function Get-FormDeployKind {
    param($Now)
    if ($Now.Mode -eq 'Deploy' -and $Now.State -eq 'Succeeded') { return 'formed' }
    if ($Now.Mode -eq 'Deploy' -and (Test-FormEndState -State $Now.State)) { return 'again' }
    if ($Now.Mode -eq 'Deploy') { return 'running' }
    if ($Now.Mode -eq 'Validate' -and $Now.State -eq 'Succeeded') { return 'start' }
    return 'none'
}

# Why a task that prepares the deployment (15.1, 15.2) is left out, or '': Azure works on the deployment, or has formed
# the cluster. What it needs was made and proven before. A secret that is written anew while Azure reads it could stop
# it, and nobody types a password for nothing. A deployment that stopped does not leave the task out: a password can be
# what stopped it. A window that is not signed in to Azure says nothing. $Late: the task has begun, and asks once more before
# it writes the secrets.
function Get-FormTakenLeftOut {
    param($Place, [switch]$Late)
    if (-not $Place.Group -or -not $Place.Cluster) { return '' }
    if (-not (Test-ChapterTwoAzureWindow -Subscription "$($Place.Subscription)")) { return '' }
    $now = Get-FormSettings -Place $Place
    $kind = Get-FormDeployKind -Now $now
    $no = $(if ($Late) { 'no secret is written any more' } else { 'nothing is made or written' })
    if ($kind -eq 'running') { return "Azure forms $($Place.Cluster) now (it says $($now.State)): what that needs is there, $no" }
    if ($kind -eq 'formed') { return "Azure has formed $($Place.Cluster) already: what that needed is there, $no" }
    return ''
}

# Why the plan that Azure holds is not the one of the parameters file, or '': the servers of the start are others, or their
# witness is. A plan of one server that was validated before the file got a second one would form a cluster of one. A
# deployment that stopped goes on with the plan that it began with, so the same holds for it.
function Get-FormHeldDoubt {
    param($Place, $Now)
    $data = @($Now.Properties.deploymentConfiguration.scaleUnits)[0].deploymentData
    $held = @($data.physicalNodes | ForEach-Object { "$($_.name) ($($_.ipv4Address))" } | Sort-Object) -join ', '
    $want = @($Place.Servers | ForEach-Object { "$($_.name) ($($_.address))" } | Sort-Object) -join ', '
    if ("$($data.cluster.cloudAccountName)") { $held += " and the witness $($data.cluster.cloudAccountName)" }
    if ("$($Place.Witness)") { $want += " and the witness $($Place.Witness)" }
    if ($held -eq $want) { return '' }
    $but = "$held, and the parameters start the cluster with $want"
    if ($Now.Mode -ne 'Deploy') { return "Azure has validated a plan for $($but): task 15.3 validates that one" }
    return "Azure began the deployment with $($but): it goes on only with what it began with, and task 9.2 names that again"
}

# What Azure holds as the validated plan, in words: the cluster, its servers, its addresses and its ports, and for two
# servers their witness and the networks of their storage.
function Get-FormHeldLines {
    param($Place, $Now)
    $data = @($Now.Properties.deploymentConfiguration.scaleUnits)[0].deploymentData
    $servers = @($data.physicalNodes | ForEach-Object { "$($_.name) ($($_.ipv4Address))" }) -join ', '
    $pool = @(@($data.infrastructureNetwork)[0].ipPools)[0]
    $ports = @($data.hostNetwork.intents | ForEach-Object { "$(@($_.trafficType) -join ' and ') on $(@($_.adapter) -join ', ')" }) -join '; '
    $texts = @("the cluster $($data.cluster.name) from $servers, in the domain $($data.domainFqdn)")
    $texts += "its services on $($pool.startingAddress) to $($pool.endingAddress); $ports"
    $lanes = @($data.hostNetwork.storageNetworks | Where-Object { $_ } | ForEach-Object { "$($_.networkAdapterName) on VLAN $($_.vlanId)" }) -join ', '
    if ("$($data.cluster.cloudAccountName)") { $texts += "its witness: the storage account $($data.cluster.cloudAccountName); storage: $lanes" }
    $lines = @("What Azure holds and has validated for $($Place.Cluster), and deploys:")
    foreach ($text in $texts) {
        $parts = @(Split-ChapterTwoText -Text $text -Width 88)
        $lines += "- $($parts[0])"
        $lines += @($parts | Select-Object -Skip 1 | ForEach-Object { "  $_" })
    }
    return $lines
}

# The question of the task for where the deployment stands. A deployment that only is watched changes nothing
# more: its question is a plain yes. So is the one of a window that has not signed in to Azure and shows no plan yet
# ('sign in'). Every other one is answered with the name of the cluster.
function Set-FormDeployAsk {
    param($Step, $Place, [string]$Kind, $Now)
    $Step.Word = "$($Place.Cluster)"
    $Step.Hint = "the name of the cluster ($($Place.Cluster))"
    $its = $(if (@($Place.Servers).Count -gt 1) { 'Its servers and their data drives' } else { 'Its server and its data drives' })
    $Step.Ask = "Form the cluster $($Place.Cluster) now? $its then belong to it."
    if ($Kind -eq 'again') { $Step.Ask = "The deployment of $($Place.Cluster) stopped (Azure says $($Now.State)). Let Azure go on from there?" }
    if ($Kind -notin 'running', 'sign in') { return }
    $Step.Word = ''
    $Step.Hint = ''
    $Step.Ask = "Sign in to Azure and read the plan of $($Place.Cluster)? Nothing is sent before you have seen it."
    if ($Kind -eq 'running') { $Step.Ask = "A deployment of $($Place.Cluster) runs in Azure (it says $($Now.State)). Watch it here?" }
}

# Prepares the task before its head is shown. Returns why it is left out, or ''. A window that is signed in to
# Azure reads where the deployment stands, and shows the plan; one that is not asks for the sign-in alone, and the task
# reads and shows the plan after it. Which question was asked, and which plan was shown, is kept: a yes to watching or to
# the sign-in is never taken for the typed name, and the typed name counts for the plan that was shown.
function Set-FormDeployPlan {
    param($Ctx, $Step)
    Assert-FormUnitAnswers
    $place = Get-FormPlace
    $leftOut = Get-FormBasicsLeftOut -Place $place -Need 'Az.Accounts', 'Az.Resources'
    if ($leftOut) { return $leftOut }
    $Step.Data.Place = $place
    Set-FormDeployAsk -Step $Step -Place $place -Kind 'sign in' -Now $null
    if (-not (Test-ChapterTwoAzureWindow -Subscription "$($place.Subscription)")) {
        $Step.What = @($Step.What) + @('This window is not signed in to Azure yet. After your yes it signs in and shows the plan that',
            'Azure holds. That plan is sent only when you then type the name of the cluster.')
        return ''
    }
    $now = Get-FormSettings -Place $place
    $kind = Get-FormDeployKind -Now $now
    $said = 'it holds no plan'
    if ($now.There) { $said = "it says $($now.State) in $($now.Mode) mode" }
    if ($kind -eq 'none') { return "Azure has not validated a plan for $($place.Cluster) ($said): task 15.3 does" }
    if ($kind -eq 'formed') { return "Azure reports the deployment of $($place.Cluster) as Succeeded already: the cluster is formed" }
    $doubt = $(if ($kind -in 'start', 'again') { Get-FormHeldDoubt -Place $place -Now $now } else { '' })
    if ($doubt) { return $doubt }
    Set-FormDeployAsk -Step $Step -Place $place -Kind $kind -Now $now
    $Step.Data.Asked = $kind
    $Step.Data.Shown = "$($now.Mark)"
    $Step.What = @($Step.What) + @(Get-FormHeldLines -Place $place -Now $now)
    return ''
}

# Throws unless the plan that would be sent is the one that the person saw before the name of the cluster was typed. A window
# that was signed in to Azure has shown it with the question of the task: Azure must hold that one still, because another
# window can validate a plan with other addresses or VLANs while the question is open. A window that has signed in only now
# shows the plan here, and asks for the name here.
function Assert-FormPlanShown {
    param($Step, $Place, [string]$Kind, $Now)
    if ($Step.Data.Shown -and $Now.Mark -cne $Step.Data.Shown) { throw (Get-FormOtherText -Place $Place -Now $Now) }
    if ($Step.Data.Shown) { return }
    $status = 'INFO'
    foreach ($line in @(Get-FormHeldLines -Place $Place -Now $Now)) { Write-Line $status $line; $status = '' }
    Set-FormDeployAsk -Step $Step -Place $Place -Kind $Kind -Now $Now
    if (Read-TypedWord -Question $Step.Ask -Hint $Step.Hint -Word $Step.Word) { return }
    throw "the name $($Place.Cluster) was not typed after its plan was shown. Nothing was sent"
}

# Sends the settings that Azure holds, with their values unchanged, in deploy mode (Form/Settings.ps1). The extensions of
# two servers are brought to one version first, as before the validation (Form/Alike.ps1): Azure may have raised one of
# them since, and a plan that Azure holds for the deployment cannot go back to task 15.3. Then the VLAN that the validation
# left on the ports for storage is taken away (Form/PortsTag.ps1). $GoesOn: the deployment stopped before, and goes on.
# Returns the operation that Azure names.
function Send-FormDeployment {
    param($Ctx, $Place, $Now, [bool]$GoesOn)
    Sync-FormExtensions -Place $Place -Was $Now
    $lanes = @(@($Now.Properties.deploymentConfiguration.scaleUnits)[0].deploymentData.hostNetwork.storageNetworks | Where-Object { $_ })
    Clear-FormPortsTag -Ctx $Ctx -Place $Place -Was $Now -Names @($lanes | ForEach-Object { "$($_.networkAdapterName)" }) -GoesOn $GoesOn
    $body = New-FormDeployBody -Held $Now.Properties
    $operation = Send-FormSettings -Place $Place -Was $Now -Body $body -Mode 'Deploy'
    Write-Line 'OK' "Azure took the plan of $($Place.Cluster) for the deployment. It works alone from here, two to three hours."
    Write-Line 'INFO' 'This window may stay open or be closed: Azure goes on, and this task finds the deployment again.'
    return $operation
}

# The work of the task: the sign-in, where the deployment stands, then the plan is sent or a deployment that runs
# is watched. Without a plan that passed the validation nothing is sent. A deployment that stopped while the
# question to watch it was open is not sent again: that question was a plain yes, and a deployment is sent on
# the typed name of the cluster alone, for the plan that was shown. What failed is shown in Azure's words.
function Invoke-FormDeployStep {
    param($Ctx, $Step)
    $place = $Step.Data.Place
    $null = Open-FormAzure -Place $place
    $now = Get-FormSettings -Place $place
    $kind = Get-FormDeployKind -Now $now
    $Step.Data.Kind = $kind
    if ($kind -eq 'none') { throw "Azure has not validated a plan for $($place.Cluster): task 15.3 does. Nothing was sent" }
    if ($kind -eq 'formed') { return }
    $doubt = $(if ($kind -in 'start', 'again') { Get-FormHeldDoubt -Place $place -Now $now } else { '' })
    if ($doubt) { throw "$($doubt). Nothing was sent" }
    $stopped = "the deployment of $($place.Cluster) stopped while the question was open (Azure says $($now.State))"
    if ($kind -ne 'running' -and $Step.Data.Asked -eq 'running') { throw "$($stopped): choose step 15 again and answer with its name. Nothing was sent" }
    if ($kind -ne 'running') { Assert-FormPlanShown -Step $Step -Place $place -Kind $kind -Now $now }
    $operation = ''
    $runs = "The deployment of $($place.Cluster) runs in Azure already (it says $($now.State)): nothing is sent, the task watches it."
    if ($kind -eq 'running') { Write-Line 'INFO' $runs }
    else { $operation = Send-FormDeployment -Ctx $Ctx -Place $place -Now $now -GoesOn ($kind -eq 'again') }
    $watch = @{ Mode = 'Deploy'; Operation = $operation; Minutes = [int]$script:FormWatch.Deploy; Found = ($kind -eq 'running') }
    $Step.Data.End = Wait-FormRun -Place $place @watch
    if ($Step.Data.End.Ended -and $Step.Data.End.State -ne 'Succeeded') { $Step.Data.Failed = Write-FormFailed -Now $Step.Data.End }
}

# Reads the task back from Azure: the settings stand in deploy mode and Azure reports the deployment as
# Succeeded. A deployment that still runs is not taken for one that ended.
function Test-FormDeployStep {
    param($Ctx, $Step)
    $place = $Step.Data.Place
    $formed = "Azure reports the deployment of $($place.Cluster) as Succeeded"
    if ($Step.Data.Kind -eq 'formed') { return (New-StepCheck -Ok $true -Good "$formed (it was formed before this run)") }
    $end = $Step.Data.End
    $late = "the deployment of $($place.Cluster) still runs in Azure after $($end.Minutes) minutes here (it says $($end.State))"
    $late = "$($late): choose step 15 again, this task goes on watching"
    if (-not $end.Ended) { return (New-StepCheck -Ok $false -Bad $late) }
    $now = Get-FormSettingsEnded -Place $place -Mode 'Deploy'
    $state = "$($now.State)"
    if ($end.State -ne 'Succeeded') { $state = "$($end.State)" }
    $bad = "Azure's deployment ended as $($state): $($Step.Data.Failed) part(s) failed, Azure's own words are above. Mend the cause and choose this step"
    $bad = "$bad again: Azure goes on from the part that failed"
    if ($state -ne 'Succeeded' -or $now.Mode -ne 'Deploy') { return (New-StepCheck -Ok $false -Bad $bad) }
    return (New-StepCheck -Ok $true -Good "$formed, after $($end.Minutes) minutes in this window")
}
