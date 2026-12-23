# Step 16 of chapter 2 for real, part 7 (S-ACROSS-32 to S-ACROSS-38): what two runs from one end to the other showed on
# 23 December 2026. A window was closed on purpose while a VM was copied from one cluster to another: the VM was off
# and without its cluster role, a part of its copy lay on the other cluster, and the next run said little of that. The
# stand-ins: Helpers/Extra.Across.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    $script:Began = 'An earlier run began to move APP-VM-01 from AZL-N1 to AZN-01 on 2026-12-20T10:00:00Z and did not end\.'
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    function script:New-AcrossStarted {
        param([string]$StartedAt = '2026-12-20T10:00:00Z', [string]$Result = 'started', [string]$EndedAt = '', [object[]]$Kept = @())
        return [ordered]@{ id = $script:One; name = 'APP-VM-01'; fromCluster = 'AZL-OLD'; fromNode = 'AZL-N1'; fromFolder = $script:Folder
            toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = $script:Folder; startedAt = $StartedAt; endedAt = $EndedAt; result = $Result
            state = 'Running'; role = 'APP-VM-01'; seconds = 0; kept = @($Kept)
            group = @{ name = 'APP-VM-01'; owner = 'AZL-N1'; priority = '3000'; preferred = @('AZL-N2'); antiAffinity = @(); failoverThreshold = '4294967295'
                failoverPeriod = '6'; autoFailback = '0' } }
    }
    function script:Save-AcrossMoves {
        param([object[]]$Moves)
        [System.IO.File]::WriteAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-moves.json'), ([ordered]@{ moves = @($Moves) } | ConvertTo-Json -Depth 6))
    }
    # The world after a run whose window was closed while APP-VM-01 was copied: it is off on AZL-N1, AZL-OLD has no
    # role for it, and a part of its copy lies in its folder on AZN-01.
    function script:Set-AcrossCutOff {
        $row = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0]
        $row.state = 'Off'; $row.running = $false; $row.clustered = $false
        $global:HVAcross.Roles['AZL-OLD'] = @{}
        $global:HVAcross.Folders["AZN-01 $($script:Folder)"] = @('APP-VM-01.vhdx', "$($script:One).vmcx")
        Save-AcrossMoves -Moves @(New-AcrossStarted)
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: the list of a run, and a move that was cut off' {
    BeforeEach { Reset-Across }

    # Given two VMs are marked, and the check of the first finds that its folder on AZN-01 holds files; When the step
    # runs; Then each VM starts with a heading that says its place in the list, and the lines at the end name the reason
    # below the VM that was not moved; So that whoever reads the end of a long run knows what to set right, and for
    # which VM; As measured by the headings and the lines at the end.
    It 'S-ACROSS-32: each VM has a heading with its place in the list, and the end of the run names why a VM was not moved' {
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        $global:HVAcross.Folders["AZN-01 $($script:Folder)"] = @('other.vhdx')
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', '', ''
        $asked = Get-AcrossAsked
        $asked | Should -Match 'VM 1 OF 2: APP-VM-01 '
        $asked | Should -Match 'VM 2 OF 2: APP-VM-02 '
        Get-AcrossText | Should -Match ('INFO APP-VM-01 \(now on AZL-N1\): not moved: its check found what stops the move INFO the folder for it on ' +
            'AZN-01 is there already and holds files: other\.vhdx INFO APP-VM-02 \(now on AZN-01\): moved by copy')
    }

    # Given APP-VM-02 is off; When task V.3 explains its move; Then the risk says that it must stay off during the copy
    # and stays where it was, off, when the copy fails, and not that it is started again; and Given a VM that its check
    # stopped; Then the line of task V.7 does not speak of old disk files: they are the VM; So that every sentence is
    # true for the VM that it is said of; As measured by the text of the tasks.
    It 'S-ACROSS-33: the risk of the copy fits a VM that is off, and a VM that was not moved has no old disk files' {
        $global:HVAcross.Mark = @('APP-VM-02')
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', '', ''
        $asked = Get-AcrossAsked
        $asked | Should -Match 'Risk: APP-VM-02 must stay off while its files are copied\..* the VM stays where it was, off\.'
        $asked | Should -Not -Match 'the VM is started again where it was'
        Reset-Across
        $global:HVAcross.Folders["AZN-01 $($script:Folder)"] = @('other.vhdx')
        $null = Invoke-AcrossRun -Answers 'y', 'y'
        Get-AcrossText | Should -Match 'INFO V\.7 The old disk files: not done, task V\.1 found what stops this move\. Nothing'
        Get-AcrossText | Should -Not -Match 'its old disk files stay on'
    }

    # Given the window was closed while APP-VM-01 was copied; When the step runs again; Then the VM is in the list with
    # a warning that names the run, that the VM is off, that its cluster role is gone and where a part of its copy lies;
    # after the lists, right before the VMs are marked, the same is said with what to do: what to delete before it is
    # moved, the commands that start it and make its role again, and what that role carried; and nothing is changed by
    # that; So that nobody has to find out alone why a VM is down; As measured by the lines, their order, and the changes.
    It 'S-ACROSS-34: a move that was cut off is told with what is left of it, the commands, and what the old role carried' {
        Set-AcrossCutOff
        $global:HVAcross.Address['AZL-OLD'] = 'azl-n2.corp.example'
        $global:HVAcross.Mark = @()
        $null = Invoke-AcrossRun -Answers 'y'
        $text = Get-AcrossText
        $left = ("it is off \(it ran before\); its cluster role in AZL-OLD is gone \(that run removed it\); a part of its copy lies in " +
            "$([regex]::Escape($script:Folder)) on AZN-01")
        $text | Should -Match "INFO APP-VM-01 on AZL-N1: an earlier run began to move it to AZN-01 on 2026-12-20T10:00:00Z and did not end: $left"
        $text | Should -Match "WARN $($script:Began) It is on AZL-N1 now: $left\."
        $text | Should -Match ("INFO To move it now: delete the part of its copy in $([regex]::Escape($script:Folder)) on AZN-01 first \(its check " +
            'stops a move into a folder that holds files\), then mark it in the list\.')
        $text | Should -Match ("INFO To leave it on AZL-N1: Start-VM -VM \(Get-VM -Id '$($script:One)' -ComputerName 'azl-n1\.corp\.example'\); " +
            "Add-ClusterVirtualMachineRole -Cluster 'azl-n2\.corp\.example' -VMId '$($script:One)'")
        $text | Should -Match 'INFO Its old cluster role carried: priority High \(3000\), preferred owners: AZL-N2,'
        $text.LastIndexOf('An earlier run began') | Should -BeGreaterThan $text.LastIndexOf('an earlier run began') -Because 'it comes after the lists'
        @($global:HVAcross.Calls).Count | Should -Be 0
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -BeExactly 'started'
    }
}

