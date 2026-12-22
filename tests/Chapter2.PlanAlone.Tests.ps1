# What two windows of the wizard on one folder write and read in the same moment (S-PARAM-26 to -28 and -30 to -32), the notes of a
# file that an older version wrote (S-PARAM-25), a name that stands under one server alone (S-PARAM-29), and a note that could not
# be written (S-INS-21). The other window is a real one: a second session that holds the sign of the file and writes it
# (Helpers/Extra.OtherWindow.ps1). No test reaches a real server or a real iDRAC. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The notes as they stand in the file itself, under the service tags.
    function script:Get-AloneRaw {
        $file = [System.IO.File]::ReadAllText((Get-ChapterTwoParametersPath)) | ConvertFrom-Json
        return "$(ConvertTo-Json -InputObject $file.prepare -Compress)$(ConvertTo-Json -InputObject $file.install -Compress)"
    }
    # The text that the file has after another window did this; the file itself is as before.
    function script:Get-AloneText {
        param([scriptblock]$Did)
        $path = Get-ChapterTwoParametersPath
        $before = [System.IO.File]::ReadAllText($path)
        & $Did
        $after = [System.IO.File]::ReadAllText($path)
        [System.IO.File]::WriteAllText($path, $before)
        return $after
    }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVServers', 'HVServerReads', 'HVKnown', 'HVSwap', 'HVOther', 'HVText', 'HVReads'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Two windows that write in the same moment, and the notes in the file' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 2
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        $script:Path = Get-ChapterTwoParametersPath
        $script:ChapterTwoWait = 10
        $script:Mine = @{ Idrac = @{ Plan = @{ name = 'AZN-01'; serviceTag = 'ABC1231' } } }
    }

    # Given a parameters file that a version before 2.7.0 wrote, with its notes under the numbers of the servers; When it is read;
    # Then every note counts for the server at its place, as before, and one under a number that the list does not have counts for
    # none; and When this version writes the file; Then each note stands under the service tag; and When an older version notes something
    # after that, under a number; Then the newer note is the one that counts; So that an update, and a way back to the old
    # version, never gives a server the note of another one; As measured by the notes in the file and by what the steps read.
    It 'S-PARAM-25: the notes of an older version count by their number, and the first write puts them under the service tags' {
        $file = [System.IO.File]::ReadAllText($script:Path) | ConvertFrom-Json
        $file | Add-Member -NotePropertyName prepare -NotePropertyValue @{ namesToday = [ordered]@{ '1' = 'OLD-N1'; '3' = 'OLD-N3' } } -Force
        $file | Add-Member -NotePropertyName install -NotePropertyValue @{ bootDisks = [ordered]@{ '2' = 3 } } -Force
        [System.IO.File]::WriteAllText($script:Path, (ConvertTo-Json -InputObject $file -Depth 6))
        Get-HVNotesText | Should -Be 'OLD-N1+|+3|+|+|+'
        "$((Read-ChapterTwoParameters).prepare.namesToday.'3')" | Should -Be '' -Because 'the list holds two servers'
        Save-ChapterTwoParameters -Sections ([ordered]@{ who = @{ by = 'somebody' } })
        Get-AloneRaw | Should -Be '{"namesToday":{"ABC1231":"OLD-N1"}}{"bootDisks":{"ABC1232":3}}'
        Get-HVNotesText | Should -Be 'OLD-N1+|+3|+|+|+'
        $text = [System.IO.File]::ReadAllText($script:Path) -replace '("ABC1231":\s*"OLD-N1")', '$1, "1": "NEW-N1"'
        [System.IO.File]::WriteAllText($script:Path, $text)
        Get-HVNotesText | Should -Be 'NEW-N1+|+3|+|+|+'
        # a list alone, in another order, takes no note with it
        $list = @(@{ name = 'AZN-02'; serviceTag = 'ABC1232' }, @{ name = 'AZN-01'; serviceTag = 'ABC1231' })
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $list })
        Get-AloneRaw | Should -Be '{"namesToday":{"ABC1231":"NEW-N1"}}{"bootDisks":{"ABC1232":3}}'
        Get-HVNotesText | Should -Be '+NEW-N1|3+|+|+|+'
    }

    # Given two windows on one folder, and task 9.2 in the one, in which the two servers change places; When the other window notes the
    # name of today of ABC1231 (task 13.1), or that its install has ended (task 14.5), in the moment in which the plan is written;
    # and when it is the other way round; Then the one waits until the other has written, and counts from what the file says by then:
    # the note stands under the new number of its own server, and nothing else is lost; So that task 14.7 always knows which old cluster to
    # ask, and task 14.3 switches no other server off hard; As measured by the notes, the list of the servers, and the sign
    # that is gone at the end.
    It 'S-PARAM-26: two windows that write in the same moment wait for each other: a note is never lost and never under another server' {
        $global:HVText = Get-AloneText { Set-HVOtherWindow -Numbers 2, 1 }
        Mock Get-ChapterTwoServerFacts { $global:HVOther = Start-HVOtherWriter -Path $script:Path -Text $global:HVText; $global:HVServers[$Server].Facts }
        $row = (Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers '1', 'OLD-N1').Rows[0]
        Stop-HVOtherWriter
        "$($row.Result): $($row.Detail)" | Should -Match '\AOK: OLD-N1 \(tag ABC1231\) is server 2 of the parameters;'
        Get-HVNotesText | Should -Be '+OLD-N1|+|+|+|+'
        [System.IO.File]::Delete($script:Path)
        Set-HVPlanFile -Servers 2
        $global:HVOther = Start-HVOtherWriter -Path $script:Path -Text $global:HVText
        Save-ChapterTwoNote -Work { Save-InstallServerDone -Index (Get-IdracServerNumber -Ctx $script:Mine) } -Lost 'not noted'
        Stop-HVOtherWriter
        Get-HVNotesText | Should -Match '\A\+\|\+\|\+\|\+\|\+\d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
        # the other way round: this window writes the plan, the other one the name, next to a name that was there before
        [System.IO.File]::Delete($script:Path)
        Set-HVPlanFile -Servers 2
        $null = Save-ChapterTwoNameToday -Tag 'ABC1232' -Node 'OLD-N2'
        $global:HVText = Get-AloneText { $null = Save-ChapterTwoNameToday -Tag 'ABC1231' -Node 'OLD-N1' }
        $before = Read-ChapterTwoParameters
        $typed = @(@{ order = 1; name = 'AZN-02'; serviceTag = 'ABC1232' }, @{ order = 2; name = 'AZN-01'; serviceTag = 'ABC1231' })
        Mock ConvertTo-ParametersSections { [ordered]@{ servers = $typed } }
        Mock Read-ParametersAll { $Bag.File = $before; $global:HVOther = Start-HVOtherWriter -Path $script:Path -Text $global:HVText }
        Mock Get-ParametersRows { [pscustomobject]@{ Row = 'one' } }
        Invoke-ParametersStep -Ctx @{} -Step @{ Data = @{} }
        Stop-HVOtherWriter
        Get-HVNotesText | Should -Be 'OLD-N2+OLD-N1|+|+|+|+'
        [System.IO.File]::Exists("$($script:Path).lock") | Should -BeFalse
    }

    # Given another window that holds the parameters file, the record of the rights or the record of the paused nodes for longer
    # than this one waits; When this window writes there; Then it says which file the other window is writing, and what to do,
    # and writes nothing; and When the folder takes no new file; Then the words of Windows come at once; So that nobody waits
    # without an end, and no write passes another one; As measured by the words, the time and the files.
    It 'S-PARAM-27: a window that holds a file too long is named, and nothing is written past it' {
        $script:ChapterTwoWait = 0.2
        $drain = @{ Cluster = 'AZL-OLD'; Node = 'OLD-N1'; Vms = @(); Roles = @() }
        $writes = [ordered]@{ (Get-ChapterTwoParametersPath) = { Save-ChapterTwoParameters -Sections ([ordered]@{ who = @{} }) }
            (Get-ChapterTwoGivenPath) = { Add-ChapterTwoGiven -What 'role' -Name 'Reader' -Where 'here' }
            (Get-ChapterTwoDrainRecordPath) = { Save-ChapterTwoDrainRecord -Record $drain } }
        foreach ($path in @($writes.Keys)) {
            $was = ''
            if ([System.IO.File]::Exists($path)) { $was = [System.IO.File]::ReadAllText($path) }
            $sign = New-HVSign -Path $path
            $words = "another window of the wizard has been writing $path for more than 0 seconds: wait until it is done, then choose the task again"
            try { $writes[$path] | Should -Throw $words } finally { $sign.Dispose() }
            $is = ''
            if ([System.IO.File]::Exists($path)) { $is = [System.IO.File]::ReadAllText($path) }
            $is | Should -Be $was -Because $path
        }
        $script:ChapterTwoWait = 30
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        { Open-ChapterTwoSign -Path (Join-Path $script:Path 'no-folder\file.lock') } | Should -Throw '*no-folder*'
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 5
    }

    # Given a parameters file with every section; When a task writes one section, and the file could be read at the first look alone, for
    # another program closes it right after; Then the write goes by that one read: every other section is still there; So that the
    # answers of a person are never lost without a word; As measured by the reads of the write and the sections after it.
    It 'S-PARAM-28: a write reads the file once: it never goes on with a second look that found nothing' {
        $had = @((Read-ChapterTwoParameters).Keys)
        $global:HVReads = 0
        $script:State = ${function:Get-ChapterTwoFileState}
        Mock Get-ChapterTwoFileState {
            $global:HVReads++
            if ($global:HVReads -gt 1) { return @{ State = 'broken'; Sections = [ordered]@{}; Why = 'it is closed for others' } }
            return (& $script:State -Path $Path)
        }
        Save-ChapterTwoParameters -Sections ([ordered]@{ later = @{ by = 'somebody' } })
        $global:HVReads | Should -Be 1
        $global:HVReads = 0
        @((Read-ChapterTwoParameters).Keys) | Should -Be ($had + 'later')
    }

    # Given a file in which the name OLD-N1 stands under the other server, as a list that was changed by hand can leave it; When
    # task 13.1 reads OLD-N1 and proves its service tag; Then the name stands under that server alone, whether it was typed in short or
    # in full; So that tasks 13.3 to 13.5 never take a server for the other one and compare it with itself; As measured by the names.
    It 'S-PARAM-29: a name of today belongs to one server: it goes away where it stood before' {
        foreach ($typed in 'OLD-N1', 'old-n1.corp.example') {
            Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '2' = 'OLD-N1' } } })
            $server = Save-ChapterTwoNameToday -Tag 'ABC1231' -Node $typed
            "$($server.name), $($server.order)" | Should -Be 'AZN-01, 1'
            Get-HVNotesText | Should -Be "$typed+|+|+|+|+"
        }
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '2' = 'OLD-N2' } } })
        $null = Save-ChapterTwoNameToday -Tag 'ABC1231' -Node 'OLD-N1'
        Get-HVNotesText | Should -Be 'OLD-N1+OLD-N2|+|+|+|+'
    }

    # Given the record of a paused node of an old cluster, and another window that writes the file of these records right now:
    # half of the text is in it, or none yet; When task 14.7 asks whose drives these are, and when a write looks whether the file
    # can be read; Then both wait until the other window is through, and find the record; So that no drive is cleared without
    # asking the old cluster, and nobody is told to move a good file aside; As measured by the record and by the doubt.
    It 'S-PARAM-30: a read of the paused nodes waits for the window that writes them' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } } })
        Set-HVNewPaused
        $path = Get-ChapterTwoDrainRecordPath
        $whole = [System.IO.File]::ReadAllText($path)
        foreach ($length in [int]($whole.Length / 2), 0) {
            foreach ($look in { (Get-NewDrivesPauses -Index '1').Node }, { "doubt: $(Get-ChapterTwoDrainFileDoubt)" }) {
                [System.IO.File]::WriteAllText($path, $whole.Substring(0, $length))
                $global:HVOther = Start-HVOtherWriter -Path $path -Text $whole
                $said = & $look
                Stop-HVOtherWriter
                $said | Should -BeIn 'OLD-N1', 'doubt: ' -Because "the other window had written $length signs: $look"
            }
        }
    }

    # Given two servers with their notes, and another window in which they change places: it writes its plan in the moment
    # between the number of a server and its note; When a task reads the name of today of ABC1231 (14.3, 14.7), its boot mirror
    # (14.4), or that an install began or ended on it (14.3, 14.5); Then the other window waits until both are read, the note is
    # the one of ABC1231, and the plan of the other window is there after that; So that task 14.7 asks the right old cluster, and
    # task 14.3 switches no other server off hard; As measured by what each read gives and by the list of the servers after it.
    It 'S-PARAM-31: the number of a server and its note are read from one state of the file' {
        $hour = "$([DateTime]::UtcNow.AddHours(-1).ToString('yyyy-MM-dd HH:mm')) UTC"
        $one = [ordered]@{ '1' = $hour }
        $notes = [ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1'; '2' = 'OLD-N2' } }
            install = [ordered]@{ bootDisks = [ordered]@{ '1' = 5; '2' = 3 }; readBefore = [ordered]@{}; started = $one; done = $one } }
        Save-ChapterTwoParameters -Sections $notes
        Set-HVNewPaused
        $before = [System.IO.File]::ReadAllText($script:Path)
        $swapped = Get-AloneText { Set-HVOtherWindow -Numbers 2, 1 }
        $script:Number = ${function:Get-IdracServerNumber}
        Mock Get-IdracServerNumber {
            $number = & $script:Number -Ctx $Ctx
            if (-not $global:HVOther) { $global:HVOther = Start-HVOtherWaiter -Path $script:Path -Text $global:HVText }
            return $number
        }
        Mock Get-ChapterTwoServerFacts { @{ Tag = 'ABC1231'; Asked = $Server } }
        Mock Get-ServerStop { '' }
        Mock Get-ChapterTwoServerBootDisk { 5 }
        Mock Test-InstallAnswers { $true }
        Mock Read-Answer { '' }
        Mock Save-ChapterTwoScreen { $false }
        Mock Get-NewDrivesOldCluster { @{ Name = "$($Pause.Cluster)"; Node = "$($Pause.Node)"; Volumes = 1; Bad = '' } }
        $script:Mine.Idrac.Plan.address = '10.10.50.11'
        $reads = [ordered]@{ 'OLD-N1' = { (Get-InstallServerNow -Ctx $script:Mine).Name }; '5' = { Read-InstallBootDisk -Ctx $script:Mine }
            'True' = { $step = @{ Data = @{}; What = @() }; Set-InstallShutBlind -Ctx $script:Mine -Step $step; $step.Data.Force }
            "AZN-01 was installed by this wizard ($hour), and its new system answers at 10.10.50.11" = { Get-InstallDoneReason -Ctx $script:Mine }
            'These drives were the share of OLD-N1 in the storage of the cluster AZL-OLD. Read now,' = { @(Get-NewDrivesOldLines -Ctx $script:Mine)[0] } }
        foreach ($want in $reads.Keys) {
            [System.IO.File]::WriteAllText($script:Path, $before)
            $global:HVText = $swapped
            $global:HVOther = $null
            $said = "$(& $reads[$want])"
            Stop-HVOtherWriter
            $said | Should -BeLike "$want*"
            (@((Read-ChapterTwoParameters).servers.serviceTag) -join ',') | Should -Be 'ABC1232,ABC1231' -Because "the other window has written: $want"
        }
    }

    # Given another window that holds the sign of a file for more than a second and lets go of it, while another program still
    # looks at the sign: Windows then keeps it a moment longer, and refuses it to everybody with other words; When this window
    # writes the file; Then it waits until the sign is gone, and writes; So that no task fails on a sign that goes away by itself;
    # As measured by the write, and by what Windows said meanwhile.
    It 'S-PARAM-32: a sign that is on its way out is waited for, also after a long wait for the other window' {
        $open = {
            param([System.IO.FileMode]$Mode, [System.IO.FileOptions]$Options)
            $how = @("$($script:Path).lock", $Mode, [System.IO.FileAccess]'Read', [System.IO.FileShare]'ReadWrite, Delete', 1, $Options)
            New-Object System.IO.FileStream $how
        }
        $window = & $open 'OpenOrCreate' 'DeleteOnClose'
        $program = & $open 'Open' 'None'
        $shell = [powershell]::Create()
        $null = $shell.AddScript({
                param($Window, $Program, $Path)
                [System.Threading.Thread]::Sleep(1400)
                $Window.Dispose()
                [System.Threading.Thread]::Sleep(300)
                try { [System.IO.File]::OpenRead($Path).Dispose(); 'open' } catch { $_.Exception.GetBaseException().GetType().Name }
                $Program.Dispose()
            }).AddArgument($window).AddArgument($program).AddArgument("$($script:Path).lock")
        $run = $shell.BeginInvoke()
        try { Save-ChapterTwoParameters -Sections ([ordered]@{ later = @{ by = 'somebody' } }) }
        finally { $said = $shell.EndInvoke($run); $shell.Dispose() }
        "$said" | Should -Be 'UnauthorizedAccessException' -Because 'Windows had the sign on its way out'
        "$((Read-ChapterTwoParameters).later.by)" | Should -Be 'somebody'
        [System.IO.File]::Exists("$($script:Path).lock") | Should -BeFalse
    }

    # Given an install that ends, or begins, or a server that is read before it is shut down, while another window holds the
    # parameters file for longer than this one waits; When the note is written; Then the task goes on, and says in one line what could not
    # be noted, what follows from that, and why; So that nobody is surprised when the wizard offers to install a finished server again;
    # As measured by the lines.
    It 'S-INS-21: a note of the install that could not be written is said, with what follows from it' {
        $script:ChapterTwoWait = 0.1
        $sign = New-HVSign -Path $script:Path
        try {
            $global:HVInstall.Answers = $true
            $install = @{ Plan = @{ Name = 'AZN-01'; Address = '10.10.50.11' }; Begun = $false }
            $ctx = @{ Idrac = @{ Plan = $script:Mine.Idrac.Plan; Session = @{} }; Install = $install }
            Mock Get-ChapterTwoMedia { @{ Inserted = $false } }
            Mock Get-InstallReadBytes { [long]::MaxValue }
            (Test-InstallRunStep -Ctx $ctx -Step @{ Data = @{ Sign = 'called' } }).Ok | Should -BeTrue
            Save-InstallBegun -Ctx $ctx
            Set-InstallShutRead -Ctx $ctx -Step @{ What = @() } -Now @{ Name = 'OLD-N1'; Disk = 5 }
        }
        finally { $sign.Dispose() }
        $said = @($global:HVLines | Where-Object { $_ -like 'WARN *' })
        $said.Count | Should -Be 3
        $said[0] | Should -Match 'AZN-01 is installed: when you choose step 14 again for it, the wizard offers to install it once more\. Answer no then'
        $said[1] | Should -Match 'the install of AZN-01 has begun\. If it breaks off, .* switches nothing off hard: do that at the iDRAC then'
        $said[2] | Should -Match 'The old note that an install began on AZN-01 could not be taken away'
        foreach ($line in $said) { $line | Should -Match '\(the reason: another window of the wizard has been writing ' }
    }
}
