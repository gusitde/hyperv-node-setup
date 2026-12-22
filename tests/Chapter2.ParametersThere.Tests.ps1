# Step 9 of chapter 2 with an OU and a deployment account that are there already (S-PTHERE-1 to S-PTHERE-8), on the
# owner's word of 21 December 2026: a customer made an OU for the new cluster beforehand, with its account in it. Task
# 9.2 lists the OUs of the place of task 7.2 and the accounts in the one chosen, or takes new ones; task 9.3 reads them
# as Microsoft's tool prepares an OU (lines P-15 to P-17); step 15 makes nothing for what was there already and has
# gone. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Computers = 'bf967a86-0de6-11d0-a285-00aa003049e2'
    $script:Recovery = 'ea715d30-8f53-40d0-bd1e-6109186d782c'
    function script:Set-ThereKnown {
        $net = @{ Address = '10.10.50.20'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2', '10.10.50.3') }
        $global:HVKnown = @{ Domain = 'corp.example'; Network = $net; TimeZone = 'W. Europe Standard Time'; TimeServers = @('dc01.corp.example')
            None = @(); Unread = @() }
    }
    # The answers of a whole run with one server in the end; $Unit and $Account answer the two lists.
    function script:Get-ThereAnswers {
        param([string]$Unit, [string]$Account)
        return @('1', '1', 'azl-new', '', '', '', '', 'azn-01', 'abc1234', '10.10.60.11', '10.10.50.11', '10.10.50.60', $Unit, $Account, '', '', '')
    }
    function script:Get-ThereFile { return ([System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json')) | ConvertFrom-Json) }
    # A rule of an access list as the directory gives it.
    function script:New-ThereRule {
        param([string]$Rights, [string]$Object = '', [string]$Below = '', [string]$Spread = 'All', [string]$Type = 'Allow',
            [string]$Sid = 'S-1-5-21-7-7-7-1105')
        $empty = [guid]::Empty
        $o = $empty; if ($Object) { $o = [guid]$Object }
        $b = $empty; if ($Below) { $b = [guid]$Below }
        return [pscustomobject]@{ ActiveDirectoryRights = $Rights; ObjectType = $o; InheritedObjectType = $b; InheritanceType = $Spread
            AccessControlType = $Type; IdentityReference = [pscustomobject]@{ Value = $Sid } }
    }
    # The parameters file of task 9.3 with an OU and an account that were there already.
    function script:Set-ThereFile {
        param([bool]$Account = $true)
        Set-HVChkFile -Servers 1 -Image (New-HVIso -Dir (Get-HVFolder) -Name 'AzureLocal.iso')
        $file = Read-ChapterTwoParameters
        $file.cluster | Add-Member -NotePropertyName unitExisting -NotePropertyValue $true -Force
        $file.cluster | Add-Member -NotePropertyName accountExisting -NotePropertyValue $Account -Force
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $file.cluster })
    }
    function script:Set-ThereState { param([hashtable]$More = @{})
        $state = @{ Unit = $true; Computers = @(); Account = $true; Inside = $true; Elsewhere = ''; Enabled = $true; NeverExpires = $true
            Blocks = $true; Missing = @() }
        foreach ($k in $More.Keys) { $state[$k] = $More[$k] }
        $global:HVThere = $state
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVKnown, HVPlan, HVThere, HVRules -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9 with an OU and an account that are there already' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-ThereKnown
        Mock Get-ChapterTwoKnown { $global:HVKnown }
        Mock Get-ChapterTwoUnitsBelow {
            if ("$Place" -like 'OU=Nested,*') { return @("OU=Inner,$Place") }
            if ("$Place" -match '\AOU=(AzureLocal|Hosts|Shut|Inner),') { return @() }
            @("OU=AzureLocal,$Place", "OU=Hosts,$Place", "OU=Nested,$Place", "OU=Shut,$Place")
        }
        Mock Get-ChapterTwoUnitComputers {
            if ("$Unit" -like 'OU=Hosts,*') { return @('HOST-01') }
            if ("$Unit" -like 'OU=Shut,*') { throw 'Access is denied' }
            @()
        }
        Mock Get-ChapterTwoUnitUsers { @('lcm-deploy', 'bad.name') }
        Mock Test-ChapterTwoAzureWindow { $false }
    }

    # Given the place of task 7.2 holds the OUs AzureLocal, Hosts (with a computer in it), Nested (with an OU below it)
    # and Shut (whose computers cannot be read), and AzureLocal holds the accounts lcm-deploy and bad.name; When task 9.2
    # asks for the OU and the account; Then both are lists of what is there plus a new one; Hosts, Nested and Shut and
    # the account whose name Azure Local refuses are not offered, by the same read as task 7.2 makes; and the file keeps
    # the OU and the account as there already; and the last choice of each list takes a new one, typed; So that what the
    # customer prepared is chosen, never mistyped, and an OU that serves other machines or holds other OUs is never
    # offered; As measured by the questions, the lines and the file.
    It 'S-PTHERE-1: task 9.2 lists the OUs of the place and the accounts in the one chosen, or takes new ones' {
        Set-HVGiveFile
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-ThereAnswers -Unit '1' -Account '1')
        $asked = ($global:HVConsole -join ' ') -replace '\s+', ' '
        $asked | Should -Match '1\) AzureLocal \(there already\) 2\) A new OU: its name is typed'
        $asked | Should -Match '1\) lcm-deploy \(there already\) 2\) A new account: its name is typed'
        $not = 'INFO Not offered, as they hold computers or OUs, have a name that cannot be used, or could not be read: Hosts, Nested, Shut\.'
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match $not
        @(Get-HVLineMatch '^INFO Not offered, as Azure Local refuses their names: bad\.name\.$').Count | Should -Be 1
        @(Get-HVLineMatch "^OK Taken: the OU AzureLocal, there already\.").Count | Should -Be 1
        $c = (Get-ThereFile).cluster
        "$($c.unit)|$($c.unitExisting)|$($c.deploymentAccount)|$($c.accountExisting)" | Should -Be 'AzureLocal|True|lcm-deploy|True'
        "$($c.unitPath)" | Should -Be "OU=AzureLocal,$((Get-ThereFile).directory.unitPlace)"
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks; Set-ThereKnown; Set-HVGiveFile
        # the second choice is a new OU: its name is typed, and the account is new too (Enter keeps the proposal)
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-ThereAnswers -Unit '2' -Account 'azl-new2')
        $c = (Get-ThereFile).cluster
        "$($c.unit)|$($c.unitExisting)|$($c.accountExisting)" | Should -Be 'azl-new2|False|False'
    }

    # Given an OU and an account that were there already, prepared as Microsoft's tool prepares them; When task 9.3
    # runs; Then lines P-15, P-16 and P-17 read OK in place of P-6 and P-7; So that a prepared OU is taken without a
    # false MISSING; As measured by the row and the lines.
    It 'S-PTHERE-2: a prepared OU and its account read OK in P-15 to P-17, without P-6 and P-7' {
        Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools
        Set-ThereFile
        Set-ThereState
        Mock Get-PreparedState { $global:HVThere }
        $run = Invoke-HVChkRun
        $run.Rows[0].Detail | Should -Be '14 of 14 lines are OK'
        $text = Get-HVChkText
        $text | Should -Match 'OK P-15 the OU OU=AZL-NEW,OU=Servers,DC=corp,DC=example is there, and holds no computer account and no OU\.'
        $text | Should -Match 'OK P-16 azl-new-deploy is in the OU, enabled, and its password never expires\.'
        $text | Should -Match 'OK P-17 the three rights of the account are there, and the OU blocks the policies from above\.'
        $text | Should -Not -Match 'P-6 |P-7 '
    }

    # Given the OU holds a computer and the account lies elsewhere with an expiring password; and then an account in the
    # OU without one right and an OU that does not block the policies from above; When task 9.3 runs; Then P-15 and
    # P-16 read MISSING with what is wrong, P-17 is NOT CHECKED; and then P-17 reads MISSING with what step 15 adds; So
    # that a prepared OU is never taken on trust; As measured by the lines.
    It 'S-PTHERE-3: what the customer prepared and is wrong is named, and what step 15 adds is said' {
        Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools
        Set-ThereFile
        $people = 'CN=azl-new-deploy,OU=People,DC=corp,DC=example'
        Set-ThereState -More @{ Computers = @('OLD-N1'); Inside = $false; Elsewhere = $people; NeverExpires = $false }
        Mock Get-PreparedState { $global:HVThere }
        $null = Invoke-HVChkRun
        $text = Get-HVChkText
        $busy = 'cannot be used: it holds 1 computer account\(s\), like OLD-N1\. Microsoft wants an OU for each system: move them out, or: Choose the OU again'
        $text | Should -Match "FAIL P-15 MISSING: the OU OU=AZL-NEW,OU=Servers,DC=corp,DC=example $busy in task 9\.2\."
        $elsewhere = 'azl-new-deploy lies in CN=azl-new-deploy,OU=People,DC=corp,DC=example, not in the OU: move it into the OU; the password'
        $text | Should -Match "FAIL P-16 MISSING: $elsewhere"
        $text | Should -Match 'WARN P-17 NOT CHECKED: the OU or the account in it is not there'
        $global:HVLines.Clear()
        Set-ThereState -More @{ Missing = @('read every property'); Blocks = $false }
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match ("FAIL P-17 MISSING: azl-new-deploy may not read every property; the OU does not block the policies from above\. " +
            "Step 15 adds it with Microsoft's tool, after its question, run by a domain administrator or by an account that the access list of the OU gives")
    }

    # Given the access list as Microsoft's tool writes it, a full control on every kind, one right alone, and a right on
    # the wrong kind of object; When the rights are read; Then Microsoft's three entries and the full control give all
    # three, one right alone gives one, the wrong kind gives none; So that a right is never counted that the account
    # lacks; As measured by what the read finds missing.
    It 'S-PTHERE-4: the three rights are read as Microsoft writes them, and nothing less counts' {
        $microsoft = @((New-ThereRule -Rights 'CreateChild, DeleteChild' -Object $script:Computers), (New-ThereRule -Rights 'ReadProperty'),
            (New-ThereRule -Rights 'GenericAll' -Below $script:Recovery))
        $missing = {
            param($rules)
            @($script:PreparedRights | Where-Object { -not (Test-PreparedRightHeld -Entries $rules -Want $_) } | ForEach-Object { $_.Name })
        }
        @(& $missing $microsoft).Count | Should -Be 0
        @(& $missing @(New-ThereRule -Rights 'GenericAll')).Count | Should -Be 0
        $two = @('create and delete computer objects', 'full control of the BitLocker recovery information')
        @(& $missing @(New-ThereRule -Rights 'ReadProperty')) | Should -Be $two
        $wrong = New-ThereRule -Rights 'CreateChild, DeleteChild' -Object '4828cc14-1437-45bc-9b07-ad6f015e5f28'
        @(& $missing @($wrong)) | Should -Contain 'create and delete computer objects'
        $here = New-ThereRule -Rights 'CreateChild, DeleteChild' -Object $script:Computers -Spread 'None'
        @(& $missing @($here)) | Should -Contain 'create and delete computer objects'
    }

    # Given Microsoft's full control on the recovery information alone, an entry handed down to the objects below alone,
    # a read of one property, an entry that denies a right, and an entry for another account; When the rights of the
    # account are read; Then each gives no right beyond its own, the denied right and the other account's count as
    # missing; So that P-17 and step 15 never take an OU as prepared when Azure would refuse it; As measured by what the
    # read finds missing.
    It 'S-PTHERE-6: an entry for one kind, for the objects below alone, for one property, or that denies, gives no more than it says' {
        $missing = {
            param($rules)
            @($script:PreparedRights | Where-Object { -not (Test-PreparedRightHeld -Entries $rules -Want $_) } | ForEach-Object { $_.Name })
        }
        @(& $missing @(New-ThereRule -Rights 'GenericAll' -Below $script:Recovery)) | Should -Be @('create and delete computer objects', 'read every property')
        $below = New-ThereRule -Rights 'CreateChild, DeleteChild' -Object $script:Computers -Spread 'Descendents'
        @(& $missing @($below)) | Should -Contain 'create and delete computer objects'
        @(& $missing @(New-ThereRule -Rights 'ReadProperty' -Object '4828cc14-1437-45bc-9b07-ad6f015e5f28')) | Should -Contain 'read every property'
        $deny = New-ThereRule -Rights 'DeleteChild' -Object $script:Computers -Type 'Deny'
        Test-PreparedRightDenied -Entries @($deny) -Want $script:PreparedRights[0] | Should -BeTrue
        Test-PreparedRightDenied -Entries @(New-ThereRule -Rights 'CreateChild' -Object $script:Recovery -Type 'Deny') -Want $script:PreparedRights[0] |
            Should -BeFalse
        # the whole read: Microsoft's three entries, the deny of the account, and a full control of another account
        $microsoft = @((New-ThereRule -Rights 'CreateChild, DeleteChild' -Object $script:Computers), (New-ThereRule -Rights 'ReadProperty'),
            (New-ThereRule -Rights 'GenericAll' -Below $script:Recovery))
        $global:HVRules = @($microsoft) + @($deny) + @(New-ThereRule -Rights 'GenericAll' -Sid 'S-1-5-21-7-7-7-2000')
        Mock Get-PreparedRules { $global:HVRules }
        # read on the safe side: the deny takes away deleting computer objects, and full control is not whole either
        $denied = @('create and delete computer objects', 'full control of the BitLocker recovery information')
        @(Get-PreparedMissingRights -Unit 'OU=AzureLocal,DC=corp,DC=example' -Sid 'S-1-5-21-7-7-7-1105') | Should -Be $denied
        $global:HVRules = @($microsoft)
        @(Get-PreparedMissingRights -Unit 'OU=AzureLocal,DC=corp,DC=example' -Sid 'S-1-5-21-7-7-7-1105').Count | Should -Be 0
        @(Get-PreparedMissingRights -Unit 'OU=AzureLocal,DC=corp,DC=example' -Sid 'S-1-5-21-7-7-7-3000').Count | Should -Be 3
    }

    # Given task 9.2 took the OU or the account as there already, and it is not there when step 15 runs; or an account of
    # that name lies outside the OU; When step 15 plans what it makes; Then it stops with that sentence and makes nothing;
    # and with all there it has no reason to stop; So that nothing new is made on a guess in place of what the customer
    # prepared; As measured by the sentence.
    It 'S-PTHERE-5: step 15 makes nothing when what was there already is gone, or the account lies outside the OU' {
        $plan = @{ Unit = 'OU=AzureLocal,OU=Servers,DC=corp,DC=example'; Account = 'lcm-deploy'; UnitThere = $true; AccountThere = $true }
        Get-FormDirectoryStop -Plan $plan -Now @{ Unit = $false; Account = $true; Enabled = $true; Elsewhere = '' } |
            Should -Be 'the OU OU=AzureLocal,OU=Servers,DC=corp,DC=example was there already when step 9 ran, and is not there now: choose step 9 again'
        Get-FormDirectoryStop -Plan $plan -Now @{ Unit = $true; Account = $false; Elsewhere = '' } | Should -Match '\Athe account lcm-deploy was there already'
        Get-FormDirectoryStop -Plan $plan -Now @{ Unit = $true; Account = $true; Enabled = $true; Elsewhere = 'CN=lcm-deploy,OU=People,DC=corp,DC=example' } |
            Should -Match 'outside the unit \(CN=lcm-deploy,OU=People,DC=corp,DC=example\): move it into the unit'
        Get-FormDirectoryStop -Plan $plan -Now @{ Unit = $true; Account = $true; Enabled = $true; Elsewhere = '' } | Should -Be ''
        # a disabled account is said before Microsoft's tool runs; an OU of task 7.2 that is gone sends back to task 7.2
        Get-FormDirectoryStop -Plan $plan -Now @{ Unit = $true; Account = $true; Enabled = $false; Elsewhere = '' } |
            Should -Be 'the account lcm-deploy is disabled: enable it in Active Directory, or choose another in step 9'
        $plan.MadeBefore = $true
        Get-FormDirectoryStop -Plan $plan -Now @{ Unit = $false; Account = $true; Enabled = $true; Elsewhere = '' } |
            Should -Match 'was there already when steps 7 and 9 ran, and is not there now: choose step 7 and step 9 again\z'
        $plan.MadeBefore = $false
        # an OU with a computer in it is never completed; a whole one (a cluster that runs has its servers in it) is left alone
        $busy = @{ Unit = $true; Blocks = $false; Account = $true; Enabled = $true; Inside = $true; Elsewhere = ''; Computers = @('SQL-01'); Missing = @() }
        Get-FormDirectoryStop -Plan $plan -Now $busy | Should -Match 'holds 1 computer account\(s\), like SQL-01: Microsoft''s tool would change'
        $busy.Blocks = $true
        Get-FormDirectoryStop -Plan $plan -Now $busy | Should -Be ''
    }

    # Given task 7.2 chose the OU AzureLocal as made beforehand; When task 9.2 runs; Then it asks no question for the
    # OU, takes AzureLocal as there already with a line that says so, and lists the accounts in it; So that the OU is
    # chosen once, where its place is chosen; As measured by the questions, the line and the file.
    It 'S-PTHERE-7: task 9.2 takes the OU that task 7.2 chose as made beforehand, without a question' {
        Set-HVGiveFile
        $made = [ordered]@{ unitPlace = 'OU=Servers,DC=corp,DC=example'; unitThere = $true; unit = 'AzureLocal' }
        Save-ChapterTwoParameters -Sections ([ordered]@{ directory = $made })
        # without the question of the OU, the answer for the account comes where the OU's would
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-ThereAnswers -Unit '1' -Account '')
        $asked = ($global:HVConsole -join ' ') -replace '\s+', ' '
        $asked | Should -Not -Match 'A new OU: its name is typed'
        $asked | Should -Match 'The cluster takes the OU that was made for it beforehand \(task 7\.2\): OU=AzureLocal,OU=Servers,DC=corp,DC=example'
        @(Get-HVLineMatch '^OK Taken: the OU AzureLocal, made beforehand \(task 7\.2\)\.').Count | Should -Be 1
        $c = (Get-ThereFile).cluster
        "$($c.unit)|$($c.unitExisting)|$($c.deploymentAccount)|$($c.accountExisting)" | Should -Be 'AzureLocal|True|lcm-deploy|True'
        "$($c.unitPath)" | Should -Be 'OU=AzureLocal,OU=Servers,DC=corp,DC=example'
    }

    # Given an OU that is there already and a new deployment account for it, at a window that runs as a domain
    # administrator; When task 9.3 runs; Then P-15, P-7 (the name is free) and P-17 (step 15 makes the account and its
    # rights) read OK, without P-16; a name that an account elsewhere holds reads P-7 MISSING with where it lies, and
    # P-17 is then NOT CHECKED; and at a window that runs as no domain administrator P-17 reads MISSING with what the
    # account may not do on that OU, also when it owns the OU, which lets it change the access list alone; OK when an
    # entry of the OU gives it the rest; and NOT CHECKED when the OU cannot be read, for step 15 judges it by the same
    # read; So that a new account in a prepared OU reads no false MISSING and no false OK, and a taken name is found before
    # step 15; As measured by the row and the lines.
    It 'S-PTHERE-8: a new account in an OU that is there already: its name is read free (P-7), and P-16 is not read' {
        Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools
        Set-ThereFile -Account $false
        Set-ThereState -More @{ Account = $false; Inside = $false }
        Mock Get-PreparedState { $global:HVThere }
        Mock Test-ChapterTwoRunningAdmin { $true }
        $run = Invoke-HVChkRun
        $run.Rows[0].Detail | Should -Be '14 of 14 lines are OK'
        $text = Get-HVChkText
        $text | Should -Match 'OK P-7 Active Directory has no account azl-new-deploy\.'
        $text | Should -Match 'OK P-17 the account azl-new-deploy is new: step 15 makes it in the OU'
        $text | Should -Not -Match 'P-16 '
        $global:HVLines.Clear()
        Set-ThereState -More @{ Account = $true; Inside = $false; Elsewhere = 'CN=azl-new-deploy,OU=People,DC=corp,DC=example' }
        $null = Invoke-HVChkRun
        $taken = 'FAIL P-7 MISSING: Active Directory has an account azl-new-deploy already, in CN=azl-new-deploy,OU=People,DC=corp,DC=example\.'
        Get-HVChkText | Should -Match $taken
        Get-HVChkText | Should -Match 'WARN P-17 NOT CHECKED: the OU or the name of the account is not right yet \(P-15, P-7\)'
        Set-ThereState -More @{ Account = $false; Inside = $false }
        Mock Test-ChapterTwoRunningAdmin { $false }
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-21-7-7-7-2000') }
        Mock Get-PreparedRules { @($global:HVThere.List) }
        Mock Get-ChapterTwoOwner { if ("$($global:HVThere.Owner)" -eq 'unread') { throw 'Access is denied' }; "$($global:HVThere.Owner)" }
        $new = 'the account azl-new-deploy is new'
        $not = "FAIL P-17 MISSING: $new, and the OU was there already: the account of this window may not"
        $who = 'A domain administrator runs step 15, or an account that the access list of the OU gives these rights\.'
        $entry = New-ThereRule -Rights 'CreateChild' -Object 'bf967aba-0de6-11d0-a285-00aa003049e2' -Sid 'S-1-5-21-7-7-7-2000'
        $cases = @(@{ Owner = 'SID-somebody'; Says = "$not change its access list, nor make an account in it\. $who" }
            @{ Owner = 'SID-admin'; Says = "$not make an account in it\. $who" }
            @{ Owner = 'SID-admin'; List = @($entry); Says = "OK P-17 $($new): step 15 makes it in the OU" }
            @{ Owner = 'unread'; Says = 'WARN P-17 NOT CHECKED: it could not be read: Access is denied' })
        foreach ($case in $cases) {
            $global:HVThere.Owner = $case.Owner; $global:HVThere.List = @($case.List | Where-Object { $_ })
            $global:HVLines.Clear()
            $null = Invoke-HVChkRun
            Get-HVChkText | Should -Match $case.Says -Because "the owner of the OU is $($case.Owner), and it has $(@($case.List).Count) entries"
        }
    }
}