Describe 'Step 16: whose files stop a move, and when a move that was cut off is closed' {
    BeforeEach { Reset-Across }

    # Given the folder of APP-VM-01 on AZN-01 holds files; When its check runs; Then it says whose they are when a record
    # knows it: the part of the copy that the cut-off run left, or the old disk files that an earlier move kept there; a
    # file that is neither is named, and is not to be deleted with them; and of files that no record knows it says only
    # their names; So that the right files are deleted, and no others; As measured by the reason of the check.
    It 'S-ACROSS-35: the check says whose files are in the folder that stops the move, when a record knows them' {
        $holds = "WARN Stops the move: the folder for it on AZN-01 is there already and holds files: "
        Set-AcrossCutOff
        $null = Invoke-AcrossRun -Answers 'y', 'y'
        Get-AcrossText | Should -Match ("${holds}APP-VM-01\.vhdx, $($script:One)\.vmcx\. They are the part of its copy that the run of " +
            '2026-12-20T10:00:00Z left when it was cut off: delete them there, then run this step again ')
        Reset-Across
        Set-AcrossCutOff
        $global:HVAcross.Folders["AZN-01 $($script:Folder)"] = @('APP-VM-01.vhdx', 'tools.iso')
        $null = Invoke-AcrossRun -Answers 'y', 'y'
        Get-AcrossText | Should -Match 'when it was cut off, but not tools\.iso: delete only what is no longer needed, then run this step again '
        Reset-Across
        $kept = "$($script:Folder)\Virtual Hard Disks\APP-VM-01.vhdx"
        Save-AcrossMoves -Moves @(New-AcrossStarted -Result 'moved by copy' -EndedAt '2026-12-20T10:20:00Z' -Kept $kept)
        $global:HVAcross.Folders["AZN-01 $($script:Folder)"] = @('APP-VM-01.vhdx')
        $null = Invoke-AcrossRun -Answers 'y', 'y'
        Get-AcrossText | Should -Match "${holds}APP-VM-01\.vhdx\. They are old disk files that an earlier move of it kept there: delete them there, then "
        Reset-Across
        $global:HVAcross.Folders["AZN-01 $($script:Folder)"] = @('other.vhdx')
        $null = Invoke-AcrossRun -Answers 'y', 'y'
        Get-AcrossText | Should -Match "${holds}other\.vhdx (?!They)"
    }

    # Given a run was cut off while it moved APP-VM-01; When a person has repaired it by hand (it runs with its role and
    # no file of the copy is left); Then the step says once that nothing is left, closes the entry in the record, and
    # the run after that says nothing; When a later run of the step moved the VM, or ended its move and said what was
    # left; Then the old entry is closed too; and When only its role is still missing; Then the entry stays open; So that
    # a warning is there as long as it is true, and no longer; As measured by the lines and the entries of the record.
    It 'S-ACROSS-36: the entry of a move that was cut off is closed once nothing of it is left, and not before' {
        $global:HVAcross.Mark = @()
        Save-AcrossMoves -Moves @(New-AcrossStarted)
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossText | Should -Match "WARN $($script:Began) It is on AZL-N1 now, and nothing of that move is left: its entry in the record is closed\."
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -BeExactly 'cut off; nothing of it is left: it is on AZL-N1'
        "$(@(Get-HVAcrossRecord)[0].endedAt)" | Should -Not -BeNullOrEmpty
        $global:HVLines.Clear(); $global:HVAcross.Asked = 0
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossText | Should -Not -Match 'earlier run began'
        Reset-Across
        $global:HVAcross.Roles['AZL-OLD'] = @{}
        Save-AcrossMoves -Moves @(New-AcrossStarted)
        $global:HVAcross.Mark = @()
        $null = Invoke-AcrossRun -Answers 'y'
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -BeExactly 'started'
        Reset-Across
        Set-AcrossCutOff
        $global:HVAcross.Folders.Clear()
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'yes'
        $global:HVLines.Clear(); $global:HVAcross.Asked = 0; $global:HVAcross.Mark = @()
        $global:HVAcross.Folders["AZN-01 $($script:Folder)"] = @('APP-VM-01.vhdx')
        $null = Invoke-AcrossRun -Answers 'y'
        @(Get-HVAcrossRecord | Where-Object { "$($_.result)" -eq 'started' }).Count | Should -Be 0 -Because 'the files in the folder are its own now'
        Get-AcrossText | Should -Match "WARN $($script:Began) It is on AZN-01 now, and nothing of that move is left"
        Reset-Across
        $global:HVAcross.Mark = @()
        $global:HVAcross.Roles['AZL-OLD'] = @{}
        $said = New-AcrossStarted -StartedAt '2026-12-20T12:00:00Z' -Result 'not moved; it is left WITHOUT the care of AZL-OLD' -EndedAt '2026-12-20T12:20:00Z'
        Save-AcrossMoves -Moves @((New-AcrossStarted), $said)
        $null = Invoke-AcrossRun -Answers 'y'
        @(Get-HVAcrossRecord | Where-Object { "$($_.result)" -eq 'started' }).Count | Should -Be 0 -Because 'a later run said what was left'
    }

    # Given the record of step 16 holds a move that began and did not end; When the first page is shown; Then the line of
    # step 16 says so and carries the mark !, as step 5 does for its own copies; and once a later run ended a move of
    # that VM, or the record cannot be read, the line shows how the step ended; So that the VM that is down is seen
    # before anything is chosen; As measured by the line and the mark of the step.
    It 'S-ACROSS-37: the first page names a move between two clusters that did not end' {
        $line = { @(Get-ChapterTwoPageEntries -State @{} | Where-Object { $_.Key -eq 16 })[0] }
        (& $line).Text | Should -Match 'Step 16 - Move VMs to Azure Local +not run yet'
        Save-AcrossMoves -Moves @(New-AcrossStarted)
        (& $line).Text | Should -Match 'broken off: the move of APP-VM-01 did not end'
        (& $line).Mark | Should -BeExactly 'stopped'
        $other = New-AcrossStarted
        $other.id = '22222222-2222-4222-8222-222222222222'; $other.name = 'APP-VM-02'
        Save-AcrossMoves -Moves @((New-AcrossStarted), $other)
        (& $line).Text | Should -Match 'broken off: the moves of 2 VMs did not end'
        $later = New-AcrossStarted -StartedAt '2026-12-20T12:00:00Z' -Result 'moved by copy' -EndedAt '2026-12-20T12:20:00Z'
        Save-AcrossMoves -Moves @((New-AcrossStarted), $later)
        (& $line).Text | Should -Match 'not run yet'
        [System.IO.File]::WriteAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-moves.json'), 'no json')
        (& $line).Text | Should -Match 'not run yet'
    }

    # Given APP-VM-01 has left the care of its cluster; When its copy starts; Then one line says first what a window that
    # closes during the copy leaves; and When the copy is broken off with Ctrl+C; Then two WARN lines say where the VM is,
    # that it was shut down for the copy, and that its cluster role is gone; So that whoever stops a copy knows that a
    # VM is down; As measured by the lines of the run, and by those of a run that was stopped from outside.
    It 'S-ACROSS-38: what a closed window leaves is said before the copy, and Ctrl+C says where the VM is' {
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match ('INFO If this window closes during the copy, APP-VM-01 stays on AZL-N1, whole, off and without its cluster role\. ' +
            'The next run of this step says what is left of the move, and what to do\.')
        $stand = @'
function Write-Line { param($Level, $Text) Add-Mark "$Level $Text" }
function Set-AcrossEntry { param($Ctx) }
function Get-MoveCopyReady { param($Plan, $Cfg) @() }
function Invoke-MoveCopySteps { param($Plan, $Cfg, $List, $Run) $Run.Stage = 'copying'; Add-Mark 'waiting'; Start-Sleep -Seconds 60 }
$ctx = @{ Name = 'APP-VM-01'; StateBefore = 'Running'; RoleRemoved = $true; Plan = @{}; Cfg = @{}; Started = $false; Seconds = 0
    Node = @{ Name = 'AZL-N1' }; Scan = @{ Node = @{ Name = 'AZN-01' }; From = @{ Name = 'AZL-OLD' } } }
'@
        $parts = @('Move/CopyMark.ps1', '../AzureLocalCluster/Across/Left.ps1', '../AzureLocalCluster/Across/VmWork.ps1')
        $marks = @(Invoke-HVStoppedRun -Source $parts -Stand $stand -Call 'Invoke-AcrossGo -Ctx $ctx' -MarkFile (Join-Path $TestDrive 'across-marks.txt'))
        $said = $marks -join ' '
        $said | Should -Match ('WARN The copy was broken off\. APP-VM-01 is on AZL-N1, whole and off: it was shut down for its copy ' +
            '\(it was Running before\)\. WARN Its cluster role in AZL-OLD was removed by task V\.2\. Start this step again: it says what is left')
    }
}
