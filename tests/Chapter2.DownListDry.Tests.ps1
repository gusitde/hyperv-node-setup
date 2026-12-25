# What the list of step 17 says of a task that is a dry run in this version (AzureLocalCluster/Down/ListText.ps1, ListStep.ps1, Join/More.ps1;
# S-DOWN-17). The old cluster, Azure, the directory and DNS are stand-ins (Helpers/Extra.DownWorld.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # One run of the tasks 17.1 and 17.3: its lines, and the table as the console shows it.
    function script:Invoke-DryRun {
        $global:HVLines.Clear(); $global:HVConsole.Clear()
        $script:DryRow = @((Invoke-HVEntryRun -Key 17 -Ids '17.1', '17.3').Rows | Where-Object { $_.Id -eq '17.3' })[0]
        $script:DrySaid = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $script:DryTable = $global:HVConsole -join "`n"
    }
    $script:Warn = 'WARN Dry run in this version: task 17\.5, 17\.7, 17\.8\. The wizard removes nothing of this list\. It is for the people who run Azure, ' +
        'the directory and the DNS: they take each thing away once nobody needs the old cluster any more\.'
    $script:OldAccount = @{ Plan = @{ name = 'AZN-02' }; Account = $true; Problems = @{}; Cluster = @{ Problems = @{} } }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDown -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The list of step 17 in a version that removes nothing' {
    BeforeEach { Initialize-HVDownList }

    # Given tasks 17.5, 17.7 and 17.8 are a dry run in this version; When task 17.3 shows the list; Then each row that one of them is for says
    # so, a WARN below the table names the three tasks and says that the wizard removes nothing, and line N-10 of step 18 sends to a person;
    # and Given a thing of the list is gone already; Then the WARN does not name its task; and Given these tasks are real; Then the rows say
    # which task removes the thing, no such WARN comes, and N-10 names task 17.8; So that nobody believes that the wizard takes a record or
    # an account away that still stands; As measured by the table, the lines and the advice.
    It 'S-DOWN-17: a task that is a dry run is named as one, in the rows, below the table and in the advice of step 18' {
        Invoke-DryRun
        $script:DryRow.Result | Should -Be 'OK' -Because $script:DrySaid
        $script:DrySaid | Should -Match $script:Warn
        $script:DryTable | Should -Match '3 x Machine record AZL-N1, AZL-N2, AZL-N3 +resource group rg-azl-old +for task 17\.7 \(dry run\)'
        $script:DryTable | Should -Match 'Cluster record AZL-OLD +resource group rg-azl-old +for task 17\.5 \(dry run\)'
        $script:DryTable | Should -Not -Match 'removed by task|ended by task'
        $line = Get-JoinAccountLine -Join $script:OldAccount
        "$($line.Result) $($line.Do)" | Should -Be 'MISSING A person who knows it removes it from the directory, once nobody needs it any more.'
        $gone = [pscustomobject]@{ says = 'remove'; task = '17.7'; goneAt = '2026-12-20 10:00:00' }
        foreach ($case in @(@(@($gone, [pscustomobject]@{ says = 'remove'; task = '17.5'; goneAt = '' }), 1), @(@($gone), 0))) {
            $global:HVLines.Clear()
            Write-DownListDry -Entries $case[0]
            @(Get-HVLineMatch 'Dry run in this version').Count | Should -Be $case[1]
            @(Get-HVLineMatch 'task 17\.7').Count | Should -Be 0 -Because 'nobody has to take away what is gone'
        }

        Mock Test-ChapterTwoTaskReal { $true } -ParameterFilter { $Id -in '17.5', '17.7', '17.8' }
        Invoke-DryRun
        $script:DrySaid | Should -Not -Match 'Dry run in this version'
        $script:DryTable | Should -Match '3 x Machine record AZL-N1, AZL-N2, AZL-N3 +resource group rg-azl-old +removed by task 17\.7'
        $script:DryTable | Should -Match 'Cluster record AZL-OLD +resource group rg-azl-old +ended by task 17\.5'
        (Get-JoinAccountLine -Join $script:OldAccount).Do | Should -Match '\ATask 17\.8 removes the accounts that an old cluster left\.'
    }
}
