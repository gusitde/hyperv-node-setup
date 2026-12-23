# The stand-in for what step 15 of chapter 2 reads and makes before the cluster is formed (tasks 15.1 and 15.2):
# Active Directory with the unit and the deployment account, Azure with the registered server, the vault, its
# secrets and the roles, and the new system that takes the password of its local administrator. No test reaches a
# real directory, a real cloud or a real server: the commands of Microsoft are replaced, and answer from the world
# below. Fictional names only. ASCII only.

# The world: nothing of the plan is in the directory yet and the person at the console may make units; the server
# AZN-01 is registered and connected in Azure, the vault is not there, no role is given; the window is signed in.
function global:Set-HVForm {
    $directory = @{ Unit = $false; Blocks = $false; Account = $null; Rights = 0; MayMake = $true; Password = ''; ToolFails = ''; Asked = 0; Behind = 0
        Computers = @(); Users = @(); Units = @(); Namesakes = @(); Calls = [System.Collections.Generic.List[string]]::new(); ToolFailsOnce = ''; ToolStops = ''
        Owner = 'S-1-5-21-1-2-3-500'; Rules = @(); Above = ''; Groups = @('S-1-5-32-544', 'S-1-5-21-1-2-3-513'); Unseen = 0 }
    $azure = @{ SignedIn = 'helper@partner.example'; SignIns = 0; Service = '99999999-0000-0000-0000-000000000009'
        Machines = @{ 'AZN-01' = @{ Status = 'Connected'; Identity = 'aaaaaaaa-0000-0000-0000-000000000001' } }
        Vault = @{ State = 'free'; Rbac = $true; Body = '' }; Roles = @{}; Secrets = @{}; Kinds = @{}; RoleLag = 0; Refuses = 0
        Calls = [System.Collections.Generic.List[string]]::new() }
    $global:HVForm = @{ Directory = $directory; Azure = $azure; Local = 'Local-Admin-Pass-1!'; LocalName = 'Administrator'; Users = @()
        Typed = [System.Collections.Generic.Queue[string]]::new(); Prompts = [System.Collections.Generic.List[string]]::new() }
}

# A server takes a sign-in as its local administrator, under the name that the account has now and with its password;
# each sign-in is noted. Every other one is refused as Windows refuses it.
function global:Assert-HVFormSignIn {
    param($Server)
    $global:HVForm.Users += "$($Server.Credential.UserName)@$($Server.Address)"
    $right = ("$($Server.Credential.UserName)" -like "*\$($global:HVForm.LocalName)")
    if (-not $right -or $Server.Credential.GetNetworkCredential().Password -cne "$($global:HVForm.Local)") { throw 'Access is denied.' }
}

# What the test types at the password questions, in order. An empty text is Enter alone.
function global:Set-HVFormTyped {
    param([string[]]$Texts)
    $global:HVForm.Typed.Clear()
    foreach ($text in @($Texts)) { $global:HVForm.Typed.Enqueue("$text") }
}

# The directory with the unit and the account in it, as Microsoft's tool leaves them.
function global:Set-HVFormDirectoryThere {
    param([string]$Password = 'Deploy-Account-Pw-9$', [string]$Place = 'CN=azl-new-deploy,OU=AZL-NEW,OU=Servers,DC=corp,DC=example')
    $d = $global:HVForm.Directory
    $d.Unit = $true; $d.Blocks = $true; $d.Rights = 4; $d.Password = $Password
    $d.Account = @{ Place = $Place; Enabled = $true; Sid = 'S-1-5-21-1-2-3-4444' }
}

# The three rights of the account on the unit (Get-PreparedMissingRights): all there when the world gives it rights.
function global:Install-HVFormRightsMock {
    Mock Get-PreparedMissingRights {
        if ([int]$global:HVForm.Directory.Rights -gt 0) { return @() }
        @('create and delete computer objects', 'read every property', 'full control of the BitLocker recovery information')
    }
}

