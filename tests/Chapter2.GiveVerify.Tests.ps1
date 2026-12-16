# Entry 21 of chapter 2, step 21.8 for real: record and verify (S-GREC-1 to S-GREC-4). The step shows the record of
# what entry 21 made and gave, and then reads every right of the person who does the work again, in Azure and in
# Active Directory: from the systems themselves, not from the record. It changes nothing and asks nothing. The
# stand-in: Helpers/Extra.Give.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Helper = 'helper@partner.example'
    function script:Get-RecText { return ($global:HVConsole -join "`n") }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Entry 21, step 21.8: the record is shown and every right is read again' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVGiveMocks
        Install-HVDirectoryRightsMocks
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-544', 'S-1-5-21-1-2-3-512') }
    }

    # Given steps 21.5 and 21.6 gave the roles and the right in this run; When step 21.8 runs; Then it shows the
    # record, each thing under where it holds and to whom it went, and reads all nine rights again as held; So that
    # the giving is validated from the systems themselves, and the administrator sees what can be taken back; As
    # measured by the lines of the record, the nine lines, the row, and no change by this step.
    It 'S-GREC-1: after the giving, the record is shown and all nine rights read as held; the step changes nothing' {
        Set-HVGiveFile
        $run = Invoke-HVGrantRun -Answers @('', $script:Helper, 'CORP\helper') -Ids '21.1', '21.5', '21.6', '21.8'
        $run.Exit | Should -Be 0
        $run.Rows[3].Result | Should -Be 'OK'
        $run.Rows[3].Detail | Should -Be '9 of 9 lines are OK; the record names 9 thing(s)'
        $text = Get-RecText
        @($global:HVLines | Where-Object { $_ -eq 'INFO The record names 9 thing(s) that this wizard made or gave:' }).Count | Should -Be 1
        $where = 'resource group rg-azl-old of the subscription Production \(11111111-1111-1111-1111-111111111111\), to'
        ($text -replace '\s+', ' ') | Should -Match "$where helper@partner\.example:"
        $text | Should -Match '(?m)^\s+\d{4}-\d\d-\d\d \d\d:\d\d  role: Key Vault Secrets Officer$'
        ($text -replace '\s+', ' ') | Should -Match 'OU=Servers,DC=corp,DC=example, to CORP\\helper:'
        $text | Should -Match '(?m)^\s+\d{4}-\d\d-\d\d \d\d:\d\d  directory right: Make units in the place that was named$'
        @($global:HVLines | Where-Object { $_ -eq 'INFO Every right of helper@partner.example and of CORP\helper is read again.' }).Count | Should -Be 1
        $text | Should -Match '(?m)^R-1\s+Make units in the place that was named\s+OK\s*$'
        @($global:HVWho.Changes).Count | Should -Be 9
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given nothing was given; When step 21.8 runs; Then it says that the record names nothing, and every right reads
    # as missing with what gives it; So that an empty record is never taken for rights that are there; As measured by
    # the line about the record, the row GAPS and the exit code 1.
    It 'S-GREC-2: with nothing given the record names nothing, and the nine rights read as missing: the row reads GAPS' {
        Set-HVGiveFile
        $run = Invoke-HVGrantRun -Answers @('') -Ids '21.1', '21.8'
        $run.Exit | Should -Be 1
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '0 of 9 lines are OK; MISSING: Z-1, Z-2, Z-3, Z-4, Z-5, Z-6, Z-7, Z-8, R-1; the record names 0 thing(s)'
        $empty = 'INFO The record *HyperV-Node.rights-given.json names nothing: this wizard has given nothing here.'
        @($global:HVLines | Where-Object { $_ -like $empty }).Count | Should -Be 1
        $said = 'FAIL R-1 MISSING: the access list of OU=Servers,DC=corp,DC=example does not allow it to the account\. Step 21\.6 of this entry gives it\.'
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match $said
    }

    # Given Azure does not answer; When step 21.8 reads again; Then the eight lines about Azure are NOT CHECKED and the
    # line about Active Directory is still read; So that a failed read is never a yes; As measured by the row.
    It 'S-GREC-3: when Azure does not answer, its eight lines are NOT CHECKED and the line of the directory is still read' {
        Set-HVGiveFile
        Add-HVDirectoryAllow -Path 'OU=Servers,DC=corp,DC=example' -Sid 'SID-helper' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        $global:HVWho.RolesUnread = $true
        $run = Invoke-HVGrantRun -Answers @('') -Ids '21.1', '21.8'
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '1 of 9 lines are OK; NOT CHECKED: Z-1, Z-2, Z-3, Z-4, Z-5, Z-6, Z-7, Z-8; the record names 0 thing(s)'
    }

    # Given step 21.1 did not run; When step 21.8 comes up; Then it is left out with the reason; and the entry names
    # step 21.8 among its real steps, and says of it that it reads; So that nobody takes a dry step for a real one; As
    # measured by the row, the head and the list of the entry.
    It 'S-GREC-4: without step 21.1 the step is left out with the reason; the entry names it as real, and as a step that reads' {
        Set-HVGiveFile
        Set-HVCanAsk $false
        $run = Invoke-HVGrantRun -Answers @() -Ids '21.1', '21.8'
        $run.Rows[1].Result | Should -Be 'SKIP'
        $run.Rows[1].Detail | Should -Be 'step 21.1 did not run this time: it signs in to Azure and reads the two accounts'
        $global:HVLines.Clear()
        $null = Invoke-ChapterTwoEntry -Key 21
        $real = '^WARN IN THIS VERSION steps 21\.1, 21\.2, 21\.4, 21\.5, 21\.6 and 21\.8 do their work for real, each after its own questions\.'
        @(Get-HVLineMatch $real).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO 21.8 Record and verify (real in this version): it reads' }).Count | Should -Be 1
    }
}
