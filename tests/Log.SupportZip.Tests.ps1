# The helper L of the first page (HyperVNode/Log/SupportZip.ps1): one zip for support, next to the script. It holds the logs and
# the wizard's files without a VM list; the files with the VM list of the site only after a yes; its first file, CONTENTS.txt, lists
# the others. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    # The names of the files in a zip, in name order.
    function global:Get-HVZipNames {
        param([string]$Path)
        $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
        try { return @($zip.Entries | ForEach-Object { $_.Name } | Sort-Object) } finally { $zip.Dispose() }
    }
    # The entries of a zip in their order, their lengths, and the lines of its first file.
    function global:Read-HVZipList {
        param([string]$Path)
        $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
        try {
            $reader = New-Object System.IO.StreamReader($zip.Entries[0].Open())
            try { $list = @($reader.ReadToEnd() -split "`r`n") } finally { $reader.Dispose() }
            return @{ Names = @($zip.Entries | ForEach-Object { $_.Name }); Lengths = @($zip.Entries | ForEach-Object { $_.Length }); List = $list }
        }
        finally { $zip.Dispose() }
    }
}
AfterAll {
    Close-DetailLog
    Remove-Item -Path function:global:Get-HVZipNames, function:global:Read-HVZipList -ErrorAction SilentlyContinue
    Remove-Variable -Name HVRun -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The first page: the zip of the logs for support' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
    }

    It 'S-LOG-7: L, with no and then with yes: the zip holds the logs and the state files; the VM-list files only after the yes' {
        # Given: the folder of the script holds the logs of a run, files of the wizard with and without the VM list, and a file of its own
        $folder = Get-HVFolder
        $logs = @('HyperV-Node_20260131-101500.log', 'HyperV-Node_20260131-101500.detail.log', 'HyperV-Node_20260131-101500.events.csv')
        $state = @('HyperV-Node.answers.json', 'HyperV-Node.moves.json', 'HyperV-Node.port-names.json', 'HyperV-Node.delegation-commands.txt')
        $list = @('HyperV-Node.scan.json', 'HyperV-Node.vms.csv', 'HyperV-Node.report.html')
        foreach ($name in @($logs + $state + $list + 'notes-of-the-admin.txt')) {
            [System.IO.File]::WriteAllText([System.IO.Path]::Combine($folder, $name), "content of $name")
        }
        Set-HVAnswers @('L', 'n', '', 'L', 'y', '', 'X')
        # When: the entry is chosen twice, the first time with no, the second with yes; then Exit
        Invoke-FirstPage -Cfg (New-HVCfg) | Should -Be 0
        # Then: two zips; the first holds the logs and the state files, the second the VM-list files as well (and the note that L was used);
        # never the other file
        $written = @(Get-HVLineMatch '^OK Written: ')
        $written.Count | Should -Be 2
        $paths = @($written | ForEach-Object { ($_ -replace '^OK Written: ', '') -replace ' \(.*$', '' })
        $paths | ForEach-Object { Split-Path -Leaf $_ } | Should -Match '^HyperV-Node-support_\d{8}-\d{6}(-\d+)?\.zip$'
        Split-Path -Parent $paths[0] | Should -Be $folder
        Get-HVZipNames -Path $paths[0] | Should -Be @($logs + $state + 'CONTENTS.txt' | Sort-Object)
        Get-HVZipNames -Path $paths[1] | Should -Be @($logs + $state + $list + 'CONTENTS.txt' + 'HyperV-Node.helpers.json' | Sort-Object)
        # Then, as measured by the printed lines: the path, the size and the number of files (the list not counted), and what a reader sees
        for ($i = 0; $i -lt 2; $i++) {
            $null = $written[$i] -match '\((\d+\.\d) MB, ([\d,]+) bytes, (\d+) files and their list CONTENTS\.txt\)\.$'
            [long]($Matches[2] -replace ',', '') | Should -Be (New-Object System.IO.FileInfo($paths[$i])).Length
            [int]$Matches[3] | Should -Be ((@(Get-HVZipNames -Path $paths[$i])).Count - 1)
        }
        $said = @(Get-HVLineMatch '^INFO A reader of the zip sees ')
        $said.Count | Should -Be 2
        $said[0] | Should -Not -Match 'VM list'
        $said[1] | Should -Match 'the VM list of both sides'
        @($said | Where-Object { $_ -match 'It holds no password\.$' }).Count | Should -Be 2
    }
    # S-LOG-13 The first file of the zip, CONTENTS.txt, lists the others with their size, time and kind, and says what a reader sees.
    #   Given   the folder of the script holds the log, the detail log and the events file of a run and two files of the wizard, each
    #           last written at a known time; then a log of a run that grows after its facts were read,
    #   When    helper L is chosen (no to the VM list); then a zip is written from the facts read before the log grew,
    #   Then    CONTENTS.txt is the first file of the zip; it names the zip, says what a reader sees, and has one line per other file,
    #           in the zip's order, with the bytes the zip holds of it, its last-written time in UTC and what it is; the grown log is in
    #           the zip with the bytes its line says, not with what was written after,
    #   So that a reader of the zip sees what it holds, how old each file is and what it reveals before opening any file,
    #   As measured by the entries of the zip and their lengths, the files' times, and the lines of CONTENTS.txt.
    It 'S-LOG-13: CONTENTS.txt is the first file of the zip and lists each file with its size, time and kind, as the zip holds it' {
        $folder = Get-HVFolder
        $kinds = [ordered]@{
            'HyperV-Node_20260131-101500.detail.log' = 'the detail log of a run: every line, question, answer, task and error, with its time'
            'HyperV-Node_20260131-101500.events.csv' = 'the Windows events of a run'
            'HyperV-Node_20260131-101500.log' = 'the log of a run: what its window showed'
            'HyperV-Node.answers.json' = 'the answers'; 'HyperV-Node.moves.json.bak' = 'the copy of the record of the moves'
        }
        $time = New-Object DateTime(2026, 1, 31, 10, 20, 30, 250, ([DateTimeKind]::Utc))
        foreach ($name in @($kinds.Keys)) {
            $file = [System.IO.Path]::Combine($folder, $name)
            [System.IO.File]::WriteAllText($file, "content of $name")
            [System.IO.File]::SetLastWriteTimeUtc($file, $time)
        }
        Set-HVAnswers @('n')
        Invoke-SupportZip -Cfg (New-HVCfg) | Should -Be 0
        $path = (@(Get-HVLineMatch '^OK Written: ')[0] -replace '^OK Written: ', '') -replace ' \(.*$', ''
        $read = Read-HVZipList -Path $path
        $read.Names | Should -Be @(@('CONTENTS.txt') + @($kinds.Keys))
        $zipName = Split-Path -Leaf $path
        $read.List[0] | Should -Match ('^' + [regex]::Escape($zipName) + ', written \d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z: 5 files and this list\.$')
        $read.List[1] | Should -BeExactly ('A reader of the zip sees the names of this server, of the cluster and its nodes, of the accounts that ' +
            'signed in and of the VMs that were touched. It holds no password.')
        $want = @(for ($i = 1; $i -lt $read.Names.Count; $i++) {
                $name = $read.Names[$i]
                "$name | $($read.Lengths[$i]) bytes | 2026-01-31T10:20:30.250Z | $($kinds[$name])"
            })
        @($read.List | Select-Object -Skip 4 | Where-Object { $_ }) | Should -Be $want
        for ($i = 1; $i -lt $read.Names.Count; $i++) { $read.Lengths[$i] | Should -Be ("content of $($read.Names[$i])").Length }

        $grow = [System.IO.Path]::Combine($folder, 'HyperV-Node_20260131-111500.log')
        [System.IO.File]::WriteAllText($grow, 'line one')
        $facts = @(Get-SupportFileFacts -Files @($grow))
        [System.IO.File]::AppendAllText($grow, ', and a line written after the facts were read')
        $second = [System.IO.Path]::Combine($folder, 'second.zip')
        Write-SupportZip -Path $second -Facts $facts -List (Get-SupportListText -ZipName 'second.zip' -Facts $facts -WithVmList $false)
        $read = Read-HVZipList -Path $second
        $read.Lengths[1] | Should -Be 8
        @($read.List | Where-Object { $_ -like 'HyperV-Node_20260131-111500.log | *' }) | Should -BeLike '* | 8 bytes | *'
    }
    # S-LOG-17 The files that chapter 2 keeps go into the zip too: the record of step 16 and the parameters of the new cluster without a
    #          yes; the page of step 16 and the notes of steps 11 and 17, which name VMs that no move touched, only after it.
    #   Given   the folder of the script holds the record of the moves of step 16, the parameters of the new cluster, the page of
    #           step 16 and the notes of steps 11 and 17,
    #   When    helper L is chosen with no, and then with yes to the VM list,
    #   Then    the first zip holds the record and the parameters, the second all five; CONTENTS.txt says of each what it is; and a
    #           reader is told of the addresses of the new cluster and its place in Azure, but not when the zip has no parameters,
    #   So that support sees what became of each VM of step 16 without a second file, and the sender knows what they send,
    #   As measured by the entries of both zips, the lines of CONTENTS.txt and the printed line.
    It 'S-LOG-17: the record of step 16 and the parameters of the new cluster are in the zip; what names other VMs of chapter 2 only after the yes' {
        $folder = Get-HVFolder
        $always = [ordered]@{
            'HyperV-Node.cluster-moves.json' = 'the record of the moves of step 16'; 'HyperV-Node.newcluster.json' = 'the parameters of the new cluster'
        }
        $asked = [ordered]@{
            'HyperV-Node.cluster-move.html' = 'the page of step 16'; 'HyperV-Node.drain.json' = 'the notes of step 11: the VMs of a paused node'
            'HyperV-Node.takedown.json' = 'the notes of step 17: what the old cluster leaves'
        }
        foreach ($name in @(@($always.Keys) + @($asked.Keys))) { [System.IO.File]::WriteAllText([System.IO.Path]::Combine($folder, $name), "content of $name") }
        Set-HVAnswers @('n', 'y')
        1..2 | ForEach-Object { Invoke-SupportZip -Cfg (New-HVCfg) | Should -Be 0 }
        $zips = @(Get-HVLineMatch '^OK Written: ' | ForEach-Object { Read-HVZipList -Path (($_ -replace '^OK Written: ', '') -replace ' \(.*$', '') })
        $zips[0].Names | Should -Be @(@('CONTENTS.txt') + @($always.Keys))
        $zips[1].Names | Should -Be @(@('CONTENTS.txt') + @($always.Keys) + @($asked.Keys))
        foreach ($name in @($always.Keys)) { @($zips[0].List | Where-Object { $_ -like "$name | *" }) | Should -BeLike "* | $($always[$name])" }
        foreach ($name in @($asked.Keys)) { @($zips[1].List | Where-Object { $_ -like "$name | *" }) | Should -BeLike "* | $($asked[$name])" }
        $place = 'that were touched, the addresses of the new cluster and its place in Azure'
        $zips[0].List[1] | Should -BeLike "*$place. It holds no password."
        $zips[1].List[1] | Should -BeLike "*$place, and the VM list of both sides with the size of every VM. It holds no password."
        @(Get-HVLineMatch "^INFO A reader of the zip sees .*$place").Count | Should -Be 2
        Get-SupportZipSaid -WithVmList $true -Names @('HyperV-Node.answers.json') | Should -Not -Match 'Azure'
    }
    # S-LOG-14 After a failed task, one line names helper L: at the first page after each such entry, at the end of a run only when the
    #          first page did not say it in this run.
    #   Given   a run whose first page runs a step that ends with a failed task (exit code 3), then Exit; a run that does one step
    #           only, which ends with a failed task; and a run that ends with exit code 0,
    #   When    each run ends,
    #   Then    in the first run the line "A task failed. To send its logs to support, choose L on the first page: ..." comes right
    #           after the failed task, once, and the end of that run does not say it again; the second run says "... start the wizard
    #           again and choose L on the first page: ..." right before its exit line; the third run says nothing of it,
    #   So that whoever meets a failed task learns at that moment how to send its logs to support,
    #   As measured by the INFO lines and their place against the FAIL line and the exit line.
    It 'S-LOG-14: after a failed task one line names helper L, at the first page or at the end of the run, once' {
        Mock Start-Transcript { $Path }
        Mock Stop-Transcript { }
        Mock Invoke-Phase { Write-Line 'FAIL' 'Task 1.4 Probe failed: boom'; 3 }
        Mock Invoke-HyperVNode { & $global:HVRun }
        $hint = '^INFO A task failed\. To send its logs to support, '
        $tail = ': it collects them in one zip \(it only reads, and writes one zip file\)\.$'
        $events = 'INFO Reading the Windows events of the run for the log: this can take a minute.'

        $global:HVRun = { Invoke-FirstPage -Cfg (New-HVCfg) }
        Set-HVAnswers @('1', '', 'X')
        Start-HyperVNode -Bound @{} -ScriptRoot (Get-HVFolder) | Should -Be 3
        $lines = @($global:HVLines)
        @(Get-HVLineMatch $hint).Count | Should -Be 1
        $at = [array]::IndexOf($lines, 'FAIL Task 1.4 Probe failed: boom')
        $lines[$at + 1] | Should -Match ($hint + 'choose L on the first page' + $tail)
        $lines[-2] | Should -Be 'INFO Exit code 3: a task failed.'
        $lines[-1] | Should -Be $events -Because 'the read of the Windows events for the detail log comes last'

        Clear-HVRun
        $global:HVRun = { Invoke-Phase -Number 1 -Cfg (New-HVCfg) }
        Start-HyperVNode -Bound @{} -ScriptRoot (Get-HVFolder) | Should -Be 3
        $lines = @($global:HVLines)
        @(Get-HVLineMatch $hint).Count | Should -Be 1
        $lines[-3] | Should -Match ($hint + 'start the wizard again and choose L on the first page' + $tail)
        $lines[-2] | Should -Be 'INFO Exit code 3: a task failed.'
        $lines[-1] | Should -Be $events

        Clear-HVRun
        $global:HVRun = { 0 }
        Start-HyperVNode -Bound @{} -ScriptRoot (Get-HVFolder) | Should -Be 0
        @(Get-HVLineMatch $hint).Count | Should -Be 0
    }
}
