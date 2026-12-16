# The stand-in for what entry 21 of chapter 2 changes in Azure (steps 21.4 and 21.5): a resource provider that is
# registered, a resource group that is made, a role that is given. Each change is made in the lists of the stand-in
# (Extra.Who.ps1, Extra.Subscription.ps1, Extra.Rights.ps1), so that the reads after it see it, and is noted in
# HVWho.Changes: a test counts there what was changed. Fictional names only. ASCII only.

# Sets the changes up afresh: nothing was changed; a provider is registered at once (RegistersAs); no role fails
# (RoleFails: the name of a role that Azure refuses, once); none is there already (RoleExists: the name of a role
# that Azure says it has); Azure's list of the roles is not behind (Lag: how many reads a new role does not show in).
function global:Set-HVGive {
    $global:HVWho.Changes = [System.Collections.Generic.List[string]]::new()
    $global:HVWho.RegistersAs = 'Registered'
    $global:HVWho.RoleFails = ''
    $global:HVWho.RoleExists = ''
    $global:HVWho.Lag = 0
    $global:HVWho.Late = @()
}

# One read of Azure's list of the roles: while the list is behind, the roles that were just given do not show in it.
function global:Step-HVHeldLag {
    if (-not $global:HVWho.Late) { return }
    if ([int]$global:HVWho.Lag -gt 0) { $global:HVWho.Lag--; return }
    $global:HVWho.Held += @($global:HVWho.Late)
    $global:HVWho.Late = @()
}

# A role that the stand-in gives: at once, or late when Azure's list is behind. Returns what Azure answers.
function global:Add-HVGivenRole {
    param([string]$Role, [string]$Group)
    $at = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/$Group"
    $held = @{ Role = $Role; At = $at; Type = 'User' }
    if ([int]$global:HVWho.Lag -gt 0) { $global:HVWho.Late += $held } else { $global:HVWho.Held += $held }
    return [pscustomobject]@{ RoleAssignmentId = "$at/providers/Microsoft.Authorization/roleAssignments/id-$($Role -replace '\s', '')" }
}