# The entries of the place of the unit, as the directory gives them. Above: these entries in one text (SDDL).
function global:Get-HVFormAboveRules {
    $place = New-HVDirectoryObject -Owner 'S-1-5-21-1-2-3-512' -List "$($global:HVForm.Directory.Above)"
    return @($place.ObjectSecurity.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
}

# The place hands down to the units below it what Microsoft's tool needs in a new one: to make an account there, and to
# block the policies from above. It gives both to a group of the account that runs the wizard.
function global:Set-HVFormHanded {
    $group = 'S-1-5-21-1-2-3-2000'
    $d = $global:HVForm.Directory
    $d.Groups = @($d.Groups) + @($group)
    $d.Above = "(OA;CI;CC;bf967aba-0de6-11d0-a285-00aa003049e2;;$group)(OA;CI;WP;f30e3bbf-9ff0-11d1-b603-0000f80367c1;;$group)"
}

# Who may make what is missing: the answer of the world (MayMake); or, with -Real, the wizard's own reading of it, from
# the owner of the unit, its access list (Rules), the one of its place (Above) and the groups of the account that runs
# the wizard.
function global:Install-HVFormMayMocks {
    param([switch]$Real)
    Mock Get-ChapterTwoRunningGroups { @($global:HVForm.Directory.Groups) }
    Mock Get-ChapterTwoOwner { "$($global:HVForm.Directory.Owner)" }
    Mock Get-PreparedRules { if ("$Unit" -like 'OU=AZL-NEW,*') { @($global:HVForm.Directory.Rules) } else { Get-HVFormAboveRules } }
    if (-not $Real) { Mock Get-FormDirectoryLacks { if (-not $global:HVForm.Directory.MayMake) { "make the unit $($Plan.Unit)" } } }
}

# The account as the directory shows it. Unseen: how many reads after Microsoft's tool ran find it not shown yet, while the
# domain knows its name: such a read throws, as the wizard's own does (Directory/Seen.ps1).
function global:Install-HVFormAccountMock {
    Mock Get-FormDirectoryAccount {
        $d = $global:HVForm.Directory
        $late = "the domain corp.example knows the name $Name, but shows your account nothing of it"
        if ($d.Unseen -gt 0 -and $d.Calls.Count -gt 0) { $d.Unseen--; throw $late }
        return $d.Account
    }
}

# The mocks of the directory: the reads answer from the world, and Microsoft's tool makes the unit and the account.
# -RealMay: who may make what is missing is the wizard's own reading. -RealRights: so are the rights of the account, from
# the entries of the world (Rules).
function global:Install-HVFormDirectoryMocks {
    param([switch]$RealMay, [switch]$RealRights)
    Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } }) }
    Mock Test-ChapterTwoDirectoryPath { [bool]$global:HVForm.Directory.Unit }
    Mock Test-FormUnitBlocks { [bool]$global:HVForm.Directory.Blocks }
    Mock Get-ChapterTwoUnitComputers { @($global:HVForm.Directory.Computers) }
    Mock Get-ChapterTwoUnitUsers { @($global:HVForm.Directory.Users) }
    Mock Get-ChapterTwoUnitsBelow { @($global:HVForm.Directory.Units) }
    Mock Get-ChapterTwoUnitNamesakes { @($global:HVForm.Directory.Namesakes) }
    Install-HVFormAccountMock
    Mock Get-FormUnitRights { [int]$global:HVForm.Directory.Rights }
    if (-not $RealRights) { Install-HVFormRightsMock }
    Install-HVFormMayMocks -Real:$RealMay
    Mock Test-FormAccountSecret {
        $global:HVForm.Directory.Asked++
        if ($global:HVForm.Directory.Behind -gt 0) { $global:HVForm.Directory.Behind--; return $false }
        (ConvertFrom-GuestSecret -Secret $Secret) -ceq "$($global:HVForm.Directory.Password)"
    }
    Mock Start-Sleep { }
    Install-HVFormToolMock
    Install-HVFormTypedMock
}

