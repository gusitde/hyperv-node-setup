# The order of the repairs of a broken copy of flow I (Phases/MoveBrokenFix.ps1, Move/CopyMark.ps1): when the page offers task R.1,
# the role comes back first and the start and the removal follow in the same pass; when it does not, the removal is asked at once.
# The removal question has the labels of the other questions. The record and the files of the copy are real files in the test
# drive; this server and a "node" are folders there. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6e5d4c3b-2a19-4f08-9e7d-6c5b4a392817'
    $script:Folder = 'D:\Hyper-V\APP-IN06'
    $script:Files = @('Virtual Machines\6E5D.vmcx', 'Virtual Hard Disks\APP-IN06.vhdx')
    # An open mark of a copy from AZL-N1 to this server of a VM that ran (or was off), and the two files of the copy on this server.
    function script:Set-OrderMark {
        param([string]$State = 'Running')
        $mark = [ordered]@{ at = '2026-12-11 10:00'; vm = 'APP-IN06'; id = $script:Id; way = 'to this server'; node = 'azl-n1.corp.example'
            nodeLabel = 'AZL-N1'; folder = $script:Folder; files = $script:Files; state = $State; startAction = 'StartIfRunning'; ended = ''; result = '' }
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

Describe 'A move by copy that was cut off once its copy was registered' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Clear-HVRun
        $script:RecordPath = Join-Path $TestDrive 'HyperV-Node.moves.json'
        Mock Get-MoveRecordPath { $script:RecordPath }
        Mock Get-ClusterVMGroup { $null }
        Mock Get-MoveBrokenFile { @{ Path = "$Folder\$File"; Open = "$Folder\$File"; State = 'there'; Bytes = 4096 } }
        Mock Get-MoveVM {
            $state = $(if ($Fqdn) { $global:HVEndState.Node } else { $global:HVEndState.Here })
            if ($state) { [pscustomobject]@{ Name = 'APP-IN06'; State = $state } }
        }
    }
    AfterAll { Remove-Variable -Name HVEndState -Scope Global -ErrorAction SilentlyContinue }

    # Given an open mark of a copy from AZL-N1 to this server of a VM that ran before; When the page of step 5 finds the VM here alone, off or running; and
    # when it finds it on both sides: off on both, running on AZL-N1, or running here; Then the first says that it ran before, is off now and how
    # it is started here, the second only that the move ended, and both close the mark; the others offer nothing, leave the mark open, and say
    # which of the two is the VM, how the copy is taken away and how the VM is started again where that is due; and of a VM that was off before
    # its move no line asks for a start; So that a VM that was cut off right before its start is not forgotten, nobody removes the wrong one of
    # two, and nobody starts a VM that was to stay off; As measured by the lines, the marks and no question.
    It 'S-BROKEN-7: a VM that was cut off right before its start is named with the command, and of two the words say which one is the VM' {
        $vm = "Get-VM -Id '$($script:Id)'"
        $ended = 'APP-IN06 is on this server alone: the move ended after all, and the record says so now.'
        $both = 'WARN Nothing is offered for APP-IN06: it is registered on both sides. Two copies of one VM must never run.'
        $copy = "$both As long as nobody started the one on this server, the one on AZL-N1 is the VM. Take the copy away: $vm | Remove-VM -Force; then " +
            "delete the folder $($script:Folder)."
        $ran = "$both The one on this server was started since (it is Running now). When the one on AZL-N1 did not run since 2026-12-11 10:00, the one on " +
            'this server is the VM, and the other one is removed on AZL-N1. When both ran, look at both before one is removed.'
        foreach ($case in @(@('', 'Off', "WARN $ended It ran before the move and is off now. Start it there: $vm | Start-VM", 0, 'Running'),
                @('', 'Running', "INFO $ended", 0, 'Running'), @('', 'Off', "INFO $ended", 0, 'Off'), @('Running', 'Off', $copy, 1, 'Running'),
                @('Off', 'Running', $ran, 1, 'Running'), @('Off', 'Off', $copy, 1, 'Off'),
                @('Off', 'Off', "$copy Then start it on AZL-N1: $vm -ComputerName 'azl-n1.corp.example' | Start-VM", 1, 'Running'))) {
            Clear-HVRun
            $global:HVEndState = @{ Node = $case[0]; Here = $case[1] }
            Set-OrderMark -State $case[4]
            $run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }); Others = @(); ClusterAddress = 'azl-clu.corp.example'; Left = @()
                Record = Read-MoveRecord; Repaired = 0 }
            Invoke-MoveBroken -Run $run
            @($global:HVLines)[-1] | Should -Be $case[2]
            @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be $case[3]
            $global:HVPrompts.Count | Should -Be 0
        }
    }
}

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
    #           the two files of the copy on this server; a page that offers task R.1 for it; then one that does not,
    #   When    the page of step 5 reads it; task R.1 has put the role back and the same pass goes on, with y and yes; then the
    #           page without R.1 reads it again, with n; and the line of a break and the page say what comes,
    #   Then    with R.1 offered nothing is asked on the page: one INFO line says that the role comes first, then the start, then
    #           the removal; after R.1 the start is asked and then the removal, with What, Why and Command lines, the VM runs, the
    #           files are gone and the mark is closed as repaired; without R.1 an INFO line says the start waits for the role,
    #           and the removal is asked at once; the offer of a break says which order holds when R.1 cannot be offered,
    #   So that the person is asked in the order the WARN lines promised, and reads what each removal does and runs,
    #   As measured by the lines, the order of the questions, the labelled lines, the cluster command, the files and the record.
    It 'S-BROKEN-6: the role comes first, then the start and the removal in the same pass; without R.1 the removal is asked at once' {
        # Given: the mark and the files; the VM is off on AZL-N1 without its role; the page offers task R.1 for it
        Set-OrderMark
        Mock Get-ClusterVMGroup { $null }
        $run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }); Others = @(); ClusterAddress = 'azl-clu.corp.example'
            Left = @(@{ Entry = @{ id = $script:Id; vm = 'APP-IN06' }; Offer = $true; Lock = $true }); Record = Read-MoveRecord; Repaired = 0 }
        # When: the page reads it. Then: one INFO line in the order that will happen, and nothing asked
        Invoke-MoveBroken -Run $run
        $first = ("INFO The cluster role of APP-IN06 comes back first: choose 'Finish what was left: put APP-IN06 back under the cluster's care' " +
            '(task R.1). Right after it, the same pass asks to start APP-IN06 again on AZL-N1, then to remove what is left of its broken copy on ' +
            'this server.')
        @($global:HVLines | Where-Object { $_ -like 'INFO The cluster role*' }) | Should -Be @($first)
        $global:HVPrompts.Count | Should -Be 0
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 1

        # When: task R.1 has put the role back, and the same pass asks; y to the start, yes to the removal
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

        # Given: the same break again, on a page that does not offer task R.1 for it. When: the page reads it, and n to the removal
        Set-OrderMark
        Mock Get-ClusterVMGroup { $null }
        Set-HVAnswers @('n')
        Clear-HVRun
        Invoke-MoveBroken -Run @{ Nodes = $run.Nodes; Others = @(); ClusterAddress = 'azl-clu.corp.example'; Left = @(); Record = Read-MoveRecord }
        # Then: the start waits for the role, and the removal is asked at once
        $wait = ("^  INFO  APP-IN06 is started again on AZL-N1 only once its cluster role is back: this page does not offer task R\.1 for it now; " +
            'the lines above say what stands in the way\.$')
        Test-HVOutOrder @($wait, 'Remove the files of the broken copy of APP-IN06 on this server\?') | Should -BeTrue
        @(Get-HVConsoleMatch 'Start APP-IN06 again').Count | Should -Be 0
        foreach ($f in $script:Files) { Test-Path -LiteralPath (Join-Path $TestDrive "here\Hyper-V\APP-IN06\$f") | Should -BeTrue }

        # Then: the offer of a break says the order, and the other one when R.1 cannot be offered
        Get-MoveCopyBrokenOffer -Name 'APP-IN06' -From 'AZL-N1' -Role $true -Ran $true -Files $true | Should -BeExactly (' and offers to put its ' +
            'cluster role back (task R.1), then to start APP-IN06 again on AZL-N1, and to remove these files; when it cannot offer task R.1, it ' +
            'asks the removal of the files at once and offers the start only once the role is back.')
    }
}
