# The stand-in for task 7.2 of chapter 2 (who and where): Azure and the directory as lists, who is signed in, which
# account runs the wizard, and every call that was made. The tests of the task and the tests of its two people share it.
# Fictional names only. ASCII only.

# Sets the lists up afresh: three subscriptions (one disabled), two resource groups (one in another region), five
# accounts of the directory (one disabled, one that the directory guards as an administrator), three of the tenant
# (one disabled, one with a mail address of its own),
# and the units of the directory. The person at the console is the person who does the work, until
# Set-HVWhoAdministrator says otherwise. What the directory shows to that person: Lists holds, by the path of an object,
# its access list as one text (SDDL), $null for a list that the directory does not give; an object without one has the
# list of a new OU, which every account that signed in may read and list. Known: names that the domain knows and the
# directory does not show; Mute: the domain says of no name whether it knows it. MemberOf: the groups of an account.
function global:Set-HVWho {
    $subs = @(@{ Name = 'Production'; Id = '11111111-1111-1111-1111-111111111111'; State = 'Enabled' },
        @{ Name = 'Old one'; Id = '22222222-2222-2222-2222-222222222222'; State = 'Disabled' },
        @{ Name = 'Lab'; Id = '33333333-3333-3333-3333-333333333333'; State = 'Enabled' })
    $tenant = 'aaaaaaaa-0000-0000-0000-000000000001'
    $seen = @($subs | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Id = $_.Id; State = $_.State; TenantId = $tenant } })
    $groups = @([pscustomobject]@{ ResourceGroupName = 'rg-azl-old'; Location = 'eastus' },
        [pscustomobject]@{ ResourceGroupName = 'rg-west'; Location = 'westeurope' })
    $inTenant = @{ 'helper@partner.example' = @{ Id = 'bbbbbbbb-0000-0000-0000-000000000002'; Enabled = $true; Kind = 'Guest' }
        'gone@corp.example' = @{ Id = 'bbbbbbbb-0000-0000-0000-000000000003'; Enabled = $false; Kind = 'Member' }
        'admin@corp.example' = @{ Id = 'bbbbbbbb-0000-0000-0000-000000000001'; Enabled = $true; Kind = 'Member'; Mail = 'boss@corp.example' } }
    $global:HVWho = @{ Account = ''; SignsIn = 'consultant@partner.example'; Calls = [System.Collections.Generic.List[string]]::new()
        Subscriptions = $seen; Groups = $groups; Runs = 'CORP\consultant'; Tenant = $inTenant; TenantUnread = $false
        Users = @{ consultant = $true; helper = $true; gone = $false; admin = $true; guarded = $true }; Chosen = ''
        Lists = @{}; Known = @(); Mute = $false; MemberOf = @('S-1-5-21-1-2-3-513')
        Units = @('OU=Servers,DC=corp,DC=example', 'OU=Clusters,DC=corp,DC=example'); Tools = 'there'
        Below = @{ 'OU=Clusters,DC=corp,DC=example' = @('OU=East,OU=Clusters,DC=corp,DC=example', 'OU=West,OU=Clusters,DC=corp,DC=example') } }
}

# An administrator sits at the console: the account that runs the wizard, and the account that signs in to Azure.
function global:Set-HVWhoAdministrator {
    $global:HVWho.Runs = 'CORP\admin'
    $global:HVWho.SignsIn = 'admin@corp.example'
}

# The mocks of the task: the tools, the account that runs the wizard, the sign-in, the subscriptions and the groups.
function global:Install-HVWhoMocks {
    Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = $global:HVWho.Tools; Text = $global:HVWho.Tools } }) }
    Mock Get-ChapterTwoRunningAccount { "$($global:HVWho.Runs)" }
    Mock Get-ChapterTwoRunningSid { 'SID-' + ("$($global:HVWho.Runs)" -split '\\')[-1] }
    Mock Disable-AzContextAutosave { $global:HVWho.Calls.Add("Disable-AzContextAutosave $Scope") }
    Mock Update-AzConfig { $global:HVWho.Calls.Add("Update-AzConfig LoginExperienceV2=$LoginExperienceV2 $Scope") }
    Mock Connect-AzAccount {
        $global:HVWho.Calls.Add("Connect-AzAccount device=$UseDeviceAuthentication scope=$Scope tenant=$Tenant")
        $global:HVWho.Account = $global:HVWho.SignsIn
    }
    Mock Get-AzContext {
        if (-not $global:HVWho.Account) { return $null }
        return [pscustomobject]@{ Account = [pscustomobject]@{ Id = $global:HVWho.Account }; Subscription = [pscustomobject]@{ Id = $global:HVWho.Chosen } }
    }
    Mock Set-AzContext { $global:HVWho.Calls.Add("Set-AzContext $Subscription $Scope"); $global:HVWho.Chosen = $Subscription }
    Mock Get-AzSubscription { @($global:HVWho.Subscriptions | Where-Object { -not $SubscriptionId -or $_.Id -eq $SubscriptionId }) }
    Mock Get-AzResourceGroup {
        if ($Name) { return @($global:HVWho.Groups | Where-Object { $_.ResourceGroupName -eq $Name }) }
        return @($global:HVWho.Groups | Where-Object { -not $Location -or $_.Location -eq $Location })
    }
    Install-HVWhoDirectoryMocks
    Install-HVWhoTenantMocks
}

