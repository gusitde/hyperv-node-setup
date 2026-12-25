# What was made beforehand, after the second and the third review of release 2.6.0 (S-PTHERE-9, S-PTHERE-10,
# S-PTHERE-12, S-PTHERE-13, S-FTHERE-4, S-FTHERE-5, S-WHO-15, S-WHO-16): the OU of task 9.2 must match the answer of task 7.2, in
# task 9.3 and in step 15; who may make what is missing is judged by what the directory holds; a path is compared as
# text, never as a pattern; and an OU is refused, in task 7.2, in task 9.3 and in step 15, when its name breaks the rule
# of a unit or it holds OUs of its own. No test reaches a real directory. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    # The parameters file with the answer of task 7.2 ($Made: an OU made beforehand, by its name) and of task 9.2.
    function script:Set-ReviewFile {
        param([string]$Made = '', [string]$MadePlace = $script:Place, [bool]$Existing = $false)
        Set-HVChkFile -Servers 1 -Image (New-HVIso -Dir (Get-HVFolder) -Name 'AzureLocal.iso')
        $file = Read-ChapterTwoParameters
        $file.cluster | Add-Member -NotePropertyName unitExisting -NotePropertyValue $Existing -Force
        $directory = [ordered]@{ unitPlace = $MadePlace; unitThere = [bool]$Made; unit = $Made }
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $file.cluster; directory = $directory })
    }
    # The directory of step 15 on top of the world of task 9.3, and task 15.1 in it, answered with yes: its row.
    function script:Set-ReviewDirectory {
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
    }
    function script:Get-ReviewRow {
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts 'Deploy-Account-Pw-9$', 'Deploy-Account-Pw-9$'
        return (Invoke-HVEntryRun -Key 15 -Ids '15.1' -Answers 'y').Rows[0]
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVKnown, HVPlan, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'What was made beforehand: the fixes of the second and the third review' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools
    }

    # Given task 7.2 was answered again after task 9.2: it now names the OU AzureLocal as made beforehand, while task
    # 9.2 still holds a new OU AZL-NEW; or it names another place than the one the OU of task 9.2 lies in; When task
    # 9.3 runs, and when task 15.1 is reached; Then line P-1 reads MISSING with the two answers and every other line is
    # NOT CHECKED, and task 15.1 fails with the same sentence, asks no password and never runs Microsoft's tool; and
    # answers that match raise nothing; a file that holds the place, the name or the path alone, or a name and a path that
    # are not the same OU (a file can be written by hand), is no match either, and is sent back to its task; So that no
    # report reads OK, and nothing is made, on an answer that was replaced or that cannot be compared; As measured by the
    # lines, the rows, the password questions, the calls of the tool and the sentence.
    It 'S-PTHERE-9: an OU of task 9.2 that does not match task 7.2 stops task 9.3 and task 15.1; nothing is made on it' {
        Set-ReviewFile -Made 'AzureLocal'
        $said = "task 7.2 took the OU OU=AzureLocal,$script:Place as made beforehand, and task 9.2 the OU OU=AZL-NEW,$script:Place"
        $run = Invoke-HVChkRun
        $run.Rows[0].Detail | Should -Match 'MISSING: P-1'
        $text = Get-HVChkText
        $text | Should -Match "FAIL P-1 MISSING: $([regex]::Escape($said)): task 7\.2 was answered after task 9\.2: choose task 9\.2 again"
        $text | Should -Match 'WARN P-8 NOT CHECKED: a value of the file cannot be used \(P-1\)'
        $text | Should -Not -Match 'OK P-\d'
        Set-ReviewDirectory
        $row = Get-ReviewRow
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Match "$([regex]::Escape($said)): task 7\.2 was answered after task 9\.2: choose task 9\.2 again\. Nothing is made or sent\z"
        @($global:HVForm.Prompts).Count | Should -Be 0
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
        # the place of task 7.2 changed: the OU of task 9.2 does not lie in it any more
        Set-ReviewFile -MadePlace 'OU=Clusters,DC=corp,DC=example'
        $moved = "the OU OU=AZL-NEW,$script:Place of task 9.2 does not lie in the place OU=Clusters,DC=corp,DC=example of task 7.2"
        (Get-ChapterTwoUnitMismatch -File (Read-ChapterTwoParameters)) | Should -Match "\A$([regex]::Escape($moved)): "
        # answers that match: a new OU in the place of task 7.2, and the OU made beforehand that task 9.2 took as there
        Set-ReviewFile
        (Get-ChapterTwoUnitMismatch -File (Read-ChapterTwoParameters)) | Should -Be ''
        Set-ReviewFile -Made 'azl-new' -Existing $true
        (Get-ChapterTwoUnitMismatch -File (Read-ChapterTwoParameters)) | Should -Be ''
        # what cannot be compared is no match
        $in = @{ unitPlace = $script:Place }; $path = "OU=AZL-NEW,$script:Place"
        $both = 'the file does not hold both the name and the path of the OU of task 9.2'
        $noPlace = 'the file holds the OU of task 9.2 and not its place: choose task 7.2, then task 9.2 again'
        $cases = @(@{ Place = $null; Unit = 'AZL-NEW'; Path = $path; Says = $noPlace }
            @{ Place = $in; Unit = 'AZL-NEW'; Path = ''; Says = "$both (AZL-NEW): choose task 9.2 again" }
            @{ Place = $in; Unit = ''; Path = $path; Says = "$both ($path): choose task 9.2 again" }
            @{ Place = $in; Unit = 'AZL-OLD'; Path = $path; Says = "the file names the OU of task 9.2 as AZL-OLD and as $($path): choose task 9.2 again" }
            @{ Place = $in; Unit = 'azl-new'; Path = $path; Says = '' }, @{ Place = $null; Unit = ''; Path = ''; Says = '' })
        foreach ($case in $cases) {
            $file = @{ directory = $case.Place; cluster = @{ unit = $case.Unit; unitPath = $case.Path } }
            Get-ChapterTwoUnitMismatch -File $file | Should -Be $case.Says
        }
    }

    # Given the place of task 7.2 holds the OU AzureLocal, which can be taken, and the OU Hosts, which holds a computer;
    # When task 9.2 asks for the OU and the person takes a new one and types hosts, then azurelocal; and When Hosts is
    # typed while the file names that very OU from an earlier run; Then hosts is refused with the reason and asked again,
    # azurelocal is taken as the OU that is there already, and the OU that the file names already is kept; So that an OU
    # that serves other machines is never taken for a new one, and the values of a cluster that runs, with its servers in
    # its OU, can be asked again; As measured by the answers and the lines.
    It 'S-PTHERE-13: the typed name of an OU that is there takes that OU, or is refused when it cannot be taken' {
        Mock Get-ChapterTwoUnitsBelow { if ($Place -eq $script:Place) { @("OU=AzureLocal,$Place", "OU=Hosts,$Place") } else { @() } }
        Mock Get-ChapterTwoUnitComputers { if ($Unit -like 'OU=Hosts,*') { @('HOST-01') } else { @() } }
        $ask = {
            param($Cluster, [string[]]$Answers)
            $bag = New-ParametersBag -File @{ directory = @{ unitPlace = $script:Place }; cluster = $Cluster } -Known @{} -Before $null
            $global:HVLines.Clear()
            Set-HVAnswers $Answers
            Read-ParametersUnit -Bag $bag -Place $script:Place -Name 'AZL-NEW'
            "$($bag.Now['cluster.unit'])|$($bag.Now['cluster.unitThere'])"
        }
        & $ask @{} @('2', 'hosts', 'azurelocal') | Should -BeExactly 'AzureLocal|yes'
        $why = 'an OU of that name is there already in this place, and cannot be taken: it holds computers or OUs, or could not be read'
        Get-HVChkText | Should -Match "WARN 'hosts' cannot be used: $why\."
        Get-HVChkText | Should -Match 'OK Taken: the OU AzureLocal, there already\. Task 9\.3 reads it'
        & $ask @{} @('2', 'AZL-NEW') | Should -BeExactly 'AZL-NEW|no'
        $own = @{ name = 'AZL-NEW'; unit = 'Hosts'; unitPath = "OU=Hosts,$script:Place" }
        & $ask $own @('2', '') | Should -BeExactly 'Hosts|no'
        $own.unitPath = 'OU=Hosts,OU=Clusters,DC=corp,DC=example'
        & $ask $own @('2', '', 'AZL-NEW') | Should -BeExactly 'AZL-NEW|no'
        Get-HVChkText | Should -Match "WARN 'Hosts' cannot be used: $why\."
    }

    # Given an OU that is there now, whether or not task 9.2 took it as there already; an OU that is still to be made;
    # and one that task 9.2 took as there already and that is gone; When step 15 asks what the account at the console may
    # not do of what is missing; Then for an OU that is there the rights on that OU decide; for an OU to be made the right
    # to make units in its own place, the place above it in its path, and the rights that the new OU will have; and one that
    # is gone is never made anew; So that the rights are read on the object that Microsoft's tool writes to, not on the one
    # of an older answer; As measured by the answers and by the objects that were read.
    It 'S-FTHERE-4: who may make what is missing is judged by what the directory holds, on the object that is written to' {
        $plan = @{ Unit = "OU=AZL-NEW,$script:Place"; Place = 'OU=Elsewhere,DC=corp,DC=example'; UnitThere = $false }
        $script:AskedPlace = ''; $script:AskedUnit = ''; $script:Lacks = @()
        Mock Get-ChapterTwoRunningAccount { 'CORP\helper' }
        Mock Get-ChapterTwoRunningSid { 'S-1-5-21-7-7-7-1105' }
        Mock Get-RightsDirectoryLines { $script:AskedPlace = "$($Directory.unitPlace)"; @([pscustomobject]@{ Id = 'R-1'; Result = 'OK' }) }
        Mock Get-FormUnitLacks { $script:AskedUnit = "$Unit|$([bool]$Now.Unit)"; $script:Lacks }
        @(Get-FormDirectoryLacks -Plan $plan -Now @{ Unit = $true }).Count | Should -Be 0
        $script:AskedUnit | Should -Be "$($plan.Unit)|True"
        $script:Lacks = @('make an account in it')
        @(Get-FormDirectoryLacks -Plan $plan -Now @{ Unit = $true }) | Should -Be @('make an account in it')
        Should -Invoke Get-RightsDirectoryLines -Times 0 -Exactly
        @(Get-FormDirectoryLacks -Plan $plan -Now @{ Unit = $false }) | Should -Be @('make an account in it')
        "$script:AskedUnit|$script:AskedPlace" | Should -Be "$($plan.Unit)|False|$script:Place"
        $script:Lacks = @()
        @(Get-FormDirectoryLacks -Plan $plan -Now @{ Unit = $false }).Count | Should -Be 0
        $plan.UnitThere = $true
        @(Get-FormDirectoryLacks -Plan $plan -Now @{ Unit = $false }) | Should -Be @("make the unit $($plan.Unit)")
    }

    # Given the path of an account, and units whose names hold signs that a pattern would read (a star, a question mark,
    # brackets); When it is asked whether the account lies in the unit; Then the path is compared as text, without
    # regard to case: it lies in the unit only when it ends with a comma and the unit; So that an account elsewhere is
    # never read as inside the OU of the cluster; As measured by the answers.
    It 'S-FTHERE-5: whether an account lies in a unit is read from the text of its path, never as a pattern' {
        $unit = 'OU=AzureLocal,OU=Servers,DC=corp,DC=example'
        Test-ChapterTwoPathIn -Path "CN=lcm-deploy,$unit" -Unit $unit | Should -BeTrue
        Test-ChapterTwoPathIn -Path "CN=lcm-deploy,OU=Accounts,$($unit.ToLower())" -Unit $unit | Should -BeTrue
        Test-ChapterTwoPathIn -Path 'CN=lcm-deploy,OU=XAzureLocal,OU=Servers,DC=corp,DC=example' -Unit $unit | Should -BeFalse
        Test-ChapterTwoPathIn -Path $unit -Unit $unit | Should -BeFalse
        Test-ChapterTwoPathIn -Path 'CN=lcm-deploy,OU=Lab1,DC=corp,DC=example' -Unit 'OU=Lab[1-9],DC=corp,DC=example' | Should -BeFalse
        Test-ChapterTwoPathIn -Path 'CN=lcm-deploy,OU=Lab1,DC=corp,DC=example' -Unit 'OU=Lab?,DC=corp,DC=example' | Should -BeFalse
        Test-ChapterTwoPathIn -Path 'CN=lcm-deploy,OU=Lab[1-9],DC=corp,DC=example' -Unit 'OU=Lab[1-9],DC=corp,DC=example' | Should -BeTrue
        Test-ChapterTwoPathIn -Path "CN=lcm-deploy,$unit" -Unit '' | Should -BeFalse
    }

    # Given an OU made beforehand whose name breaks the rule of the name of a unit, one that holds an OU below it, and
    # one that holds neither OUs nor computers; When task 7.2 asks whether each can be the OU of the new cluster; Then
    # the first two are refused with the reason, before task 9.2 would take them without a question, and the third is
    # taken; So that the advice of a later line never leads back to an OU that cannot be used; As measured by the
    # reasons.
    It 'S-WHO-15: an OU made beforehand is refused when its name breaks the rule of a unit, or it holds OUs of its own' {
        Mock Get-ChapterTwoUnitPlaceDoubt { '' }
        Mock Get-ChapterTwoUnitComputers { @() }
        Mock Get-ChapterTwoUnitsBelow { if ("$Place" -like 'OU=Parent,*') { @("OU=Child,$Place") } else { @() } }
        Get-WhoUnitThereDoubt -Path "OU=A#B,$script:Place" | Should -Match '\Athe name of a unit has 1 to 64 characters'
        $below = "it holds 1 OU(s) below it: Microsoft's tool would block the policies from above for them too"
        Get-WhoUnitThereDoubt -Path "OU=Parent,$script:Place" | Should -Be $below
        Get-WhoUnitThereDoubt -Path "OU=AzureLocal,$script:Place" | Should -Be ''
    }

    # Given an OU made beforehand (task 7.2) in which somebody made another OU since; and one whose name breaks the rule
    # of a unit, in a file that an older version wrote; When task 9.3 and task 15.1 run; Then P-15 reads MISSING with the
    # OU below it, task 15.1 fails with the same reason, both send the person back to task 7.2 by its number, and
    # Microsoft's tool never runs; and the name stops task 15.1 as well; So that what was right when it was chosen is
    # never taken on trust when it is used; As measured by the line, the rows and the calls of the tool.
    It 'S-PTHERE-10: an OU that holds an OU of its own is refused in task 9.3 and in step 15 too, and is chosen again in task 7.2' {
        Set-ReviewFile -Made 'AZL-NEW' -Existing $true
        Set-ReviewDirectory
        $global:HVForm.Directory.Unit = $true
        $global:HVForm.Directory.Units = @("OU=Child,OU=AZL-NEW,$script:Place")
        $null = Invoke-HVChkRun
        $why = "OU=AZL-NEW,$script:Place cannot be used: it holds 1 OU(s) below it: Microsoft's tool would block the policies from above for them too. "
        $again = 'Choose the OU again in task 7.2, then task 9.2.'
        $line = "FAIL P-15 MISSING: the OU $($why)Microsoft wants an OU for each system: move them out, or: $again"
        Get-HVChkText | Should -Match ([regex]::Escape($line))
        $row = Get-ReviewRow
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Be "it could not be prepared: the unit $why$again Nothing is made"
        Set-ReviewFile -Made 'A\#B' -Existing $true
        $file = Read-ChapterTwoParameters
        $file.cluster.unit = 'A\#B'; $file.cluster.unitPath = "OU=A\#B,$script:Place"
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $file.cluster })
        $rule = 'cannot be used \(the name of a unit has 1 to 64 characters.*\)\. '
        (Get-ReviewRow).Detail | Should -Match "$rule$([regex]::Escape($again))"
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
    }

    # Given another OU of the name of the unit deeper in the same place; When task 9.3 runs for a new OU, for an OU that
    # is there with an account still to be made or a block still to be set, and for one that is prepared as a whole; Then
    # P-6 and P-17 read MISSING with the other OU, and the prepared one reads no reason, for step 15 makes nothing on it;
    # and the directory was asked by the name, in the place and in everything below it, as Microsoft's tool asks; So that
    # the person hears of it before step 15 stops; As measured by the lines and by the search.
    It 'S-PTHERE-12: another OU of the same name deeper in the place is said in task 9.3, while step 15 still has something to make' {
        $other = "OU=AZL-NEW,OU=Old,$script:Place"
        $said = [regex]::Escape("another OU of that name lies deeper in the same place ($other), and Microsoft's tool looks for the OU by its name")
        $global:HVWho.Below[$script:Place] = @("OU=AZL-NEW,$script:Place", $other)
        Set-ReviewFile
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match "FAIL P-6 MISSING: $said"
        $search = { $Filter -eq "Name -eq 'AZL-NEW'" -and $SearchScope -eq 'Subtree' -and $SearchBase -eq 'OU=Servers,DC=corp,DC=example' }
        Should -Invoke Get-ADOrganizationalUnit -ParameterFilter $search -Times 1 -Exactly
        Set-ReviewDirectory
        $global:HVForm.Directory.Unit = $true
        $global:HVForm.Directory.Namesakes = @($other)
        Set-ReviewFile -Existing $true
        $global:HVLines.Clear()
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match "FAIL P-17 MISSING: step 15 cannot prepare the OU: $said"
        Set-HVFormDirectoryThere
        $file = Read-ChapterTwoParameters
        $file.cluster | Add-Member -NotePropertyName accountExisting -NotePropertyValue $true -Force
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $file.cluster })
        foreach ($case in @(@{ Blocks = $false; Reads = "FAIL P-17 MISSING: step 15 cannot prepare the OU: $said" },
                @{ Blocks = $true; Reads = 'OK P-17 the three rights of the account are there' })) {
            $global:HVForm.Directory.Blocks = $case.Blocks
            $global:HVLines.Clear()
            $null = Invoke-HVChkRun
            Get-HVChkText | Should -Match $case.Reads
        }
    }

    # Given OUs whose names hold signs that a path writes in another way (a comma, a plus, a number sign, a space at the
    # end, a line break), and one whose name holds none; When task 7.2 judges them and task 9.2 lists them; Then the rule
    # is asked of the name as the directory has it, those names are refused and named as they are, and the name that
    # passes gives its own path back when it is put into its place; So that the name the rule judged is the name that
    # task 9.2 keeps and Azure gets; As measured by the names, the places, the reasons and the list.
    It 'S-WHO-16: the name that the rule judges is the name that the directory has, and the one that task 9.2 keeps' {
        $names = [ordered]@{ 'A\,B' = 'A,B'; 'A\+B' = 'A+B'; '\#A' = '#A'; 'A\\B' = 'A\B'; 'Lab\ ' = 'Lab '; 'A\0AB' = "A`nB" }
        Mock Get-ChapterTwoUnitPlaceDoubt { '' }
        Mock Get-ChapterTwoUnitComputers { @() }
        Mock Get-ChapterTwoUnitsBelow { @() }
        foreach ($written in $names.Keys) {
            $path = "OU=$written,$script:Place"
            Get-ChapterTwoUnitName -Path $path | Should -BeExactly $names[$written]
            Get-ChapterTwoPlaceAbove -Path $path | Should -BeExactly $script:Place
            Get-WhoUnitThereDoubt -Path $path | Should -Match '\Athe name of a unit has '
        }
        Get-WhoUnitThereDoubt -Path "OU=AZL (new),$script:Place" | Should -Be ''
        "OU=$(Get-ChapterTwoUnitName -Path "OU=AZL (new),$script:Place"),$script:Place" | Should -BeExactly "OU=AZL (new),$script:Place"
        Mock Read-Choice { 1 }
        $kind = Read-WhoUnitKind -Path "OU=A\,B,$script:Place"
        "$($kind.Unit)|$($kind.Place)" | Should -BeExactly "A,B|$script:Place"
        Mock Get-ChapterTwoUnitsBelow { if ($Place -eq $script:Place) { @("OU=A\+B,$Place", "OU=AZL (new),$Place") } else { @() } }
        (Get-ParametersUnitsThere -Place $script:Place).Free | Should -Be @('AZL (new)')
        Get-HVChkText | Should -Match 'INFO Not offered, .* could not be read: A\+B\.'
    }
}
