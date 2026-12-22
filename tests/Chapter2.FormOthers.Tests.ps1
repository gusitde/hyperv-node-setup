# Step 15 of chapter 2 and what others do in the directory at the same time (S-FTHERE-17, S-PTHERE-17): what changes between
# the question of task 15.1 and its work stops the work, and the other accounts in a unit that is taken are said. The stand-in is
# Helpers/Extra.Form.ps1: no test reaches a real directory. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Deploy = 'Deploy-Account-Pw-9$'
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    $script:Unit = "OU=AZL-NEW,$($script:Place)"
    function script:Invoke-Task15x1 {
        param([string[]]$Answers = @(), [string[]]$Typed = @())
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $Typed
        return @((Invoke-HVEntryRun -Key 15 -Ids '15.1' -Answers $Answers).Rows | Where-Object { $_.Id -eq '15.1' })[0]
    }
    function script:Get-Shown { return ((@($global:HVLines) + @($global:HVConsole)) -join ' ') -replace '\s+', ' ' }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Task 15.1 beside others who work in the same directory' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVDirectoryRightsMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        $global:HVForm.Directory.Groups = @('S-1-5-21-1-2-3-512')
        Install-HVFormDirectoryMocks -RealMay
        Install-HVFormAzureMocks
    }

    # Given a unit that is free when task 15.1 asks its question, or a person who holds the rights on it then; When a computer is put
    # into the unit after the yes, or the rights are taken away after a first try that failed; Then the task fails with the reason and
    # Microsoft's tool does not run, or does not run again; So that nothing is made on what was true a minute ago; As measured by the
    # row, the calls of the tool and the questions for the password.
    It 'S-FTHERE-17: what changes in the directory after the question stops the work' {
        $global:HVForm.Directory.Unit = $true
        $script:Reads = 0
        Mock Get-ChapterTwoUnitComputers { $script:Reads++; if ($script:Reads -gt 1) { 'SRV-9' } }
        $busy = Invoke-Task15x1 -Answers 'y', '' -Typed $script:Deploy, $script:Deploy
        "$($busy.Result): $($busy.Detail)" | Should -Match "\AFAIL: the unit $($script:Unit) cannot be used: .*SRV-9.*Nothing is made\z"
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
        @($global:HVForm.Prompts).Count | Should -Be 0

        Set-HVForm
        Set-HVDirectoryRights
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-admin' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        Set-HVFormHanded
        $global:HVForm.Directory.ToolFailsOnce = 'The server is not operational'
        Mock Get-ChapterTwoUnitComputers { }
        Mock Write-FormDirectoryHelp { $global:HVForm.Directory.Rules = @() }
        $gone = Invoke-Task15x1 -Answers 'y', 'r', '' -Typed $script:Deploy, $script:Deploy, $script:Deploy, $script:Deploy
        $gone.Result | Should -Be 'FAIL'
        $gone.Detail | Should -Match 'is there and not whole yet, and your account may not make an account in it: a domain administrator, or'
        @($global:HVForm.Directory.Calls).Count | Should -Be 1
    }

    # Given a unit that is there already, does not block the policies from above, and holds accounts of other people; When task 9.3
    # reads it and task 15.1 asks its question; Then line P-15 stays OK and says how many there are, and the head of the task says that
    # the policies from above stop for them too; and a unit that blocks them already is said without a number; So that nobody changes
    # the accounts of others unknowingly; As measured by the line and the head.
    It 'S-PTHERE-17: the other accounts in an OU that is taken are counted, and what it means for them is said' {
        Mock Test-ChapterTwoNeverExpires { $true }
        $world = $global:HVForm.Directory
        $world.Unit = $true
        $world.Users = @('azl-new-deploy', 'svc-backup', 'svc-print')
        $line = { Get-CheckPreparedUnitLine -Unit $script:Unit -Now (Get-PreparedState -Unit $script:Unit -Account 'azl-new-deploy') -Again 'x' }
        $free = "the OU $($script:Unit) is there, and holds no computer account and no OU"
        $read = & $line
        $read.Result | Should -Be 'OK'
        $read.Found | Should -Be "$free. It holds 2 other user account(s): step 15 blocks the policies from above on the OU, for them too"
        $null = Invoke-Task15x1 -Answers 'n'
        Get-Shown | Should -Match 'The unit holds 2 other user account\(s\): the policies from above stop for them too\.'

        $world.Blocks = $true
        (& $line).Found | Should -Be $free
        $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVPrompts.Clear()
        $null = Invoke-Task15x1 -Answers 'n'
        Get-Shown | Should -Match ([regex]::Escape($script:Unit))
        Get-Shown | Should -Not -Match 'other user account'
        $world.Blocks = $false
        $world.Users = @('azl-new-deploy')
        (& $line).Found | Should -Be $free
    }
}