# An object of the directory in memory, for the reads of the wizard to run on for real: its owner and its access list, as
# Windows writes them in one text (SDDL). $List: the entries, each in its brackets, in their order. $Groups: the groups
# of an account, by their identifiers; as in the directory they are there only once they were asked for by their name.
function global:New-HVDirectoryObject {
    param([string]$Owner, [string]$List, [string[]]$Groups = @())
    if (-not ('HVDirectoryObject' -as [type])) {
        Add-Type -TypeDefinition ('public class HVDirectoryOptions { public object SecurityMasks; } public class HVDirectoryObject { ' +
            'public HVDirectoryOptions Options = new HVDirectoryOptions(); public object ObjectSecurity; public object Groups; ' +
            'public System.Collections.Hashtable Properties = new System.Collections.Hashtable(); ' +
            'public void RefreshCache(string[] names) { foreach (string name in names) { if (name == "tokenGroups") { Properties[name] = Groups; } } } }')
    }
    $security = New-Object System.DirectoryServices.ActiveDirectorySecurity
    $security.SetSecurityDescriptorSddlForm("O:$($Owner)G:S-1-5-21-1-2-3-513D:AI$List")
    $object = New-Object HVDirectoryObject
    $object.ObjectSecurity = $security
    $object.Groups = @(foreach ($group in @($Groups | Where-Object { $_ })) {
            $sid = New-Object System.Security.Principal.SecurityIdentifier($group)
            $bytes = New-Object byte[] $sid.BinaryLength
            $sid.GetBinaryForm($bytes, 0)
            , $bytes
        })
    return $object
}

# Microsoft's tool for the directory: it makes the unit, and the account when it is not there, and gives the rights.
# ToolFails: what it says when it fails, each time. ToolFailsOnce: what its first run says after it made the unit
# (a domain controller that does not have the new unit yet); its second run completes it. ToolStops: what its first run
# says after it made the unit and the account, before it gave the account its rights.
function global:Install-HVFormToolMock {
    Mock New-HciAdObjectsPreCreation {
        $d = $global:HVForm.Directory
        $d.Calls.Add("make $AsHciOUName for $($AzureStackLCMUserCredential.UserName)")
        if ($d.ToolFails) { throw $d.ToolFails }
        # whoever makes the unit owns it, and it gets what its place hands down
        if (-not $d.Unit) { $d.Owner = 'SID-' + ("$($global:HVWho.Runs)" -split '\\')[-1]; $d.Rules = @($d.Rules) + @(Get-HVFormAboveRules) }
        if ($d.ToolFailsOnce -and $d.Calls.Count -eq 1) { $d.Unit = $true; $d.Blocks = $true; throw $d.ToolFailsOnce }
        $d.Unit = $true; $d.Blocks = $true; $d.Rights = 4 * [int](-not $d.ToolStops)
        # as Microsoft's tool does: an account that is in the unit already is kept, and its password is not changed
        if (-not $d.Account) {
            $d.Password = $AzureStackLCMUserCredential.GetNetworkCredential().Password
            $d.Account = @{ Place = "CN=$($AzureStackLCMUserCredential.UserName),$AsHciOUName"; Enabled = $true; Sid = 'S-1-5-21-1-2-3-4444' }
        }
        if ($d.ToolStops) { $said = $d.ToolStops; $d.ToolStops = ''; throw $said }
        # each line is written one after the other; the count of the console lines at each says what was shown before it
        $d.ShownAt = @($global:HVLines.Count)
        'The unit was made.'
        $d.ShownAt += $global:HVLines.Count
        'The account was made and has its rights on the unit.'
    }
}

# The password questions: each is noted, and answered with what the test typed, in order.
function global:Install-HVFormTypedMock {
    Mock Read-GuestSecret {
        $global:HVForm.Prompts.Add("$Prompt")
        if ($global:HVForm.Typed.Count -eq 0) { return $null }
        $text = $global:HVForm.Typed.Dequeue()
        if (-not $text) { return (New-Object System.Security.SecureString) }
        return (ConvertTo-SecureString -String $text -AsPlainText -Force)
    }
}

# What Azure answers to a read through its interface: the machine of a server, or the vault.
function global:Get-HVFormAzureJson {
    param([string]$Path)
    $a = $global:HVForm.Azure
    if ($Path -match '/machines/([^?/]+)\?') {
        $one = $a.Machines[$Matches[1]]
        $id = ($Path -split '\?')[0]
        return [pscustomobject]@{ id = $id; identity = [pscustomobject]@{ principalId = "$($one.Identity)" }
            properties = [pscustomobject]@{ status = "$($one.Status)" } }
    }
    if ($Path -match '/vaults/') {
        $properties = [pscustomobject]@{ enableRbacAuthorization = [bool]$a.Vault.Rbac; vaultUri = 'https://azl-new-kv.vault.azure.net/' }
        return [pscustomobject]@{ properties = $properties }
    }
    throw "test guard: a read that the stand-in does not know: $Path"
}

