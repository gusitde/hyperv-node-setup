# Step 16 of chapter 2 for real, part 4 (S-ACROSS-19 to S-ACROSS-23): the rules for production VMs that the owner set
# on 21 December 2026. A VM that ran must run and answer again; a VM that was off is started only after a yes; the old
# disk files are deleted only after the typed word yes, once the VM was seen where it should be; every question that
# changes, turns off or deletes something does nothing on Enter; and the folders of a VM that are left empty go only
# with its files. The stand-ins: Helpers/Extra.Across.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Disk1 = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    function script:Get-AcrossVm { param([string]$Name) return @($global:HVAcross.Rows | Where-Object { $_.name -eq $Name })[0] }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    function script:Get-AcrossDeletes { return @($global:HVAcross.Calls | Where-Object { "$_" -like 'delete *' }) }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: production VMs are seen working, and nothing is deleted without a yes' {
    BeforeEach { Reset-Across }

    # Given APP-VM-01 answered (heartbeat) before its move; When after the move it runs on AZN-01 but does not answer,
    # or does not run at all; Then task V.5 fails with that sentence, task V.7 is not asked, the old disk file stays and
    # is named in the line of the VM and in the record, and the VM counts as failed; So that no production VM is
    # reported as moved while it is down; As measured by the row of task 16.4, the lines, the questions, the deletes and
    # the entry of the record.
    It 'S-ACROSS-19: a VM that ran must run and answer again after its move, else task V.5 fails and its old disk files stay' {
        $global:HVAcross.Silent = @('APP-VM-01')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-AcrossText
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'FAIL'
        $text | Should -Match ('APP-VM-01 runs on AZN-01, but it does not answer \(heartbeat NoContact; before the move: OkApplicationsHealthy\): ' +
            'look at its screen')
        Get-AcrossAsked | Should -Not -Match 'Delete the old disk files of APP-VM-01'
        @(Get-AcrossDeletes).Count | Should -Be 0
        $entry = @(Get-HVAcrossRecord)[0]
        @($entry.kept) | Should -Be @($script:Disk1)
        "$($entry.result)" | Should -Match "task V\.5 failed: .*; its old disk files stay on AZL-N1: $([regex]::Escape($script:Disk1))\z"
        Reset-Across
        $global:HVAcross.StaysOff = @('APP-VM-01')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'FAIL'
        Get-AcrossText | Should -Match 'APP-VM-01 was Running before the move and is Off on AZN-01 now'
        @(Get-AcrossDeletes).Count | Should -Be 0
    }

    # Given APP-VM-02 was off before its move; When task V.6 is answered with Enter; Then it stays off on AZN-01 and
    # nothing starts it; and when it is answered with y, it is started and read running there; So that a VM that is
    # off on purpose is never started by surprise; As measured by its state, the question, and the calls.
    It 'S-ACROSS-20: a VM that was off is started on the node that took it only after a yes' {
        $global:HVAcross.Mark = @('APP-VM-02')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', '', ''
        $run.Exit | Should -Be 0 -Because (Get-AcrossText)
        Get-AcrossAsked | Should -Match 'APP-VM-02 was off before its move: start it on AZN-01 of AZL-NEW now\?'
        "$((Get-AcrossVm 'APP-VM-02').computer) $((Get-AcrossVm 'APP-VM-02').state)" | Should -BeExactly 'AZN-01 Off'
        @($global:HVAcross.Calls | Where-Object { "$_" -like 'start *' }).Count | Should -Be 0
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'OK'
        Reset-Across
        $global:HVAcross.Mark = @('APP-VM-02')
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', ''
        @($global:HVAcross.Calls | Where-Object { "$_" -like 'start *' }) | Should -Be @('start APP-VM-02')
        (Get-AcrossVm 'APP-VM-02').state | Should -BeExactly 'Running'
        Get-AcrossText | Should -Match 'OK +checked: APP-VM-02 runs on AZN-01 now'
    }

    # Given APP-VM-01 moved and task V.5 saw it running and answering; When task V.7 is answered with Enter, or with y;
    # Then the old disk file stays, and it is named in a WARN line, in the line of the VM and in the record; and only
    # with the typed word yes is it deleted, after its size was shown; and a file that cannot be looked at leaves the
    # task out, with nothing asked and nothing deleted; So that a production VM keeps its way back until someone types
    # yes; As measured by the question, the deletes, the lines and the entry of the record.
    It 'S-ACROSS-21: the old disk files are deleted only after the typed word yes, and are named wherever they stay' {
        foreach ($answer in '', 'y') {
            Reset-Across
            $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', $answer
            $run.Exit | Should -Be 0 -Because (Get-AcrossText)
            Get-AcrossAsked | Should -Match 'Delete the old disk files of APP-VM-01 on AZL-N1\?'
            @(Get-AcrossDeletes).Count | Should -Be 0 -Because "answer '$answer'"
            Get-AcrossText | Should -Match "WARN Kept on AZL-N1: $([regex]::Escape($script:Disk1))\."
            Get-AcrossText | Should -Match 'INFO Task V\.7 deletes them only after the typed word yes, once task V\.5 has seen APP-VM-01 on AZN-01\.'
            Get-AcrossText | Should -Match "APP-VM-01 \(now on AZN-01\): .*; its old disk files stay on AZL-N1: $([regex]::Escape($script:Disk1))"
            @(@(Get-HVAcrossRecord)[0].kept) | Should -Be @($script:Disk1)
        }
        Reset-Across
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossAsked | Should -Match ([regex]::Escape("$script:Disk1 (20.0 GB)"))
        @(Get-AcrossDeletes) | Should -Be @("delete $script:Disk1")
        @(@(Get-HVAcrossRecord)[0].kept).Count | Should -Be 0
        Reset-Across
        $global:HVAcross.OldBlind = $true
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        @(Get-AcrossDeletes).Count | Should -Be 0
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'OK'
        Get-AcrossAsked | Should -Not -Match 'Delete the old disk files of APP-VM-01'
        Get-AcrossText | Should -Match 'could not be looked at now: the old disk files stay on AZL-N1'
    }

    # Given a run of step 16; When a question that removes, turns off or moves something is answered with Enter (the
    # cluster role at task V.2, the shut-down of running VMs, the move of a VM that is off at task V.3), or the typed
    # question to turn a VM off is answered with y; Then nothing is changed for that VM; So that Enter is always no;
    # As measured by the changes (none) and where the VMs are.
    It 'S-ACROSS-22: Enter (or a y where the typed word yes is asked) changes nothing' {
        $cases = @(@{ Mark = 'APP-VM-01'; Answers = @('y', 'y', '') }, @{ Mark = 'APP-VM-01'; Answers = @('y', '') },
            @{ Mark = 'APP-VM-02'; Answers = @('y', '') }, @{ Mark = 'APP-VM-01'; Answers = @('y', 'y', 'y'); Hard = $true })
        foreach ($case in $cases) {
            Reset-Across
            $global:HVAcross.Mark = @($case.Mark)
            if ($case.Hard) {
                # a VM without a cluster role that takes no shut-down from outside: task V.3 asks for the typed word yes
                Mock Test-MoveCopyHard { $true }
                $global:HVAcross.Roles['AZL-OLD'] = @{}
                (Get-AcrossVm 'APP-VM-01').clustered = $false
            }
            $null = Invoke-AcrossRun -Answers $case.Answers
            @($global:HVAcross.Calls).Count | Should -Be 0 -Because "$($case.Mark): $($case.Answers -join ',')"
            (Get-AcrossVm $case.Mark).computer | Should -Not -BeExactly 'AZN-01'
        }
    }

    # Given the folder of APP-VM-01 on the node it came from holds two empty folders, a folder of another VM is empty
    # too, and a second VM folder still holds a file; When the empty folders of APP-VM-01 are removed; Then its own
    # folder and the two folders in it are deleted, the empty folder of the other VM and the volume stay, and a folder
    # that still holds a file stays with that file; So that only what the VM left empty goes; As measured by the
    # folders on disk.
    It 'S-ACROSS-23: only the folders that the VM left empty, in its own folder, are deleted' {
        $volume = Join-Path $TestDrive 'across-volume'
        Mock Remove-Item { & $global:RealRemoveItem -LiteralPath $LiteralPath -Force:$Force } -ParameterFilter { "$LiteralPath" -like "$volume*" }
        $own = Join-Path $volume 'APP-VM-01'
        $other = Join-Path $volume 'OTHER-VM'
        foreach ($dir in @((Join-Path $own 'Virtual Machines'), (Join-Path $own 'Virtual Hard Disks'), (Join-Path $other 'Virtual Machines'))) {
            $null = [System.IO.Directory]::CreateDirectory($dir)
        }
        $folders = @((Join-Path $own 'Virtual Machines'), (Join-Path $own 'Virtual Hard Disks'), (Join-Path $other 'Virtual Machines'))
        $gone = @(Remove-AcrossEmptyFolders -Name 'APP-VM-01' -Folders $folders)
        $gone.Count | Should -Be 3
        [System.IO.Directory]::Exists($own) | Should -BeFalse
        [System.IO.Directory]::Exists((Join-Path $other 'Virtual Machines')) | Should -BeTrue
        [System.IO.Directory]::Exists($volume) | Should -BeTrue
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $own 'Virtual Hard Disks'))
        [System.IO.File]::WriteAllText((Join-Path $own 'Virtual Hard Disks\left.vhdx'), 'x')
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $own 'Virtual Machines'))
        $gone = @(Remove-AcrossEmptyFolders -Name 'APP-VM-01' -Folders $folders)
        $gone | Should -Be @((Join-Path $own 'Virtual Machines'))
        [System.IO.File]::Exists((Join-Path $own 'Virtual Hard Disks\left.vhdx')) | Should -BeTrue
    }
}
