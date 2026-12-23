# Step 16 of chapter 2 for real, part 17 (S-ACROSS-75, -77 and -84): what the record of a move that was cut off holds is said and
# taken over, and each line names the nodes that were not asked, from the fourth review of 23 December 2026. The stand-ins:
# Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: what the entry of a move that was cut off holds' {
    BeforeEach { Reset-Across }

    # Given APP-VM-01 runs again on AZL-N1 with a new role that has the defaults, and a part of its copy is left; When the scan
    # reads that move; Then what the role lacks of the old one is said before the question whether the move is settled, and
    # stands in the record after a yes; So that whoever closes the entry knows what only it still held; As measured by what was
    # said when the question came, and by the record.
    It 'S-ACROSS-75: what the old cluster role carried is said before the question that closes the entry' {
        Set-HVAcrossCutOff
        $global:HVAcross.Mark = @()
        $row = $global:HVAcross.Rows[0]
        $row.state = 'Running'; $row.running = $true; $row.clustered = $true
        $global:HVAcross.Roles['AZL-OLD'][$script:One] = 'APP-VM-01'
        Mock Read-YesNo { $global:HVAcross.Before = Get-HVAcrossText; $true } -ParameterFilter { $Question -like 'Is the move of APP-VM-01*' }
        $null = Invoke-HVAcrossRun
        $set = 'o be set again on its role by hand: priority High \(3000\), preferred owners AZL-N2'
        $global:HVAcross.Before | Should -Match "a part of its copy lies in .*INFO T$set\."
        @(Get-HVAcrossRecord)[0].result | Should -Match "^cut off; settled by an answer: It is on AZL-N1 now: a part of its copy lies in [^;]*; t$set$"
    }

    # Given two moves of APP-VM-01 that were cut off, as version 2.7.0 noted them: the first one of a VM that ran with the role
    # PAYROLL, the second one, to another volume, of a VM that is off and has no role; When the next run moves the VM, and When it does not; Then the new
    # role is named PAYROLL, the start says that the VM ran until the first move was cut off, and without the move the role is
    # offered back under that name; So that the second entry does not hide what the first one holds; As measured by the
    # changes, the questions and the line of the VM.
    It 'S-ACROSS-77: of two moves that were cut off, each fact is taken from the entry that holds it' {
        $first = New-HVAcrossStarted
        $second = New-HVAcrossStarted -StartedAt '2026-12-20T12:00:00Z'
        $first.role = 'PAYROLL'; $second.role = ''; $second.state = 'Off'
        $first.Remove('group'); $second.Remove('group')
        $second.toFolder = 'C:\ClusterStorage\UserStorage_2\APP-VM-01'
        foreach ($moves in $true, $false) {
            Reset-Across
            Set-HVAcrossCutOff -NoFiles
            Save-HVAcrossMoves -Moves @($first, $second)
            $global:HVAcross.Folders["AZN-01 $($second.toFolder)"] = @('APP-VM-01.vhdx')
            $answers = @('', '', 'y', 'y', 'y', 'n', '')
            if (-not $moves) { $answers = @('', '', 'y', 'n', 'y') }
            $null = Invoke-HVAcrossRun -Answers $answers
            $on = 'AZL-OLD'
            if ($moves) { $on = 'AZL-NEW' }
            @($global:HVAcross.Calls | Where-Object { $_ -like 'role-on *' }) | Should -Be @("role-on $on PAYROLL")
            $off = 'it is still off: it ran until the run of 2026-12-20T10:00:00Z was cut off'
            Get-HVAcrossText | Should -Match "INFO APP-VM-01 \(now on [^)]*\): .*$off"
            Get-HVAcrossText | Should -Match 'its role was removed by the run of 2026-12-20T10:00:00Z, which was cut off'
            $asked = 'APP-VM-01 ran until the move of 2026-12-20T10:00:00Z was cut off: start it on AZN-01 of AZL-NEW now\?'
            ((Get-HVAcrossAsked) -match $asked) | Should -Be $moves
            @(Get-HVAcrossRecord)[-1].state | Should -BeExactly $(if ($moves) { 'Running' } else { 'Off' })
        }
    }
}

Describe 'Step 16: each line says which nodes were not asked' {
    BeforeEach { Reset-Across }

    # Given a node falls silent before the check of a VM whose move was cut off, or right after the copy of a VM, or was silent all
    # the time; When its role is offered back, when task V.3 is read back, and when the VM has moved; Then the question, the
    # line of the task, and the line of the VM and its entry in the record name that node; So that nobody reads "it is there" as
    # "it is only there"; As measured by the question, the lines and the record.
    It 'S-ACROSS-84: the question that gives the care back, a failed read-back and the last line name a node that was not asked' {
        Set-HVAcrossCutOff
        Set-HVAcrossState -Node 'AZL-N2' -State 'Paused'
        Mock Get-ClusterNodeNow { $global:HVAcross.Mute = @('AZL-N2'); '' }
        $null = Invoke-HVAcrossRun -Answers '', 'y', 'n'
        $dark = 'AZL-N2 is not known \(its cluster shows it as paused\)'
        Get-HVAcrossAsked | Should -Match "Put APP-VM-01 back under the care of AZL-OLD\?"
        Get-HVAcrossAsked | Should -Match "whether it is on ${dark}: one VM must never run twice\."
        Get-HVAcrossText | Should -Match 'INFO APP-VM-01 \(now on AZL-N1\): not moved: .*; not looked at: AZL-N2 \(its cluster shows it as paused\)'
        Reset-Across
        Mock Get-ClusterNodeNow { '' }
        Mock Invoke-MoveCopySteps { Invoke-HVAcrossCopy -Plan $Plan -Cfg $Cfg; $global:HVAcross.Mute = @('AZL-N2') }
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y'
        Get-HVAcrossText | Should -Match 'FAIL Task V\.3 Move by copy failed: .*: APP-VM-01 is on AZN-01; not asked: AZL-N2 \(no answer\)'
        Get-HVAcrossResults | Should -BeExactly 'started'
        Reset-Across
        Mock Invoke-MoveCopySteps { Invoke-HVAcrossCopy -Plan $Plan -Cfg $Cfg }
        Set-HVAcrossState -Node 'AZL-N2' -State 'Paused'
        $global:HVAcross.Mute = @('AZL-N2')
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', ''
        Get-HVAcrossText | Should -Match 'INFO APP-VM-01 \(now on AZN-01\): moved by copy .*; not looked at: AZL-N2 \(its cluster shows it as paused\)'
        Get-HVAcrossResults | Should -Match '^moved by copy .*; not looked at: AZL-N2 \(its cluster shows it as paused\)$'
    }
}
