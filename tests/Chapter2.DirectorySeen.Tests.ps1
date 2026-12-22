# What an empty answer of Active Directory is worth (S-DSEE-1 to S-DSEE-7, S-WHO-17), after the third review of release
# 2.6.0. The directory leaves out, without a word, what an account may not see: "there is none" and "there is none that
# you may see" read the same. A read whose empty answer counts as "there is none" first proves that it would have seen
# one, by the right to list the place or by asking the domain whether it knows the name; else its line reads NOT
# CHECKED, and nothing is made on it. No test reaches a real directory: the objects and their access lists are made in
# memory (Helpers/Extra.Who.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Domain = 'DC=corp,DC=example'
    $script:Place = "OU=Servers,$script:Domain"
    $script:Unit = "OU=AZL-NEW,$script:Place"
    # The access list of a new OU, and the same without the right to list what lies in it.
    $script:Open = '(A;;RPLCLORC;;;AU)'
    $script:Shut = '(A;;RPLORC;;;AU)'
    function script:Get-SeenRefusal {
        param([string]$Place)
        return "your account may not list what lies in $($Place): what is there does not show; an administrator of the domain sees it"
    }
    # The paths that the directory shows, by the filter that asks for one.
    function script:Install-SeenPaths {
        Mock Get-ADObject {
            $path = [regex]::Match("$Filter", "\ADistinguishedName -eq '(.+)'\z").Groups[1].Value
            if ($script:Shown -contains $path) { [pscustomobject]@{ DistinguishedName = $path } }
        }
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVPlan, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'What an empty answer of Active Directory is worth' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
    }

    # Given the access list of a place as the directory writes it, and a person who is an administrator of this server and
    # in one group of the domain; When the wizard asks whether they may list the place; Then they may by an entry that
    # holds for the place itself and names them, that group, every account that signed in or everyone, read in the order of
    # the directory; they may not without one, by one for the objects below alone, by one for the administrators of the
    # domain's own computers, or when an entry on the place denies it; and an access list that the directory does not give
    # is said as such; So that an empty answer counts only where a full one would have shown; As measured by what is said
    # for each access list.
    It 'S-DSEE-1: who may list a place is read from its access list, in the order of the directory' {
        Mock Get-ChapterTwoRunningSid { 'S-1-5-21-1-2-3-1105' }
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-544', 'S-1-5-21-1-2-3-2000') }
        $cases = @(@{ Why = 'a new OU'; List = $script:Open; May = $true }
            @{ Why = 'no right to list it'; List = $script:Shut }
            @{ Why = 'the person'; List = '(A;;LC;;;S-1-5-21-1-2-3-1105)'; May = $true }
            @{ Why = 'their group, for all that lies below too'; List = '(A;CI;LC;;;S-1-5-21-1-2-3-2000)'; May = $true }
            @{ Why = 'another group'; List = '(A;CI;LC;;;S-1-5-21-1-2-3-3000)' }
            @{ Why = 'the objects below alone'; List = '(A;CIIO;LC;;;AU)' }
            @{ Why = 'the group Administrators alone'; List = '(A;CI;RPWPCRCCDCLCLORCWOWDSDDTSW;;;BA)' }
            @{ Why = 'denied to everyone on the place'; List = "(D;;LC;;;WD)$script:Open" }
            @{ Why = 'denied for the objects below alone'; List = "(D;CIIO;LC;;;WD)$script:Open"; May = $true }
            @{ Why = 'denied from above, and given on the place'; List = "$script:Open(D;CIID;LC;;;WD)"; May = $true }
            @{ Why = 'denied and given from above'; List = '(D;CIID;LC;;;WD)(A;CIID;LC;;;AU)' })
        foreach ($case in $cases) {
            $global:HVWho.Lists[$script:Place] = $case.List
            $said = ''
            try { Assert-ChapterTwoMayList -Place $script:Place } catch { $said = "$($_.Exception.Message)" }
            $wanted = Get-SeenRefusal -Place $script:Place
            if ($case.May) { $wanted = '' }
            $said | Should -Be $wanted -Because $case.Why
        }
        $global:HVWho.Lists[$script:Place] = $null
        { Assert-ChapterTwoMayList -Place $script:Place } | Should -Throw "your account may not read the access list of $script:Place"
    }

    # Given a place in which nothing shows, and one in which something does; When the OUs, the computers or the accounts
    # in it are read; Then none is an answer for a person who may list the place, and a failure for one who may not; what
    # shows is returned as it is; and the list that the person chooses from (task 7.2) never fails for it; So that an OU
    # that nobody can look into is never read as an empty one; As measured by what each read returns or throws.
    It 'S-DSEE-2: no OU, no computer and no account in a place is an answer only for a person who may list it' {
        $script:Shows = $false
        Mock Get-ADOrganizationalUnit { if ($script:Shows) { [pscustomobject]@{ DistinguishedName = "OU=Child,$SearchBase" } } }
        Mock Get-ADComputer { if ($script:Shows) { [pscustomobject]@{ Name = 'HOST-01' } } }
        Mock Get-ADUser { if ($script:Shows) { [pscustomobject]@{ SamAccountName = 'lcm-deploy' } } }
        $reads = [ordered]@{ "OU=Child,$script:Place" = { Get-ChapterTwoUnitsBelow -Place $script:Place }
            'HOST-01' = { Get-ChapterTwoUnitComputers -Unit $script:Place }; 'lcm-deploy' = { Get-ChapterTwoUnitUsers -Unit $script:Place } }
        foreach ($there in $reads.Keys) {
            $script:Shows = $false
            $global:HVWho.Lists[$script:Place] = $script:Open
            @(& $reads[$there]).Count | Should -Be 0 -Because "nothing lies there ($there)"
            $global:HVWho.Lists[$script:Place] = $script:Shut
            { & $reads[$there] } | Should -Throw (Get-SeenRefusal -Place $script:Place) -Because "the place cannot be looked into ($there)"
            $script:Shows = $true
            @(& $reads[$there]) | Should -Be @($there)
        }
        $script:Shows = $false
        @(Get-ChapterTwoUnitsSeen -Place $script:Place).Count | Should -Be 0
        $global:HVWho.Lists[$script:Domain] = $script:Shut
        @(Get-ChapterTwoUnitPlaces).Count | Should -Be 0 -Because 'the list is empty then, and the path is typed'
    }

    # Given a path that the directory does not show; When the wizard asks whether something is there; Then it says no when
    # the person may list the place above it, or when that place is not there either; and it fails when the place above is
    # there and may not be listed, at whatever height; So that an OU that is hidden is never taken for one that is free to
    # be made; As measured by the answers.
    It 'S-DSEE-3: nothing at a path is an answer only when the place above it may be listed, or is not there either' {
        Install-SeenPaths
        $script:Shown = @($script:Domain, $script:Place, $script:Unit)
        Test-ChapterTwoDirectoryPath -Path $script:Unit | Should -BeTrue
        $script:Shown = @($script:Domain, $script:Place)
        Test-ChapterTwoDirectoryPath -Path $script:Unit | Should -BeFalse
        $global:HVWho.Lists[$script:Place] = $script:Shut
        { Test-ChapterTwoDirectoryPath -Path $script:Unit } | Should -Throw (Get-SeenRefusal -Place $script:Place)
        # the place itself is not there: nothing can lie in it
        $script:Shown = @($script:Domain)
        Test-ChapterTwoDirectoryPath -Path $script:Unit | Should -BeFalse
        $global:HVWho.Lists[$script:Domain] = $script:Shut
        { Test-ChapterTwoDirectoryPath -Path $script:Unit } | Should -Throw (Get-SeenRefusal -Place $script:Domain)
        $script:Shown = @()
        Test-ChapterTwoDirectoryPath -Path 'OU=Servers,DC=other,DC=example' | Should -BeFalse
    }

    # Given a directory that shows no computer account, no account and no OU of the new cluster; When task 9.3 runs; Then
    # the names and the OU read free while the domain does not know the names and the place may be listed; a name that the
    # domain knows all the same, and an OU whose place may not be listed, read NOT CHECKED with the reason; and with a
    # domain that knows not even krbtgt, which every domain has, no name reads free; So that nothing that is hidden is
    # reported as free, and step 15 is not the first to find it; As measured by the lines and by the names that were asked.
    It 'S-DSEE-4: a name that the domain knows and does not show, and an OU in a place that may not be listed, read NOT CHECKED' {
        Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools -RealDirectory
        Set-HVChkFile -Servers 1 -Image (New-HVIso -Dir (Get-HVFolder) -Name 'AzureLocal.iso')
        Install-SeenPaths
        $script:Shown = @($script:Domain, $script:Place)
        Mock Get-ADComputer { }
        (Invoke-HVChkRun).Rows[0].Detail | Should -Be '13 of 13 lines are OK'
        foreach ($free in 'AZL-NEW$', 'AZN-01$', 'azl-new-deploy') {
            Should -Invoke Get-ChapterTwoNameSid -ParameterFilter { $Name -eq "corp.example\$free" } -Times 1 -Exactly -Because "$free is asked for"
        }
        $global:HVWho.Known = @('AZL-NEW$', 'azl-new-deploy')
        $global:HVWho.Lists[$script:Place] = $script:Shut
        $global:HVLines.Clear()
        (Invoke-HVChkRun).Rows[0].Detail | Should -Be '10 of 13 lines are OK; NOT CHECKED: P-2, P-6, P-7'
        $text = Get-HVChkText
        foreach ($hidden in @{ Id = 'P-2'; Name = 'AZL-NEW$' }, @{ Id = 'P-7'; Name = 'azl-new-deploy' }) {
            $said = "WARN $($hidden.Id) NOT CHECKED: it could not be read: the domain corp.example knows the name $($hidden.Name), but shows your account " +
                'nothing of it: your account may not see what holds it, a group holds it, or it was made or removed a few minutes ago.'
            $text | Should -Match ([regex]::Escape($said))
        }
        $text | Should -Match ([regex]::Escape("WARN P-6 NOT CHECKED: it could not be read: $(Get-SeenRefusal -Place $script:Place)."))
        $global:HVWho.Mute = $true
        $global:HVLines.Clear()
        (Invoke-HVChkRun).Rows[0].Detail | Should -Be '9 of 13 lines are OK; NOT CHECKED: P-2, P-3, P-6, P-7'
        $mute = 'WARN P-3 NOT CHECKED: it could not be read: the domain corp.example does not say which names it knows: whether AZN-01$ is free ' +
            'could not be read.'
        Get-HVChkText | Should -Match ([regex]::Escape($mute))
    }

    # Given Microsoft's tool made the account, and the domain controller that is asked does not show it yet while the
    # domain knows its name; When task 15.1 reads back what was made; Then a read that fails for it is made again ten
    # seconds later, up to six times; the task is OK when a read shows all of it, and fails with the words of the last one
    # when none does; So that a directory that is a minute behind does not fail a task that did its work, and one that
    # never shows the account does; As measured by the rows and the waits.
    It 'S-DSEE-5: a read after the tool that fails is made again, and only the last one counts' {
        Set-HVPlanFile -Servers 1
        $row = {
            param([int]$Unseen)
            Set-HVForm; Install-HVFormDirectoryMocks; Install-HVFormAzureMocks
            $global:HVForm.Directory.Unseen = $Unseen
            $global:HVAnswers.Clear()
            Set-HVFormTyped -Texts 'Deploy-Account-Pw-9$', 'Deploy-Account-Pw-9$'
            (Invoke-HVEntryRun -Key 15 -Ids '15.1' -Answers 'y', '').Rows[0]
        }
        $good = & $row 5
        "$($good.Result)|$($good.Detail)" | Should -Be 'OK|the unit and the account are there (made now); the three rights on the unit; password taken'
        Should -Invoke Start-Sleep -ParameterFilter { $Seconds -eq 10 } -Times 5 -Exactly
        $late = & $row 6
        $late.Result | Should -Be 'FAIL'
        $late.Detail | Should -Match 'the domain corp\.example knows the name azl-new-deploy, but shows your account nothing of it'
        @($global:HVForm.Directory.Calls).Count | Should -Be 1
    }

    # Given a place of task 7.2 that the person may not look into, and then an OU that is there already whose accounts do not
    # show to them; When task 9.2 asks for the OU and for the account; Then a WARN line names what could not be read and why,
    # in lines that the window holds, nothing is offered as there already, and each name is typed; So that a person who sees
    # no list knows that something may be there (task 9.3 says whether a typed name is free); As measured by the answers,
    # the lines and their length.
    It 'S-DSEE-7: task 9.2 says what it may not list, offers nothing of it, and each name is typed' {
        Mock Get-ADOrganizationalUnit { }
        Mock Get-ADUser { }
        $global:HVWho.Lists[$script:Place] = $script:Shut
        $global:HVWho.Lists[$script:Unit] = $script:Shut
        $bag = New-ParametersBag -File @{ directory = @{ unitPlace = $script:Place }; cluster = @{} } -Known @{} -Before $null
        Set-HVAnswers 'AZL-NEW', 'azl-new-deploy'
        Read-ParametersUnit -Bag $bag -Place $script:Place -Name 'AZL-ONE'
        "$($bag.Now['cluster.unit'])|$($bag.Now['cluster.unitThere'])" | Should -BeExactly 'AZL-NEW|no'
        $bag.Now['cluster.unitThere'] = 'yes'
        Read-ParametersAccount -Bag $bag -Unit $script:Unit -Name 'AZL-ONE'
        "$($bag.Now['cluster.deployAccount'])|$($bag.Now['cluster.accountThere'])" | Should -BeExactly 'azl-new-deploy|no'
        $text = Get-HVChkText
        foreach ($unread in @{ What = 'The OUs in'; Place = $script:Place }, @{ What = 'The accounts in'; Place = $script:Unit }) {
            $said = "WARN $($unread.What) $($unread.Place) could not be read ($(Get-SeenRefusal -Place $unread.Place)): the name is typed."
            $text | Should -Match ([regex]::Escape($said))
        }
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given two OUs made for the new cluster beforehand, one that the person may not look into; When task 7.2 reaches that
    # one and the answer says it is the OU of the cluster; Then a WARN line says that it could not be read and why, and the
    # place is asked again; and three such answers end the task without an OU; So that an OU is taken only when it was
    # looked into, and a slip costs one question, not the whole step; As measured by the line, the file and the rows.
    It 'S-WHO-17: an OU made beforehand that cannot be looked into is said in a line, and the place is asked again' {
        $east = 'OU=East,OU=Clusters,DC=corp,DC=example'
        Mock Get-ADComputer { if (-not $Filter) { [pscustomobject]@{ DistinguishedName = 'CN=HV-NODE-01,OU=Hosts,OU=Servers,DC=corp,DC=example' } } }
        $global:HVWho.Lists[$east] = $script:Shut
        (Invoke-HVWhoOnly -Answers @('', '2', '1', '2', '2', '2', '2', '2', '3', '2')).Rows[0].Result | Should -Be 'OK'
        $said = "WARN The OU East cannot be the OU of the new cluster: it could not be read ($(Get-SeenRefusal -Place $east)). Choose again."
        Get-HVChkText | Should -Match ([regex]::Escape($said))
        (Read-ChapterTwoParameters).directory.unit | Should -Be 'West'
        $global:HVWho.Account = ''
        $none = Invoke-HVWhoOnly -Answers @('', '2', '1', '2', '2', '2', '2', '2', '2', '2', '2', '2', '2')
        "$($none.Rows[0].Result)|$($none.Rows[0].Detail)" | Should -Be 'FAIL|no OU was chosen that can be the OU of the new cluster'
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }
}

