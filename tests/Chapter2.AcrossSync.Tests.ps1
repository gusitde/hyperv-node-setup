# Step 16 of chapter 2 for real, option B (S-SYNC-1 to S-SYNC-7): VMs that are copied while they run and are off only for their last changes. The disks
# are real small files, copied and compared by the wizard's own copy, and a VM that runs goes on writing to them at every turn. The stand-ins:
# Helpers/Extra.AcrossSync.ps1 and Extra.AcrossSyncMocks.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Two = '22222222-2222-4222-8222-222222222222'
    # The scan, a no to option A, and option B with these answers from its question on.
    function script:Invoke-SyncRun {
        param([string[]]$Answers = @())
        return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.4', '16.5' -Answers (@('n', 'y') + $Answers))
    }
    function script:Get-SyncText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-SyncRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    function script:Get-SyncDisks {
        param([string]$Id, [string]$Cluster = 'AZL-NEW')
        $row = Get-HVSyncRow -Id $Id -Cluster $Cluster
        return (@($row.files | ForEach-Object { Get-HVSyncBlocks -Fqdn "$($row.computer).corp.example" -Path "$($_.Path)" }) -join '|')
    }
    function script:Get-SyncFiles {
        param([string]$Cluster)
        $root = Join-Path $global:HVSync.Root $Cluster
        if (-not (Test-Path -LiteralPath $root)) { return @() }
        return @([System.IO.Directory]::GetFiles($root, '*', 'AllDirectories') | ForEach-Object { $_.Substring($root.Length + 1) } | Sort-Object)
    }
}
AfterAll {
    Remove-Variable -Name HVAcross, HVSync, HVSyncReal -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16, option B: a VM is copied while it runs' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVSyncMocks
    }

    # Given APP-VM-01 runs with a cluster role on the old cluster and writes to its disk all the time; When option B is chosen and it is cut over; Then its
    # disk is copied while it runs, it goes off once, only its last changes are copied after that, and it runs on AZN-01 with a role of the new cluster;
    # So that a large VM is away for minutes and nothing that it wrote is lost; As measured by the order of the calls, the state of the VM at each copy,
    # and the blocks of its disk there against those of the old disk when it went off.
    It 'S-SYNC-1: the VM is copied while it runs, is off once, and its disk there holds everything that it wrote' {
        $run = Invoke-SyncRun -Answers 'y', 'y', 'y', ''
        $run.Exit | Should -Be 0 -Because (Get-SyncText)
        (Get-SyncRow $run '16.5').Result | Should -Be 'OK' -Because (Get-SyncText)
        $calls = @($global:HVAcross.Calls)
        $stop = $calls.IndexOf('stop APP-VM-01')
        $first = $calls.IndexOf('copy the disk of APP-VM-01 while Running')
        $first | Should -BeGreaterThan $calls.IndexOf("role-off AZL-OLD $script:One")
        $stop | Should -BeGreaterThan $first
        @($calls[0..$stop] | Where-Object { $_ -like 'copy the changes*while Running' }).Count | Should -BeGreaterThan 1
        @($calls[$stop..($calls.Count - 1)] | Where-Object { $_ -like 'copy*' }) | Should -Be @('copy the changes of APP-VM-01 while Off',
            'copy the configuration of APP-VM-01 while Off')
        @($calls[$stop..($calls.Count - 1)] | Where-Object { $_ -notlike 'copy*' }) | Should -Be @('stop APP-VM-01', 'merge on AZN-01',
            'checkpoints deleted all=True', 'register APP-VM-01 on AZN-01', 'taken off AZL-N1', 'start APP-VM-01 on AZN-01', 'role-on AZL-NEW APP-VM-01')
        Get-SyncDisks $script:One | Should -BeExactly $global:HVSync.AtStop[$script:One]
        (Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW').state | Should -Be 'Running'
        Get-HVSyncRow -Id $script:One | Should -BeNullOrEmpty
    }

    # Given the same; When the question for its old disk files is answered with Enter, and in another run with the typed word yes; Then the VM is off the old
    # cluster in both, its old disk stands alone there with everything that it held when the VM went off and is named, or it is gone with the folders of the
    # VM; and no file with changes is left on either side; So that the person decides whether the old disks are kept; As measured by the files of both sides.
    It 'S-SYNC-2: the VM leaves the old cluster, and the person is asked whether its old disk files are kept' {
        $null = Invoke-SyncRun -Answers 'y', 'y', 'y', ''
        Get-SyncFiles 'AZL-OLD' | Should -Contain 'ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
        Get-HVSyncBlocks -Fqdn 'azl-n1.corp.example' -Path 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx' |
            Should -BeExactly $global:HVSync.AtStop[$script:One]
        @(@(Get-SyncFiles 'AZL-OLD') + @(Get-SyncFiles 'AZL-NEW') | Where-Object { $_ -like '*.avhdx' }) | Should -BeNullOrEmpty
        Get-SyncText | Should -Match 'APP-VM-01 \(now on AZN-01\): moved by copy .*; its old disk files stay on AZL-N1: .*APP-VM-01\.vhdx'
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVSyncMocks
        $null = Invoke-SyncRun -Answers 'y', 'y', 'y', 'yes'
        @(Get-SyncFiles 'AZL-OLD' | Where-Object { $_ -like '*APP-VM-01.vhdx' }) | Should -BeNullOrEmpty -Because (Get-SyncText)
        Get-SyncFiles 'AZL-NEW' | Should -Contain 'ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
    }

    # Given two marked VMs that run; When the one question of the run is answered with yes; Then both are copied before the first is cut over, each cut-over
    # is asked on its own, and both run on the new cluster with everything that they wrote; So that many VMs are copied over night and each is off for
    # minutes at a time that a person chooses; As measured by the order of the calls and the blocks.
    It 'S-SYNC-3: all marked VMs are copied first, and then each is cut over after its own question' {
        $two = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-02' })[0]
        $two.state = 'Running'; $two.running = $true
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        $run = Invoke-SyncRun -Answers 'y', 'y', 'y', '', 'y', 'y', ''
        (Get-SyncRow $run '16.5').Result | Should -Be 'OK' -Because (Get-SyncText)
        $calls = @($global:HVAcross.Calls)
        $calls.IndexOf('copy the disk of APP-VM-02 while Running') | Should -BeLessThan $calls.IndexOf('stop APP-VM-01')
        $calls.IndexOf('stop APP-VM-02') | Should -BeGreaterThan $calls.IndexOf('start APP-VM-01 on AZN-01')
        foreach ($id in $script:One, $script:Two) { Get-SyncDisks $id | Should -BeExactly $global:HVSync.AtStop[$id] }
        ($global:HVConsole -join ' ') | Should -Match 'Cut APP-VM-01 over to AZN-01 of AZL-NEW now\?.*Cut APP-VM-02 over to AZN-01 of AZL-NEW now\?'
    }

    # Given a VM that was copied; When its cut-over is answered with Enter, the question whether its copy is thrown away with Enter too, and then again with n
    # and y; Then it is asked again after the first pair, and after the second it runs on the old cluster with its role back, and its copy and the
    # checkpoints of the wizard are gone; So that a slip of a key never throws the copy of hours away, and a real no leaves nothing behind; As measured by the
    # calls (it never went off), the files and the role.
    It 'S-SYNC-4: a no to the cut-over is asked once more, and then leaves the VM as it was' {
        $null = Invoke-SyncRun -Answers 'y', '', '', 'n', 'y', 'y'
        @($global:HVAcross.Calls | Where-Object { $_ -like 'stop*' -or $_ -like 'register*' }) | Should -BeNullOrEmpty
        @(($global:HVConsole -join ' ') -split 'Cut APP-VM-01 over to AZN-01 of AZL-NEW now\?').Count | Should -Be 3
        Get-SyncFiles 'AZL-NEW' | Should -BeNullOrEmpty -Because (Get-SyncText)
        @(Get-SyncFiles 'AZL-OLD' | Where-Object { $_ -like '*.avhdx' }) | Should -BeNullOrEmpty
        $global:HVAcross.Roles['AZL-OLD'][$script:One] | Should -BeExactly 'APP-VM-01'
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
        Get-SyncText | Should -Match 'APP-VM-01 \(now on AZL-N1\): not moved: .*it is back under the care of AZL-OLD'
    }

    # Given a VM that is off, marked in option B; When it is moved; Then no checkpoint is made of it, and it moves as in option A, off as it was; So that the
    # list can be marked as a whole; As measured by the calls and the text of its task.
    It 'S-SYNC-5: a VM that is off is copied as it is, without a checkpoint' {
        $global:HVAcross.Mark = @('APP-VM-02')
        $run = Invoke-SyncRun -Answers 'y', 'y', 'y', '', ''
        @($global:HVAcross.Calls | Where-Object { $_ -like 'checkpoint*' }) | Should -BeNullOrEmpty
        @($global:HVAcross.Calls | Where-Object { $_ -like 'copy APP-VM-02 AZL-N2>AZN-01*' }).Count | Should -Be 1 -Because (Get-SyncText)
        Get-SyncText | Should -Match 'V\.2b Copy it while it runs: not done, APP-VM-02 is off: task V\.3 copies it as it is'
        (Get-SyncRow $run '16.5').Result | Should -Be 'OK' -Because (Get-SyncText)
    }

    # Given the question of option A is answered with n; When the step goes on; Then option B is asked, and with a no to it too the step ends with nothing
    # changed; So that a person can choose between the two; As measured by the rows and the calls (none).
    It 'S-SYNC-6: a no to option A leads to option B, and a no to both changes nothing' {
        $run = Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.4', '16.5' -Answers 'n', 'n'
        (Get-SyncRow $run '16.4').Result | Should -Be 'SKIP'
        (Get-SyncRow $run '16.5').Result | Should -Be 'SKIP'
        @($global:HVAcross.Calls) | Should -BeNullOrEmpty
        ($global:HVConsole -join ' ') | Should -Match 'Option A, each VM is off while it is copied.*Option B, each VM is copied while it runs'
    }

    # Given the one question of the run is answered with Enter; Then nothing is changed for any marked VM, and each is named in the results; So that nothing
    # leaves its cluster without a yes; As measured by the calls (none) and the lines.
    It 'S-SYNC-7: without a yes to the one question no VM leaves the care of its cluster' {
        $null = Invoke-SyncRun -Answers ''
        @($global:HVAcross.Calls) | Should -BeNullOrEmpty
        Get-SyncText | Should -Match 'APP-VM-01 \(now on AZL-N1\): not moved: by your answer'
        ($global:HVConsole -join ' ') | Should -Match 'Take APP-VM-01 out of the care of AZL-OLD, and copy to AZN-01 while running\?'
    }
}