# What the directory shows and what the domain knows, for the reads that prove an empty answer: an object with its access
# list in memory (never a real one), and the names that the domain gives an identifier for.
function global:Install-HVWhoSeenMocks {
    Mock Get-ChapterTwoDirectoryObject {
        if ("$Path" -notlike '*DC=corp,DC=example') { throw "test guard: no test reads the access list of a real object ($Path)" }
        $list = '(A;;RPLCLORC;;;AU)'
        if ($global:HVWho.Lists.ContainsKey("$Path")) { $list = $global:HVWho.Lists["$Path"] }
        $object = New-HVDirectoryObject -Owner 'S-1-5-21-1-2-3-512' -List "$list" -Groups @($global:HVWho.MemberOf)
        if ($null -eq $list) { $object.ObjectSecurity = $null }
        return $object
    }
    Mock Get-ChapterTwoNameSid {
        $known = @('corp.example\krbtgt') + @($global:HVWho.Known | ForEach-Object { "corp.example\$_" })
        if (-not $global:HVWho.Mute -and $known -contains $Name) { return 'S-1-5-21-1-2-3-7777' }
        return ''
    }
}

# The directory: its accounts (each with the identifier that tells two names of one account apart), its domain, the
# place of this server, and the units below a place.
function global:Install-HVWhoDirectoryMocks {
    Install-HVWhoSeenMocks
    Mock Get-ADUser {
        $name = [regex]::Match("$Filter", "'([^']+)'").Groups[1].Value -replace '@.*$', ''
        if (-not $global:HVWho.Users.ContainsKey($name)) { return @() }
        $guarded = [int]($name -eq 'guarded')
        return @([pscustomobject]@{ SamAccountName = $name; Enabled = $global:HVWho.Users[$name]; SID = "SID-$name"; adminCount = $guarded })
    }
    Mock Get-ADDomain { [pscustomobject]@{ DistinguishedName = 'DC=corp,DC=example'; DNSRoot = 'corp.example' } }
    Mock Get-ADComputer { [pscustomobject]@{ DistinguishedName = 'CN=HV-NODE-01,OU=Hosts,OU=Servers,DC=corp,DC=example' } }
    Mock Get-ADOrganizationalUnit {
        $names = @($global:HVWho.Below["$SearchBase"])
        if ("$SearchBase" -eq 'DC=corp,DC=example') { $names = @($global:HVWho.Units) }
        return @($names | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ DistinguishedName = $_ } })
    }
    Mock Get-ADObject { if ("$Identity" -notlike '*DC=corp,DC=example') { throw 'no such object' }; [pscustomobject]@{ DistinguishedName = "$Identity" } }
}

# The accounts of the tenant: found by the sign-in name or the mail address that the filter names, or the account
# that signed in when that one is asked for.
function global:Install-HVWhoTenantMocks {
    Mock Get-AzADUser {
        if ($global:HVWho.TenantUnread) { throw 'Insufficient privileges' }
        $name = [regex]::Match("$Filter", "userPrincipalName eq '([^']+)' or mail eq '([^']+)'").Groups[2].Value
        if ($SignedIn) { $name = "$($global:HVWho.Account)" }
        $all = $global:HVWho.Tenant
        $key = @($all.Keys | Where-Object { $_ -eq $name -or "$($all[$_].Mail)" -eq $name })[0]
        if (-not $key) { return @() }
        return @([pscustomobject]@{ Id = $all[$key].Id; AccountEnabled = $all[$key].Enabled; UserType = $all[$key].Kind })
    }
}

# Task 7.2 as the step builds it, and its run alone with the typed answers: @{ Exit; Rows }.
function global:Invoke-HVWhoOnly {
    param([string[]]$Answers)
    Set-HVAnswers $Answers
    return (Invoke-ChapterTwoSteps -Steps @(New-ChapterTwoFlowStep -Data @((Get-ChapterTwoEntry -Key 7).Tasks)[1]))
}