Describe 'What an empty answer of Active Directory is worth: a name as Windows translates it' {
    # Given a name that Windows on this computer knows, and one in the same place that nobody has; When the wizard asks for
    # the identifier of each; Then the first gives its own and the second none, and a name that is no name at all throws;
    # So that "nobody has that name" is one answer, and a failure another; As measured by what the function returns.
    It 'S-DSEE-6: a name gives its identifier, a name that nobody has gives none, and any other failure throws' {
        $admins = (New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')).Translate([System.Security.Principal.NTAccount]).Value
        Get-ChapterTwoNameSid -Name $admins | Should -Be 'S-1-5-32-544'
        Get-ChapterTwoNameSid -Name "$(($admins -split '\\')[0])\hv-nobody-has-this" | Should -BeExactly ''
        { Get-ChapterTwoNameSid -Name ('x' * 600) } | Should -Throw
        Mock New-Object {
            $account = [pscustomobject]@{ Name = 'x' }
            $broken = { param($to) throw [System.SystemException]::new('The trust relationship failed') }
            $account | Add-Member -MemberType ScriptMethod -Name Translate -Value $broken
            return $account
        } -ParameterFilter { "$TypeName" -like '*NTAccount' }
        { Get-ChapterTwoNameSid -Name 'CORP\krbtgt' } | Should -Throw '*trust relationship failed*'
    }
}
