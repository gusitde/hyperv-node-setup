# What was made beforehand, after the second review of release 2.6.0 (S-PTHERE-9, S-FTHERE-4, S-FTHERE-5, S-WHO-15):
# the OU of task 9.2 must match the answer of task 7.2, in task 9.3 and in step 15; who may make what is missing is
# judged by what the directory holds; a path is compared as text, never as a pattern; and an OU made beforehand is
# refused when its name breaks the rule of a unit or it holds OUs of its own. No test reaches a real directory.
# Fictional names only. ASCII only.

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
}
AfterAll {
    Remove-Variable -Name HVWho, HVKnown, HVPlan -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'What was made beforehand: the fixes of the second review' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools
    }

    # Given task 7.2 was answered again after task 9.2: it now names the OU AzureLocal as made beforehand, while task
    # 9.2 still holds a new OU AZL-NEW; or it names another place than the one the OU of task 9.2 lies in; When task
    # 9.3 reads the file, and when step 15 plans what it makes; Then line P-1 reads MISSING with the two answers and
    # every other line is NOT CHECKED, and step 15 stops with the same sentence and makes nothing; and answers that
    # match raise nothing; So that no report reads OK, and nothing is made, on an answer that was replaced; As measured
    # by the lines, the row and the sentence.
    It 'S-PTHERE-9: an OU of task 9.2 that does not match task 7.2 stops task 9.3 and step 15; nothing is read or made on it' {
        Set-ReviewFile -Made 'AzureLocal'
        $said = "task 7.2 took the OU OU=AzureLocal,$script:Place as made beforehand, and task 9.2 the OU OU=AZL-NEW,$script:Place"
        $run = Invoke-HVChkRun
        $run.Rows[0].Detail | Should -Match 'MISSING: P-1'
        $text = Get-HVChkText
        $text | Should -Match "FAIL P-1 MISSING: $([regex]::Escape($said)): task 7\.2 was answered after task 9\.2: choose task 9\.2 again"
        $text | Should -Match 'WARN P-8 NOT CHECKED: a value of the file cannot be used \(P-1\)'
        $text | Should -Not -Match 'OK P-6 |OK P-15 '
        $plan = Get-FormDirectoryPlan
        Get-FormDirectoryStop -Plan $plan -Now @{ Unit = $true; Account = $false } | Should -Match "\A$([regex]::Escape($said)): "
        # the place of task 7.2 changed: the OU of task 9.2 does not lie in it any more
        Set-ReviewFile -MadePlace 'OU=Clusters,DC=corp,DC=example'
        $moved = "the OU OU=AZL-NEW,$script:Place of task 9.2 does not lie in the place OU=Clusters,DC=corp,DC=example of task 7.2"
        (Get-ChapterTwoUnitMismatch -File (Read-ChapterTwoParameters)) | Should -Match "\A$([regex]::Escape($moved)): "
        # answers that match: a new OU in the place of task 7.2, and the OU made beforehand that task 9.2 took as there
        Set-ReviewFile
        (Get-ChapterTwoUnitMismatch -File (Read-ChapterTwoParameters)) | Should -Be ''
        Set-ReviewFile -Made 'azl-new' -Existing $true
        (Get-ChapterTwoUnitMismatch -File (Read-ChapterTwoParameters)) | Should -Be ''
    }

    # Given an OU that is there now, whether or not task 9.2 took it as there already; and an OU that is still to be
    # made; When step 15 asks whether the account at the console may make what is missing; Then an OU that is there is
    # completed by a domain administrator only, and for an OU to be made the right to make units is read in its own
    # place, the place above it in its path; So that what the directory holds decides, not an older answer; As
    # measured by the answers and by the place that was read.
    It 'S-FTHERE-4: who may make what is missing is judged by what the directory holds, in the place of the unit itself' {
        $plan = @{ Unit = "OU=AZL-NEW,$script:Place"; Place = 'OU=Elsewhere,DC=corp,DC=example'; UnitThere = $false }
        $script:AskedPlace = ''
        Mock Get-ChapterTwoRunningAccount { 'CORP\helper' }
        Mock Get-ChapterTwoRunningSid { 'S-1-5-21-7-7-7-1105' }
        Mock Get-RightsDirectoryLines { $script:AskedPlace = "$($Directory.unitPlace)"; @([pscustomobject]@{ Id = 'R-1'; Result = 'OK' }) }
        Mock Test-ChapterTwoRunningAdmin { $false }
        Test-FormDirectoryMayMake -Plan $plan -Now @{ Unit = $true } | Should -BeFalse
        Should -Invoke Get-RightsDirectoryLines -Times 0 -Exactly
        Test-FormDirectoryMayMake -Plan $plan -Now @{ Unit = $false } | Should -BeTrue
        $script:AskedPlace | Should -Be $script:Place
        Mock Test-ChapterTwoRunningAdmin { $true }
        Test-FormDirectoryMayMake -Plan $plan -Now @{ Unit = $true } | Should -BeTrue
        $plan.UnitThere = $true
        Mock Test-ChapterTwoRunningAdmin { $false }
        Test-FormDirectoryMayMake -Plan $plan -Now @{ Unit = $false } | Should -BeFalse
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
}
