# The order of the repairs of a broken copy of flow I (Phases/MoveBrokenFix.ps1, Move/CopyMark.ps1): when the page offers step R.1,
# the role comes back first and the start and the removal follow in the same pass; when it does not, the removal is asked at once.
# The removal question has the labels of the other questions. The record and the files of the copy are real files in the test
# drive; this server and a "node" are folders there. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6e5d4c3b-2a19-4f08-9e7d-6c5b4a392817'
    $script:Folder = 'D:\Hyper-V\APP-IN06'
    $script:Files = @('Virtual Machines\6E5D.vmcx', 'Virtual Hard Disks\APP-IN06.vhdx')
    # An open mark of a copy from AZL-N1 to this server of a VM that ran, and the two files of the copy on this server.
    function script:Set-OrderMark {
        $mark = [ordered]@{ at = '2026-12-11 10:00'; vm = 'APP-IN06'; id = $script:Id; way = 'to this server'; node = 'azl-n1.corp.example'
            nodeLabel = 'AZL-N1'; folder = $script:Folder; files = $script:Files; state = 'Running'; startAction = 'StartIfRunning'; ended = ''; result = '' }
        $record = Read-MoveRecord; $record.Copies = @($mark); Write-MoveRecordFile -Record $record
        foreach ($f in $script:Files) {
            $path = Join-Path $TestDrive "here\Hyper-V\APP-IN06\$f"
            $null = [System.IO.Directory]::CreateDirectory((Split-Path -Path $path -Parent))
            [System.IO.File]::WriteAllBytes($path, [byte[]](@(7) * 4096))
        }
        $global:HVInVm = [pscustomobject]@{ Name = 'APP-IN06'; State = 'Off'; IsClustered = $false }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The order of the repairs of a broken copy of flow I' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Clear-HVRun
        $script:RecordPath = Join-Path $TestDrive 'HyperV-Node.moves.json'
        if (Test-Path -LiteralPath $script:RecordPath) { Remove-Item -LiteralPath $script:RecordPath -Force }
        Mock Get-MoveRecordPath { $script:RecordPath }
        Mock ConvertTo-MoveCopyPath { $side = 'here'; if ($Fqdn) { $side = 'node' }; Join-Path $TestDrive ($side + '\' + $Path.Substring(3)) }
        $script:Drive = "$TestDrive"
        $inDrive = { "$LiteralPath" -like "$($script:Drive)*" }
        Mock Test-Path { $a = @{ LiteralPath = $LiteralPath }; if ($PathType) { $a.PathType = $PathType }; & $global:RealTestPath @a } -ParameterFilter $inDrive
        Mock Remove-Item { & $global:RealRemoveItem -LiteralPath $LiteralPath -Force } -ParameterFilter $inDrive
        Mock Get-MoveVM { if ($Fqdn) { $global:HVInVm } else { $null } }
        Mock Get-VM { @() }
    }

    # S-BROKEN-6 The repairs of a broken copy of flow I are asked in the order that will happen, and the removal has the labels.
    #   Given   an open mark of a copy from AZL-N1 to this server of a VM that ran, now off on AZL-N1 WITHOUT its cluster role, and
    #           the two files of the copy on this server; a page that offers step R.1 for it; then one that does not,
    #   When    the page of phase 5 reads it; step R.1 has put the role back and the same pass goes on, with y and yes; then the
    #           page without R.1 reads it again, with n; and the line of a break and the page say what comes,
    #   Then    with R.1 offered nothing is asked on the page: one INFO line says that the role comes first, then the start, then
    #           the removal; after R.1 the start is asked and then the removal, with What, Why and Command lines, the VM runs, the
    #           files are gone and the mark is closed as repaired; without R.1 an INFO line says the start waits for the role,
    #           and the removal is asked at once; the offer of a break says which order holds when R.1 cannot be offered,
    #   So that the person is asked in the order the WARN lines promised, and reads what each removal does and runs,
    #   As measured by the lines, the order of the questions, the labelled lines, the cluster command, the files and the record.
    It 'S-BROKEN-6: the role comes first, then the start and the removal in the same pass; without R.1 the removal is asked at once' {
        # Given: the mark and the files; the VM is off on AZL-N1 without its role; the page offers step R.1 for it
        Set-OrderMark
        Mock Get-ClusterVMGroup { $null }
        $run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }); Others = @(); ClusterAddress = 'azl-clu.corp.example'
            Left = @(@{ Entry = @{ id = $script:Id; vm = 'APP-IN06' }; Offer = $true; Lock = $true }); Record = Read-MoveRecord; Repaired = 0 }
        # When: the page reads it. Then: one INFO line in the order that will happen, and nothing asked
        Invoke-MoveBroken -Run $run
        $first = ("INFO The cluster role of APP-IN06 comes back first: choose 'Finish what was left: put APP-IN06 back under the cluster's care' " +
            '(step R.1). Right after it, the same pass asks to start APP-IN06 again on AZL-N1, then to remove what is left of its broken copy on ' +
            'this server.')
        @($global:HVLines | Where-Object { $_ -like 'INFO The cluster role*' }) | Should -Be @($first)
        $global:HVPrompts.Count | Should -Be 0
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 1

        # When: step R.1 has put the role back, and the same pass asks; y to the start, yes to the removal
        Mock Get-ClusterVMGroup { @{ Name = 'APP-IN06'; State = 'Offline' } }
        Mock Start-ClusterGroup { $global:HVInVm = [pscustomobject]@{ Name = 'APP-IN06'; State = 'Running'; IsClustered = $true } }
        Set-HVAnswers @('y', 'yes')
        Clear-HVRun
        $run.Record = Read-MoveRecord
        Request-MoveBrokenStartAfterRole -Run $run -Id $script:Id
        # Then: the start first, then the removal with its three labelled lines
        Test-HVOutOrder @('Start APP-IN06 again on AZL-N1\?', 'Remove the files of the broken copy of APP-IN06 on this server\?') | Should -BeTrue
        $what = ('^  What:    Removes only these files of the broken copy on this server: D:\\Hyper-V\\APP-IN06\\Virtual Machines\\6E5D\.vmcx ' +
            '\(4 KB\), D:\\Hyper-V\\APP-IN06\\Virtual Hard Disks\\APP-IN06\.vhdx \(4 KB\); then removes the folders D:\\Hyper-V\\APP-IN06\\Virtual ' +
            'Machines, D:\\Hyper-V\\APP-IN06\\Virtual Hard Disks, D:\\Hyper-V\\APP-IN06, each only when it is empty\.$')
        @(Get-HVConsoleMatch $what).Count | Should -Be 1
        $why = ('^  Why:     They are what is left of the copy that was broken off\. APP-IN06 itself is not touched: it is on AZL-N1\. It cannot ' +
            'be taken back\.$')
        @(Get-HVConsoleMatch $why).Count | Should -Be 1
        $command = ("^  Command: Remove-Item -LiteralPath '[^']+6E5D\.vmcx' -Force; Remove-Item -LiteralPath '[^']+APP-IN06\.vhdx' -Force; then for " +
            "each folder that is empty: Remove-Item -LiteralPath '[^']+\\Virtual Machines' -Force; Remove-Item -LiteralPath '[^']+\\Virtual Hard " +
            "Disks' -Force; Remove-Item -LiteralPath '[^']+\\APP-IN06' -Force$")
        @(Get-HVConsoleMatch $command).Count | Should -Be 1
        Should -Invoke Start-ClusterGroup -ParameterFilter { $Cluster -eq 'azl-clu.corp.example' -and $Name -eq 'APP-IN06' } -Times 1 -Exactly
        Test-Path -LiteralPath (Join-Path $TestDrive 'here\Hyper-V\APP-IN06') | Should -BeFalse
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 0
        $run.Repaired | Should -Be 1

        # Given: the same break again, on a page that does not offer step R.1 for it. When: the page reads it, and n to the removal
        Set-OrderMark
        Mock Get-ClusterVMGroup { $null }
        Set-HVAnswers @('n')
        Clear-HVRun
        Invoke-MoveBroken -Run @{ Nodes = $run.Nodes; Others = @(); ClusterAddress = 'azl-clu.corp.example'; Left = @(); Record = Read-MoveRecord }
        # Then: the start waits for the role, and the removal is asked at once
        $wait = ("^  INFO  APP-IN06 is started again on AZL-N1 only once its cluster role is back: this page does not offer step R\.1 for it now; " +
            'the lines above say what stands in the way\.$')
        Test-HVOutOrder @($wait, 'Remove the files of the broken copy of APP-IN06 on this server\?') | Should -BeTrue
        @(Get-HVConsoleMatch 'Start APP-IN06 again').Count | Should -Be 0
        foreach ($f in $script:Files) { Test-Path -LiteralPath (Join-Path $TestDrive "here\Hyper-V\APP-IN06\$f") | Should -BeTrue }

        # Then: the offer of a break says the order, and the other one when R.1 cannot be offered
        Get-MoveCopyBrokenOffer -Name 'APP-IN06' -From 'AZL-N1' -Role $true -Ran $true -Files $true | Should -BeExactly (' and offers to put its ' +
            'cluster role back (step R.1), then to start APP-IN06 again on AZL-N1, and to remove these files; when it cannot offer step R.1, it ' +
            'asks the removal of the files at once and offers the start only once the role is back.')
    }
}
