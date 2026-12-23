# The stand-in for task 18.3 of chapter 2: what Azure holds of the server that joins and of the node that was read: their identities, the
# roles that these hold, and their extensions. It stands on the world of task 18.2 (Extra.JoinServer.ps1), in which AZN-02 fits the
# cluster AZL-NEW in every line. No test reaches Azure: every request that could change something but the giving of a role is
# refused by the guard below. Fictional names only. ASCII only.

# The roles that a node of AZL-NEW holds, and the four extensions with their versions.
$global:HVNodeRoles = @('Azure Stack HCI Device Management Role', 'Key Vault Secrets User', 'Azure Stack HCI Connected InfraVMs')

# The list of what runs on real servers have shown, as a build for the lab has it; -Release: as a release has it, with the first task open.
function global:Set-HVLab {
    param([switch]$Release)
    $points = @(@{ Id = 'L-1'; Tasks = @('18.3'); Shown = ''; Run = ''; Text = 'that a server joins a cluster that runs' },
        @{ Id = 'L-2'; Tasks = @('18.3', '18.4'); Shown = ''; Run = ''; Text = 'how its extensions come' })
    $build = 'LAB BUILD'
    if ($Release) { $build = '' }
    $global:HVLab = @{ Build = $build; Points = $points }
}

# The world: AZN-02 holds none of the three roles, the node AZN-01 holds them; all four extensions are installed on both, of the same
# versions. Late: by its type, how many reads long an extension of AZN-02 is not listed. Fails: by a part (Roles, Extensions), the words
# with which its read fails. Given: every role that was given, with its identity. Refused: the role that Azure refuses to give.
function global:Set-HVJoinAzure {
    Set-HVFit
    Set-HVLab
    $versions = { [ordered]@{ LcmController = '30.2611.0.1243'; DeviceManagementExtension = '1.2611.2.3115'
            TelemetryAndDiagnostics = '2.0.58.0'; EdgeRemoteSupport = '1.1.61.0' } }
    $global:HVJoinAzure = @{ Identity = @{ 'AZN-01' = 'the-node'; 'AZN-02' = 'the-identity' }
        Roles = @{ 'the-node' = @($global:HVNodeRoles); 'the-identity' = @() }
        Extensions = @{ 'AZN-01' = (& $versions); 'AZN-02' = (& $versions) }; States = @{}; Late = @{}; Fails = @{}; Refused = ''; OnAsk = $null
        Given = [System.Collections.Generic.List[string]]::new(); Looks = 0; Slept = 0 }
}

# What Azure lists of the extensions of one machine.
function global:Get-HVJoinExtensions {
    param([string]$Name)
    $w = $global:HVJoinAzure
    if ($w.Fails.Extensions) { throw "$($w.Fails.Extensions)" }
    if ($Name -eq 'AZN-02') { $w.Looks++ }
    $list = @()
    foreach ($type in @($w.Extensions[$Name].Keys)) {
        if ($Name -eq 'AZN-02' -and $w.Looks -le [int]$w.Late[$type]) { continue }
        $state = 'Succeeded'
        if ($Name -eq 'AZN-02' -and $w.States[$type]) { $state = $w.States[$type] }
        $instance = [pscustomobject]@{ typeHandlerVersion = "$($w.Extensions[$Name][$type])" }
        $one = [pscustomobject]@{ type = $type; publisher = 'Example.Edge'; provisioningState = $state; instanceView = $instance }
        $list += [pscustomobject]@{ properties = $one }
    }
    return [pscustomobject]@{ value = $list }
}

# The mocks of that world, after those of task 18.2.
function global:Install-HVJoinAzureMocks {
    Install-HVFitMocks
    Mock Get-LabList { $global:HVLab }
    Mock Start-Sleep { $global:HVJoinAzure.Slept += [int]$Seconds }
    Mock Get-ChapterTwoAzureAccount { 'helper@partner.example' }
    Mock Get-ChapterTwoAzureJson {
        if ($Path -match '/machines/([^/?]+)/extensions\?') { return (Get-HVJoinExtensions -Name $Matches[1]) }
        if ($Path -notmatch '/machines/([^/?]+)\?') { throw "test guard: a read of Azure that the stand-in does not know: $Path" }
        $identity = [pscustomobject]@{ principalId = "$($global:HVJoinAzure.Identity[$Matches[1]])" }
        return [pscustomobject]@{ id = 'the-machine'; location = 'eastus'; properties = [pscustomobject]@{ status = 'Connected' }; identity = $identity }
    }
    Mock Get-ChapterTwoHeldRoles {
        $w = $global:HVJoinAzure
        if ($w.Fails["Roles $ObjectId"]) { throw "$($w.Fails["Roles $ObjectId"])" }
        return @($w.Roles[$ObjectId] | Where-Object { $_ } | ForEach-Object { @{ Name = "$_" } })
    }
    Mock Invoke-AzRestMethod { throw "test guard: the request $Method $Path would change Azure" }
    Mock New-AzRoleAssignment {
        $w = $global:HVJoinAzure
        if ("$RoleDefinitionName" -eq $w.Refused) { $w.Refused = ''; throw 'The client has no permission to give this role.' }
        $w.Given.Add("$RoleDefinitionName to $ObjectId on $ResourceGroupName")
        if (@($w.Roles["$ObjectId"]) -contains "$RoleDefinitionName") { throw 'The role assignment already exists.' }
        $w.Roles["$ObjectId"] = @($w.Roles["$ObjectId"]) + @("$RoleDefinitionName")
        return [pscustomobject]@{ RoleAssignmentId = 'the-assignment' }
    }
}
