# Step 15 of chapter 2, task 15.1 with a unit and a deployment account that a customer made beforehand (S-FTHERE-1),
# on the owner's word of 21 December 2026: what is there is completed with Microsoft's tool and never made anew; the
# password of an account that is there is typed once and stays; a unit that serves other machines is never touched.
# The stand-in is Helpers/Extra.Form.ps1: no test reaches a real directory. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Deploy = 'Deploy-Account-Pw-9$'
    function script:Invoke-FormRun {
        param([string[]]$Ids, [string[]]$Answers = @(), [string[]]$Typed = @())
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $Typed
        return (Invoke-HVEntryRun -Key 15 -Ids $Ids -Answers $Answers)
    }
    function script:Get-FormRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Get-FormAll {
        $all = @($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts) + @($global:HVForm.Prompts)
        return (($all -join "`n") -replace '\s+', ' ')
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15, task 15.1: a unit and an account that were made beforehand' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
    }

    # Given the unit and the account there, the account without its rights on the unit; When task 15.1 runs; Then its
    # question says Complete, the password is asked once, Microsoft's tool runs once and the account keeps its password;
    # and when the unit holds computer accounts, the task stops before its question and the tool never runs; So that what
    # a customer prepared is completed and never made anew, and an OU that serves other machines is never touched; As
    # measured by the question, the prompts, the calls, the password and the rows.
    It 'S-FTHERE-1: an account that is there is asked its password once and kept; a unit with computers in it is never completed' {
        Set-HVFormDirectoryThere
        $global:HVForm.Directory.Rights = 0
        $run = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy
        (Get-FormRow $run '15.1').Result | Should -Be 'OK'
        (Get-FormRow $run '15.1').Detail | Should -Be 'the unit and the account are there (completed now); the three rights on the unit; password taken'
        @($global:HVForm.Prompts) | Should -Be @('  Password of azl-new-deploy (it is not shown)')
        @($global:HVForm.Directory.Calls).Count | Should -Be 1
        $global:HVForm.Directory.Password | Should -Be $script:Deploy
        $all = Get-FormAll
        $all | Should -Match 'Complete the unit of AZL-NEW and its deployment account azl-new-deploy\?'
        $all | Should -Match 'What is there stays, and the password of an account that is there is not changed\.'
        Set-HVForm
        Set-HVFormDirectoryThere
        $global:HVForm.Directory.Rights = 0
        $global:HVForm.Directory.Computers = @('SQL-01', 'SQL-02')
        $stop = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy
        (Get-FormRow $stop '15.1').Result | Should -Be 'FAIL'
        (Get-FormRow $stop '15.1').Detail | Should -Match 'holds 2 computer account\(s\), like SQL-01, SQL-02: Microsoft''s tool would change their policies'
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
    }
}
