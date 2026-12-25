# Step 16 of chapter 2 for real, part 5 (S-ACROSS-24 to S-ACROSS-28): what the review of 21 December 2026 found. A
# delete of task V.7 that fails halfway names only the files that are still there; task V.6 and task V.1 go by what
# task V.1 reads, not by the scan, so a VM that was started since the scan is never started twice, and never shut down
# after a no to the shut-down of running VMs; a move that fails once the VM is off its node still names the old disk
# files that it kept; and a kept file is "gone" only when the folder above it can be read without it. The stand-ins:
# Helpers/Extra.Across.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Disk1 = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
    $script:Disk2 = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01-data.vhdx'
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    function script:Get-AcrossVm { param([string]$Name) return @($global:HVAcross.Rows | Where-Object { $_.name -eq $Name })[0] }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    function script:Get-AcrossDeletes { return @($global:HVAcross.Calls | Where-Object { "$_" -like 'delete *' }) }
    # The marking returns the rows as the scan read them; then APP-VM-02 is started on its node, before task V.1.
    function script:Install-StartedSinceScan {
        Mock Select-MoveVMs {
            $marked = @($Rows | Where-Object { $global:HVAcross.Mark -contains "$($_.name)" } | ForEach-Object { $_.PSObject.Copy() })
            $live = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-02' })[0]
            $live.state = 'Running'; $live.running = $true
            if ($marked.Count -eq 0) { return @{ Code = 2; Rows = @() } }
            return @{ Code = 0; Rows = $marked }
        }
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: what the review of 21 December 2026 found' {
    BeforeEach { Reset-Across }

    # Given APP-VM-01 with two disks, both kept on AZL-N1; When task V.7 is answered with the typed word yes and the
    # second delete fails; Then the task fails, the first file is deleted, and the line and the record name the second
    # file alone as kept; So that a record never names a deleted file as a way back; As measured by the deletes, the row,
    # the line and the entry of the record.
    It 'S-ACROSS-24: a delete of task V.7 that fails halfway names only the files that are still there' {
        $row = Get-AcrossVm 'APP-VM-01'
        $row.files = @($row.files) + @(@{ Path = $script:Disk2; Parents = @() })
        Mock Remove-Item -ParameterFilter { "$LiteralPath" -like '*APP-VM-01-data.vhdx' } { throw 'The file is in use by another process.' }
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'FAIL'
        @(Get-AcrossDeletes) | Should -Be @("delete $script:Disk1")
        @(@(Get-HVAcrossRecord)[0].kept) | Should -Be @($script:Disk2)
        Get-AcrossText | Should -Match "its old disk files stay on AZL-N1: $([regex]::Escape($script:Disk2))"
        Get-AcrossText | Should -Not -Match "stay on AZL-N1: $([regex]::Escape($script:Disk1))"
    }

    # Given APP-VM-02 off when the VMs were read, and started on its node before task V.1; When it is moved; Then task
    # V.1 reads it running, task V.3 starts it again after the copy, and task V.6 is left out with that reason and asks
    # nothing; So that a VM that runs is never "started" a second time, which would halt the run; As measured by the
    # questions, the calls and the row of the VM.
    It 'S-ACROSS-25: a VM started since the scan is not offered task V.6: task V.1 read it running' {
        $global:HVAcross.Mark = @('APP-VM-02')
        Install-StartedSinceScan
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', ''
        $run.Exit | Should -Be 0 -Because (Get-AcrossText)
        Get-AcrossAsked | Should -Not -Match 'was off before its move: start it'
        @($global:HVAcross.Calls | Where-Object { "$_" -like 'start *' }).Count | Should -Be 0
        Get-AcrossText | Should -Match 'APP-VM-02 ran when task V\.1 read it: task V\.3 started it again'
        "$((Get-AcrossVm 'APP-VM-02').computer) $((Get-AcrossVm 'APP-VM-02').state)" | Should -BeExactly 'AZN-01 Running'
    }

    # Given APP-VM-01 running and APP-VM-02 off when the VMs were read, both marked, and APP-VM-02 started before task
    # V.1; When the shut-down of running VMs is answered no and every question after it yes; Then APP-VM-01 is left where
    # it is, task V.1 stops APP-VM-02 because it runs now, and nothing is copied; So that a no to shutting running VMs
    # down holds for a VM that was started after the scan; As measured by the calls and the lines.
    It 'S-ACROSS-26: after a no to the shut-down of running VMs, a VM that runs by task V.1 is not shut down' {
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        Install-StartedSinceScan
        $null = Invoke-AcrossRun -Answers 'y', 'n', 'y', 'y', 'y', 'y'
        @($global:HVAcross.Calls | Where-Object { "$_" -like 'copy *' -or "$_" -like 'role-*' }).Count | Should -Be 0
        $text = Get-AcrossText
        $text | Should -Match 'Stops the move: it runs now, and this run has a no to the shut-down of running VMs'
        $text | Should -Match 'not moved: the shut-down of running VMs was declined'
        (Get-AcrossVm 'APP-VM-02').computer | Should -BeExactly 'AZL-N2'
    }

    # Given the move of APP-VM-01 fails once the VM is off AZL-N1 and registered on AZN-01 (its start fails, say); When
    # the run ends; Then the line and the entry of the record name the old disk file that the move kept on AZL-N1; So
    # that the way back stays known when a move breaks late; As measured by the row, the line and the record.
    It 'S-ACROSS-27: a move that fails once the VM is off its node still names the old disk files it kept' {
        $global:HVAcross.FailsAfter = 'APP-VM-01 did not start on AZN-01'
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', ''
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'FAIL'
        (Get-AcrossVm 'APP-VM-01').computer | Should -BeExactly 'AZN-01'
        @(@(Get-HVAcrossRecord)[0].kept) | Should -Be @($script:Disk1)
        Get-AcrossText | Should -Match "its old disk files stay on AZL-N1: $([regex]::Escape($script:Disk1))"
    }
}

Describe 'A kept file is gone only when the folder above it can be read without it' {
    BeforeEach { Initialize-HVKeep }

    # Given a kept disk file on AZL-N1 (a real file that stands for it, Helpers/Extra.MoveKeep.ps1); When it is looked
    # at, then deleted, then its folder cannot be listed; Then it reads there, gone, and unread; So that a folder that
    # hides its files never makes a kept file look deleted; As measured by the state of the file.
    It 'S-ACROSS-28: a kept file is there, gone when the folder above lists without it, and unread when it cannot be listed' {
        $path = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
        $open = Add-HVKeepFile -Path $path -Fqdn $global:HVKeepNode
        (Get-MoveKeptFile -Fqdn $global:HVKeepNode -Path $path).State | Should -BeExactly 'there'
        [System.IO.File]::Delete($open)
        (Get-MoveKeptFile -Fqdn $global:HVKeepNode -Path $path).State | Should -BeExactly 'gone'
        Mock Get-ChildItem { throw 'Access is denied.' }
        (Get-MoveKeptFile -Fqdn $global:HVKeepNode -Path $path).State | Should -BeExactly 'unread'
    }
}