# The mocks of the three commands that change Azure.
function global:Install-HVGiveMocks {
    Mock Register-AzResourceProvider {
        $global:HVWho.Changes.Add("register $ProviderNamespace")
        $global:HVWho.Providers[$ProviderNamespace] = $global:HVWho.RegistersAs
    }
    Mock New-AzResourceGroup {
        $global:HVWho.Changes.Add("group $Name $Location")
        $global:HVWho.Groups += [pscustomobject]@{ ResourceGroupName = $Name; Location = $Location }
        return [pscustomobject]@{ ResourceGroupName = $Name; ResourceId = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/$Name" }
    }
    Mock New-AzRoleAssignment {
        if ("$RoleDefinitionName" -eq "$($global:HVWho.RoleFails)") { $global:HVWho.RoleFails = ''; throw 'The client is not allowed to do this' }
        if ("$RoleDefinitionName" -eq "$($global:HVWho.RoleExists)") {
            $null = Add-HVGivenRole -Role $RoleDefinitionName -Group $ResourceGroupName
            throw 'The role assignment already exists.'
        }
        $global:HVWho.Changes.Add("role $RoleDefinitionName to $ObjectId ($ObjectType) on $ResourceGroupName")
        return (Add-HVGivenRole -Role $RoleDefinitionName -Group $ResourceGroupName)
    }
}

# The stand-in for the access lists of Active Directory (step 21.6). HVWho.Acl holds, by the path of an object, the
# entries that allow something to an account. Sets them up afresh: no entry; the lists can be read; the directory
# takes a new entry (AllowFails: the reason it gives when it refuses) and takes it for its object only (AllowDown:
# the entry comes out handed down to the objects below); the directory is not behind (AclLag: how many reads a new
# entry does not show in).
function global:Set-HVDirectoryRights {
    $global:HVWho.Acl = @{}
    $global:HVWho.AclUnread = $false
    $global:HVWho.AllowFails = ''
    $global:HVWho.AllowDown = $false
    $global:HVWho.AclLag = 0
    $global:HVWho.AclLate = @()
}

# Adds an entry to the access list of an object: at once, or late when the directory is behind.
function global:Add-HVDirectoryAllow {
    param([string]$Path, [string]$Sid, [string]$Rights, [string]$Class = '', [bool]$Down = $false, [bool]$Inherited = $false)
    $entry = @{ Path = $Path; Sid = $Sid; Rights = $Rights; Class = $Class; Down = $Down; Inherited = $Inherited }
    if ([int]$global:HVWho.AclLag -gt 0) { $global:HVWho.AclLate += $entry; return }
    $global:HVWho.Acl[$Path] = @($global:HVWho.Acl[$Path]) + @($entry)
}

# One read of an access list: while the directory is behind, the entries that were just given do not show in it.
function global:Step-HVAclLag {
    if (-not $global:HVWho.AclLate) { return }
    if ([int]$global:HVWho.AclLag -gt 0) { $global:HVWho.AclLag--; return }
    $late = @($global:HVWho.AclLate)
    $global:HVWho.AclLate = @()
    foreach ($entry in $late) { Add-HVDirectoryAllow @entry }
}

# The mocks of the three functions that touch the directory for step 21.6: the name of an account, the read of an
# access list, and the one function that adds an entry to an access list: the stand-in makes that entry.
function global:Install-HVDirectoryRightsMocks {
    Mock Get-ChapterTwoAccountName { 'CORP\' + ("$Sid" -replace '\ASID-', '') }
    Mock Get-ChapterTwoDirectoryAllows {
        if ($global:HVWho.AclUnread) { throw 'The server is not operational' }
        Step-HVAclLag
        $mine = @(@($global:HVWho.Acl[$Path]) | Where-Object { $_ -and $_.Sid -eq $Sid })
        return @($mine | ForEach-Object { @{ Rights = $_.Rights; Class = $_.Class; Inherited = [bool]$_.Inherited; Down = [bool]$_.Down } })
    }
    Mock Add-ChapterTwoDirectoryAllow {
        if ("$($global:HVWho.AllowFails)") { throw "$($global:HVWho.AllowFails)" }
        $global:HVWho.Changes.Add("allow $Sid $Right $Class on $Path, this object only")
        Add-HVDirectoryAllow -Path $Path -Sid $Sid -Rights $Right -Class $Class -Down ([bool]$global:HVWho.AllowDown)
    }
}

# Sets everything up afresh in the middle of a test, for its next case: the lists, the changes, and no file of the
# case before (the parameters file and the record of the rights).
function global:Reset-HVGive {
    Set-HVWho
    Set-HVWhoAdministrator
    Set-HVSubscription
    Set-HVRights
    Set-HVGive
    Set-HVDirectoryRights
    $global:HVCalls.Clear()
    foreach ($name in 'HyperV-Node.newcluster.json', 'HyperV-Node.rights-given.json') { [System.IO.File]::Delete((Join-Path (Get-HVFolder) $name)) }
}

# Steps of entry 21 as the entry builds them, by their ids, run one after the other with the typed answers:
# @{ Exit; Rows }. Step 21.1 is the first: the steps that give work with what it read.
function global:Invoke-HVGrantRun {
    param([string[]]$Answers, [string[]]$Ids = @('21.1', '21.4', '21.5'))
    Set-HVAnswers $Answers
    $data = @((Get-ChapterTwoEntry -Key 21).Steps | Where-Object { $Ids -contains "$($_.Id)" })
    return (Invoke-ChapterTwoSteps -Steps @($data | ForEach-Object { New-ChapterTwoFlowStep -Data $_ }))
}

# Steps of one entry of chapter 2 as the entry builds them, by their ids, run one after the other with the typed
# answers: @{ Exit; Rows }.
function global:Invoke-HVEntryRun {
    param([int]$Key, [string[]]$Ids, [string[]]$Answers = @())
    Set-HVAnswers $Answers
    $data = @((Get-ChapterTwoEntry -Key $Key).Steps | Where-Object { $Ids -contains "$($_.Id)" })
    return (Invoke-ChapterTwoSteps -Steps @($data | ForEach-Object { New-ChapterTwoFlowStep -Data $_ }))
}

# The record of the rights as the steps left it: its rows, or none when there is no record.
function global:Get-HVGiven {
    $path = Join-Path (Get-HVFolder) 'HyperV-Node.rights-given.json'
    if (-not [System.IO.File]::Exists($path)) { return @() }
    return @(([System.IO.File]::ReadAllText($path) | ConvertFrom-Json).given)
}