# The roles that hold for a principal, as Azure answers: the ones given, without the newest while Azure is behind.
function global:Get-HVFormHeld {
    param([string]$ObjectId)
    $a = $global:HVForm.Azure
    if ($a.RoleLag -gt 0) { $a.RoleLag--; return @() }
    return @(@($a.Roles[$ObjectId]) | Where-Object { $_ } | ForEach-Object { @{ Name = "$_" } })
}

# The mocks of Azure: the sign-in of the window, the reads, the new server, and the calls that change (below).
function global:Install-HVFormAzureMocks {
    Mock Test-ChapterTwoAzureWindow { [bool]"$($global:HVForm.Azure.SignedIn)" }
    Mock Get-ChapterTwoAzureAccount { "$($global:HVForm.Azure.SignedIn)" }
    Mock Connect-ChapterTwoAzure { $global:HVForm.Azure.SignIns++; $global:HVForm.Azure.SignedIn = 'helper@partner.example'; 'helper@partner.example' }
    Mock Test-ChapterTwoAzureThere { $Path -match '/machines/([^?/]+)\?' -and $global:HVForm.Azure.Machines.ContainsKey($Matches[1]) }
    Mock Get-ChapterTwoAzureJson { Get-HVFormAzureJson -Path $Path }
    Mock Get-ChapterTwoAzureNameState { "$($global:HVForm.Azure.Vault.State)" }
    Mock Get-ChapterTwoHeldRoles { Get-HVFormHeld -ObjectId $ObjectId }
    Mock Get-AzADServicePrincipal { [pscustomobject]@{ Id = "$($global:HVForm.Azure.Service)" } }
    Mock Start-Sleep { }
    Mock Invoke-ChapterTwoOnNewServer {
        Assert-HVFormSignIn -Server $Server
        @{ Name = 'AZN-01'; Tag = 'ABC1231'; Build = '10.0.26100'; Installed = '2026-12-17 12:00' }
    }
    Install-HVFormAzureChanges
}

# The calls that change Azure: the vault is made, a role is given, a secret is written. A secret is kept as the
# name and the password that it holds, for the tests to read.
function global:Install-HVFormAzureChanges {
    Mock Invoke-AzRestMethod {
        $a = $global:HVForm.Azure
        $a.Calls.Add("$Method vault")
        $a.Vault.Body = "$Payload"
        $no = '{"error":{"message":"The client has no permission to make a vault here."}}'
        if ($a.Vault.Refused) { return [pscustomobject]@{ StatusCode = 403; Content = $no } }
        $a.Vault.State = 'ours'
        [pscustomobject]@{ StatusCode = 201; Content = '{}' }
    } -ParameterFilter { $Method -eq 'PUT' }
    Mock New-AzRoleAssignment {
        $a = $global:HVForm.Azure
        if (@($a.Roles["$ObjectId"]) -contains "$RoleDefinitionName") { throw 'The role assignment already exists.' }
        $a.Calls.Add("role $RoleDefinitionName -> $ObjectId ($ObjectType) on $ResourceGroupName")
        $a.Roles["$ObjectId"] = @(@($a.Roles["$ObjectId"]) | Where-Object { $_ }) + @("$RoleDefinitionName")
        [pscustomobject]@{ RoleAssignmentId = "/assignments/$RoleDefinitionName" }
    }
    Install-HVFormSecretMocks
}

# The vault's secrets: a write keeps the name and the password that the secret holds, and a read gives them back.
function global:Install-HVFormSecretMocks {
    Mock Set-AzKeyVaultSecret {
        $a = $global:HVForm.Azure
        if ($a.Refuses -gt 0) { $a.Refuses--; throw 'Operation returned an invalid status code Forbidden: ForbiddenByRbac' }
        $coded = ConvertFrom-GuestSecret -Secret $SecretValue
        $a.Calls.Add("secret $Name in $VaultName")
        $a.Secrets[$Name] = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($coded))
        $a.Kinds[$Name] = "$ContentType"
    }
    Mock Get-AzKeyVaultSecret {
        $kept = "$($global:HVForm.Azure.Secrets[$Name])"
        if (-not $kept) { return $null }
        $coded = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($kept))
        [pscustomobject]@{ SecretValue = (ConvertTo-SecureString -String $coded -AsPlainText -Force) }
    }
}
