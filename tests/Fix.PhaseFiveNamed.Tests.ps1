# Step 5 is named like the other steps: the texts outside step 5 that name the steps
# name step 5 too. The line of a session that cannot ask says that -Phase takes 1 to 5; the end of step 1 points to step 5 instead
# of saying that the wizard does not move; the WARN at the start about the folder of the wizard, and the help of the launcher, name
# step 5 among what does not start from such a folder. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Copy = 'Copy the folder from the zip again to C:\Program Files\HyperV-Node-Setup and start the wizard there. Take a saved file ' +
        'along only after you have read it.'
    $script:Then = 'step 1, step 2, step 5, the RAID page, "Prepare the test VM for a move" and the steps of chapter 2 that change ' +
        'something (7, 8, 11, 13 to 16, 18) do not start from it. ' + $script:Copy
}
AfterAll { Restore-HVEnvironment }

Describe 'a session that cannot ask names the steps that -Phase takes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlowMove
    }
    AfterAll { Remove-HVExtraFlow }
    It 'the INFO line says 1 to 5, the same range as the launcher' {
        Set-HVCanAsk $false
        Set-HVFakeCode 'Invoke-PhaseSetup' 1
        $null = Invoke-HyperVNode -Bound @{}
        $want = '^INFO This session cannot ask: the first page is left out, and step 1 shows its dry run\. -Phase 1 to 5 names another step\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVConsoleMatch '1 to 4').Count | Should -Be 0
    }
}

Describe 'the end of step 1 points to step 5' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
    }
    It 'the NEXT section names step 5 and how it is chosen, and never says that the wizard does not move' {
        Write-NextSteps ([pscustomobject]@{ VMName = 'VM01'; Source = 'questions' })
        $want = '^INFO Step 5 moves VMs between the cluster and this server; its number is typed on the first page\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVConsoleMatch 'not done by this wizard').Count | Should -Be 0
        (Get-HVLineMatch '^INFO ').Count | Should -Be 4
    }
}

Describe 'the WARN at the start about the folder of the wizard names step 5' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }
    It 'others may write to the folder: the WARN says that step 1, step 2, step 5 and the preparation do not start from it' {
        $global:HVWorld.OpenWriters = @('BUILTIN\Users may write to the folder itself')
        Write-OpenFolderWarning
        $want = 'WARN Accounts other than the administrators group, the system and the account that runs the wizard can change the folder ' +
            "of the wizard ($(Get-ScriptFolder)): BUILTIN\Users may write to the folder itself. What is saved in this folder steers the next " +
            "run, so $script:Then"
        @($global:HVLines | Where-Object { $_ -ceq $want }).Count | Should -Be 1
    }
    It 'the folder is on a file share: the WARN of the place says the same' {
        Mock Get-ScriptFolder { '\\fs01\tools\HyperV-Node-Setup' }
        Write-OpenFolderWarning
        $want = 'WARN The folder of the wizard (\\fs01\tools\HyperV-Node-Setup) is on a file share. The wizard changes a server only when ' +
            "it is started from a folder on the server's own disk, so $script:Then"
        @($global:HVLines | Where-Object { $_ -ceq $want }).Count | Should -Be 1
    }
    It 'what the WARN says is true: step 5 does not start from such a folder' {
        $global:HVWorld.OpenWriters = @('BUILTIN\Users may write to the folder itself')
        Stop-AtOpenFolder -What 'Step 5' | Should -BeTrue
        (Get-HVLineMatch '^FAIL Step 5 is not started: ').Count | Should -Be 1
    }
}

Describe 'the help of the launcher names step 5 among what does not start from an open folder' {
    It 'the comment help says that step 1, step 2, step 5 and the preparation do not start from such a folder' {
        $path = Join-Path $global:HVRoot 'Setup-HyperVNode.ps1'
        $help = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null).GetHelpContent()
        $help.Description | Should -Match ('Step 1, step 2, step 5, the RAID page, "Prepare\s+the test VM"\s+and the steps of ' +
            'chapter 2 that change something\s+do not start from such a folder\.')
    }
}
