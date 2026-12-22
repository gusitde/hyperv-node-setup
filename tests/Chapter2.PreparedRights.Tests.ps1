# The rights of the deployment account on an OU that is there already, when the access list of the OU denies something
# (S-PTHERE-14 to S-PTHERE-16), after the third review of release 2.6.0. What allows counts for the account itself alone,
# for Microsoft's tool gives the account its own; what denies counts for the account, for everyone, for every account that
# signed in and for its groups, as the directory applies it. An entry on the OU itself that denies comes before all that
# the tool writes: task 9.3 names it, and step 15 stops before it makes anything. The access lists are made in memory
# (Helpers/Extra.Who.ps1, Helpers/Extra.Form.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Unit = 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example'
    $script:User = "CN=azl-new-deploy,$script:Unit"
    $script:Me = 'S-1-5-21-1-2-3-4444'
    $script:Group = 'S-1-5-21-1-2-3-2000'
    # The three entries that Microsoft's tool writes on the OU, for the account.
    $script:Make = "(OA;CI;CCDC;bf967a86-0de6-11d0-a285-00aa003049e2;;$script:Me)"
    $script:See = "(A;CI;RP;;;$script:Me)"
    $script:Lock = "(OA;CI;RPWPCRCCDCLCLORCWOWDSDDTSW;;ea715d30-8f53-40d0-bd1e-6109186d782c;$script:Me)"
    $script:Three = "$script:Make$script:See$script:Lock"
    # The names of the three rights, in one word each.
    $script:Short = [ordered]@{ 'create and delete computer objects' = 'make'; 'read every property' = 'see'
        'full control of the BitLocker recovery information' = 'lock' }
    # What is missing and what the OU itself denies, for one access list, in those words: "make see | make to <whom>".
    function script:Read-RightsCase {
        param([string]$List, [bool]$New)
        $global:HVWho.Lists[$script:Unit] = $List
        $of = @{ Unit = $script:Unit; Sid = $script:Me; Account = $script:User }
        if ($New) { $of.Sid = ''; $of.Account = '' }
        $said = "$(@(Get-PreparedMissingRights @of) -join ' ') | $(@(Get-PreparedDenials @of) -join ' ')"
        if ($New) { $said = "| $(@(Get-PreparedDenials @of) -join ' ')" }
        foreach ($name in $script:Short.Keys) { $said = $said.Replace("'$name'", $script:Short[$name]).Replace($name, $script:Short[$name]) }
        return $said.Replace('CORP\', '').Trim()
    }
    # The file, the world of task 9.3 and the directory of step 15, with the access list of the OU as the test writes it.
    function script:Set-RightsWorld {
        param([string]$List, [bool]$Account = $true)
        Set-HVChkFile -Servers 1 -Image (New-HVIso -Dir (Get-HVFolder) -Name 'AzureLocal.iso')
        $file = Read-ChapterTwoParameters
        $file.cluster | Add-Member -NotePropertyName unitExisting -NotePropertyValue $true -Force
        $file.cluster | Add-Member -NotePropertyName accountExisting -NotePropertyValue $Account -Force
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $file.cluster })
        Set-HVForm
        Set-HVFormDirectoryThere
        if (-not $Account) { $global:HVForm.Directory.Account = $null }
        $global:HVForm.Directory.Groups = @('S-1-5-21-1-2-3-512')
        $of = @{ Owner = 'S-1-5-21-1-2-3-512'; List = $List }
        $rules = (New-HVDirectoryObject @of).ObjectSecurity.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])
        $global:HVForm.Directory.Rules = @($rules)
        $global:HVLines.Clear()
    }
    # Task 15.1, answered with yes: its row.
    function script:Get-RightsRow {
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts 'Deploy-Account-Pw-9$', 'Deploy-Account-Pw-9$'
        return (Invoke-HVEntryRun -Key 15 -Ids '15.1' -Answers 'y').Rows[0]
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVPlan, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The rights of the deployment account on an OU whose access list denies something' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks; Install-HVDirectoryRightsMocks
    }

    # Given the OU as Microsoft's tool leaves it, and an entry that denies something: to everyone, to every account that
    # signed in, to a group of the account, to another group, to the account; on the OU itself, or from above; and the
    # entry that protects the OU from being deleted by accident; When the rights of the account are read, or of an account
    # that is still to be made; Then a right counts as missing exactly when the directory would refuse it to the account; an
    # entry on the OU itself is named with whom it denies; what is denied from above gives way to what the OU gives; and
    # the groups of the account are asked only when they decide; So that P-17 and step 15 say what holds, not what was
    # given; As measured by what is missing, what is denied and whether the groups were read, for each access list.
    It 'S-PTHERE-14: an entry that denies counts for everyone and for the groups of the account, in the order of the directory' {
        $script:Reads = 0
        Mock Get-ChapterTwoGroupSids { $script:Reads++; if ($Path -ne $script:User) { throw "not the path of the account: $Path" }; @($global:HVWho.MemberOf) }
        $in = @($script:Group); $out = @('S-1-5-21-1-2-3-513'); $everyone = 'S-1-1-0'; $signedIn = 'S-1-5-11'
        $cases = @(@{ Why = 'as the tool leaves it'; List = $script:Three; Says = '|' }
            @{ Why = 'the OU is protected from being deleted by accident'; List = "(D;;SDDT;;;WD)$script:Three"; Says = '|' }
            @{ Why = 'an object in the OU is protected'; List = "(D;;DC;;;WD)$script:Three"; Says = "make | make to $everyone" }
            @{ Why = 'denied to every account that signed in'; List = "(D;CI;RP;;;AU)$script:Three"; Says = "see lock | see to $signedIn lock to $signedIn" }
            @{ Why = 'denied to the account'; List = "(D;;CC;;;$script:Me)$script:Three"; Says = "make | make to $script:Me" }
            @{ Why = 'denied to a group of the account'; In = $in; Says = "make | make to $script:Group"; Reads = $true
                List = "(D;;CC;;;$script:Group)$script:Three" }
            @{ Why = 'denied to another group'; List = "(D;;CC;;;$script:Group)$script:Three"; In = $out; Says = '|'; Reads = $true }
            @{ Why = 'denied from above, and given on the OU'; List = "$script:Three(D;CIID;CCDC;;;WD)(D;CIID;RP;;;$script:Group)"; In = $in; Says = '|' }
            @{ Why = 'given and denied from above'; List = "$script:Make$script:Lock(D;CIID;RP;;;WD)(A;CIID;RP;;;$script:Me)"; Says = 'see |' }
            @{ Why = 'given from above, denied there to a group of the account'; In = $in; Says = 'see |'; Reads = $true
                List = "$script:Make$script:Lock(D;CIID;RP;;;$script:Group)(A;CIID;RP;;;$script:Me)" }
            @{ Why = 'given from above, denied there to another group'; In = $out; Says = '|'; Reads = $true
                List = "$script:Make$script:Lock(D;CIID;RP;;;$script:Group)(A;CIID;RP;;;$script:Me)" }
            @{ Why = 'given to a group of the account alone'; List = "$script:Make$script:Lock(A;CI;RP;;;$script:Group)"; In = $in; Says = 'see |' }
            @{ Why = 'a new account: denied to everyone'; New = $true; List = '(D;;DC;;;WD)'; Says = "| make to $everyone" }
            @{ Why = 'a new account: denied to the users of the domain'; New = $true; List = "(D;;CC;;;$out)"; Says = "| make to $out" }
            @{ Why = 'a new account: denied to the group Users'; New = $true; List = '(D;;CC;;;BU)'; Says = '| make to S-1-5-32-545' }
            @{ Why = 'a new account: denied to another group'; New = $true; List = "(D;;CC;;;$script:Group)"; Says = '|' }
            @{ Why = 'a new account: denied from above'; New = $true; List = '(D;CIID;CC;;;WD)'; Says = '|' })
        foreach ($case in $cases) {
            $script:Reads = 0
            $global:HVWho.MemberOf = @($case.In)
            Read-RightsCase -List $case.List -New ([bool]$case.New) | Should -BeExactly $case.Says -Because $case.Why
            ($script:Reads -gt 0) | Should -Be ([bool]$case.Reads) -Because "the groups decide or do not: $($case.Why)"
        }
        # the groups decide, and the directory does not give them: no answer, and whose entry it is
        Mock Get-ChapterTwoGroupSids { throw 'Access is denied' }
        $said = "the access list of the OU denies a right to CORP\$script:Group, and whether that counts for the account could not be read " +
            '(Access is denied): an administrator of the domain can read it'
        { Read-RightsCase -List "(D;;CC;;;$script:Group)$script:Three" -New $false } | Should -Throw $said
        Read-RightsCase -List "$script:Three(D;CIID;RP;;;$script:Group)" -New $false | Should -BeExactly '|'
        # an account whose name nobody knows any more is called by its identifier
        Mock Get-ChapterTwoAccountName { throw 'Some or all identity references could not be translated.' }
        @(Get-PreparedDenials -Unit $script:Unit -Sid '' -Account '').Count | Should -Be 0
        $global:HVWho.Lists[$script:Unit] = '(D;;DC;;;WD)'
        @(Get-PreparedDenials -Unit $script:Unit -Sid '' -Account '') | Should -Be @("'create and delete computer objects' to $everyone")
    }

    # Given an OU and its account, prepared by Microsoft's tool, in which an object is protected from accidental deletion:
    # everyone is denied to delete what lies in the OU; and the same OU with an account that is still to be made; When task
    # 9.3 and task 15.1 run; Then P-17 reads MISSING with the entry, whom it denies and how it is taken out; task 15.1 stops
    # before its question with the same words, asks no password and never runs the tool, which cannot mend it; when the
    # groups that decide cannot be read, P-17 alone reads NOT CHECKED, and task 15.1 stops with the reason; and with the
    # entry gone both go on; So that the person hears before the work what only a person can put right; As measured by the
    # lines, the rows, the password questions and the calls of the tool.
    It 'S-PTHERE-15: an entry on the OU itself that denies is named in task 9.3, and stops step 15 before it makes anything' {
        Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools
        Set-HVForm; Install-HVFormDirectoryMocks -RealMay -RealRights; Install-HVFormAzureMocks
        Mock Test-ChapterTwoNeverExpires { $true }
        $denied = "the access list of the OU itself denies 'create and delete computer objects' to CORP\S-1-1-0: Microsoft's tool cannot give what is " +
            'denied there. Take that entry out in Active Directory (the OU, its properties, Security, Advanced); one for everyone can come from an ' +
            'object in the OU that is protected from accidental deletion. '
        foreach ($there in $true, $false) {
            Set-RightsWorld -List "(D;;DC;;;WD)$script:Three" -Account $there
            $null = Invoke-HVChkRun
            $lacks = @('', 'azl-new-deploy may not create and delete computer objects; ')[[int]$there]
            Get-HVChkText | Should -Match ([regex]::Escape("FAIL P-17 MISSING: $lacks$($denied)Step 15 then adds what is missing."))
            $row = Get-RightsRow
            "$($row.Result)|$($row.Detail)" | Should -Be ("FAIL|it could not be prepared: the unit $script:Unit cannot be used as it is: " +
                "$($denied)Then choose this step again. Nothing is made")
            @($global:HVForm.Prompts).Count | Should -Be 0
            @($global:HVForm.Directory.Calls).Count | Should -Be 0
        }
        # the groups decide, and cannot be read: the other two lines are read all the same, and step 15 makes nothing
        $global:HVWho.MemberOf = @()
        Set-RightsWorld -List "(D;;CC;;;$script:Group)$script:Three"
        $null = Invoke-HVChkRun
        $text = Get-HVChkText
        $text | Should -Match 'OK P-15 .* OK P-16 azl-new-deploy is in the OU, enabled'
        $unread = "the access list of the OU denies a right to CORP\$script:Group, and whether that counts for the account could not be read " +
            "(the directory does not give your account the groups of $script:User): an administrator of the domain can read it"
        $text | Should -Match ([regex]::Escape("WARN P-17 NOT CHECKED: it could not be read: $unread"))
        $row = Get-RightsRow
        "$($row.Result)|$($row.Detail)" | Should -Be "FAIL|it could not be prepared: $unread"
        @($global:HVForm.Prompts).Count + @($global:HVForm.Directory.Calls).Count | Should -Be 0
        # with the entry gone, all of it is there and nothing is made
        Set-RightsWorld -List $script:Three
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match 'OK P-17 the three rights of the account are there, and the OU blocks the policies from above\.'
        (Get-RightsRow).Result | Should -Be 'OK'
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
    }

    # Given an account of the directory in three groups, and one whose groups the directory does not give; When its groups
    # are read; Then the first gives the identifiers of all three, as the directory works them out, and the second throws; So
    # that "in no group" is never read from a silence; As measured by what the function returns.
    It 'S-PTHERE-16: the groups of an account are read as the directory works them out, and none is no answer' {
        $global:HVWho.MemberOf = @('S-1-5-21-1-2-3-513', $script:Group, 'S-1-5-32-545')
        @(Get-ChapterTwoGroupSids -Path $script:User) | Should -Be $global:HVWho.MemberOf
        $global:HVWho.MemberOf = @()
        { Get-ChapterTwoGroupSids -Path $script:User } | Should -Throw "the directory does not give your account the groups of $script:User"
    }
}
