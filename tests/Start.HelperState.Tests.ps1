# The helpers of the first page, and how their last use ended (S-HELPERRUN-1 to S-HELPERRUN-12; Start/HelperState.ps1): a helper that was
# used says in its line when that was and how it ended, with the marks of the steps. What a helper does is faked here, except where
# the test is about the helper's own page. Fictional names only. ASCII only: the check mark is built from its number.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Check = [string][char]0x221A
    $script:At = '\(last run \d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\)'
    $script:Cfg = @{ Source = 'a test source' }
    # The first page as it is shown now, as one text.
    function script:Get-HelperPage {
        $global:HVConsole.Clear()
        Set-HVAnswers @('X')
        $null = Read-FirstPageChoice -Cfg $script:Cfg
        return ($global:HVConsole -join "`n")
    }
    # One helper run from the page, by its letter. Returns its exit code.
    function script:Invoke-HelperOf {
        param([string]$Key)
        $entry = @(Get-FirstPageHelpers | Where-Object { $_.Key -eq $Key })[0]
        return [int]@(Invoke-FirstPageEntry -Entry $entry -Cfg $script:Cfg)[-1]
    }
    function script:Get-HelperNote { param([string]$Key) return (Read-HelperState)[$Key] }
}
AfterAll {
    Remove-Variable -Name HVHelperCode -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The first page: how the last use of each helper ended' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        foreach ($name in 'Invoke-CheckRights', 'Invoke-CheckReady', 'Invoke-PrepareMove', 'Show-Settings', 'Invoke-SupportZip', 'Invoke-CatchUpFromPage') {
            Mock $name { $global:HVHelperCode }
        }
        $global:HVHelperCode = 0
    }

    # Given no helper was used yet; When S runs and ends well; Then its line has its short name, the word done and the time in the column of
    # the steps, with the check mark, every other helper says what it is for and has no sign, and no step counts as done by it; So that a
    # person sees on the page what was used, when, and that it went well; As measured by the lines of the page.
    It 'S-HELPERRUN-1: a helper that was used says when, and that it is done, and the others say what they are for' {
        Get-HelperPage | Should -Not -Match 'last run'
        Invoke-HelperOf 'S' | Should -Be 0
        $text = Get-HelperPage
        $text | Should -Match "(?m)^ $($script:Check)   S\) Settings {29}done $($script:At)$"
        $text | Should -Match '(?m)^     1\) Step 1 - Set up this node {12}not run yet$' -Because 'both stand in one column'
        foreach ($key in 'R', 'D', 'T', 'P', 'F', 'L', 'U', 'I', 'C', 'X') {
            $word = [regex]::Escape("$(@($script:FirstPageHelpers | Where-Object { $_.Key -eq $key })[0].Text)")
            $text | Should -Match "(?m)^     $key\) $word$"
        }
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 steps done; chapter 2: 0 of 12 steps done$'
        @($text -split "`n" | Where-Object { $_.Length -gt 98 }).Count | Should -Be 0 -Because 'the page fits the window of a server'
    }

    # Given helpers that end in every way that a run can end; When the page is shown again; Then each line says that way in the words of the
    # steps, with ! in its margin, and a check that found something (R, T) says that not all is OK; So that nobody takes a helper that did
    # not go through for one that did; As measured by the lines.
    It 'S-HELPERRUN-2: a helper that did not end well says how it ended, and carries !' {
        foreach ($one in @(@('R', 1, 'not all OK'), @('T', 1, 'not all OK'), @('P', 2, 'stopped by you'), @('L', 1, 'not complete'),
                @('C', 3, 'a task failed'), @('S', 77, 'ended with code 77'))) {
            $global:HVHelperCode = $one[1]
            Invoke-HelperOf $one[0] | Should -Be $one[1]
            Get-HelperPage | Should -Match "(?m)^ !   $($one[0])\) \S.{35} $($one[2]) $($script:At)$"
        }
        $global:HVHelperCode = 0
        $null = Invoke-HelperOf 'R'
        Get-HelperPage | Should -Match "(?m)^ $($script:Check)   R\) Day 0: validate this server {10}done $($script:At)$" -Because 'the last run counts'
    }

    # Given an update that put a new version into the folder (exit code 11); When the wizard ends with it; Then the note is written already,
    # and says done; the same for an import; So that the first page of the new version shows it; As measured by the file and the line.
    It 'S-HELPERRUN-3: an update and an import are noted before the wizard ends with them' {
        Mock Invoke-UpdateEntry { 11 }
        Mock Invoke-ImportEntry { 11 }
        foreach ($key in 'U', 'I') {
            Set-HVAnswers @($key)
            Invoke-FirstPage -Cfg $script:Cfg | Should -Be 11
            (Get-HelperNote $key).code | Should -Be 11
        }
        Get-HelperPage | Should -Match "(?m)^ $($script:Check)   U\) Update {31}done $($script:At)$"
        Get-HelperPage | Should -Match "(?m)^ $($script:Check)   I\) Import {31}done $($script:At)$"
    }

    # Given D, F, U and I, which were never used, and later each used once; When each is opened and left again without doing anything; Then
    # none gets a note by that, and the note of its last use stays as it was; So that a look into a helper neither says that work was done
    # nor hides how the work ended; As measured by the notes.
    It 'S-HELPERRUN-4: a helper that was opened and left again without doing anything keeps what it said before' {
        Mock Read-FixPage { @{ Rows = @(); Code = $null } }
        Mock Write-FixList { }
        Mock Write-FixNoHelper { }
        Mock Test-HyperVMissing { $false }
        Mock Read-UpdateZipPath { '' }
        Mock Read-ImportFolderPath { '' }
        $leave = { Set-HVAnswers @('2'); $null = Invoke-HelperOf 'D'; Set-HVAnswers @(''); foreach ($k in 'F', 'U', 'I') { $null = Invoke-HelperOf $k } }
        . $leave
        @((Read-HelperState).Keys).Count | Should -Be 0
        foreach ($key in 'D', 'F', 'U', 'I') { Save-HelperResult -Key $key -Code 3 }
        $was = [System.IO.File]::ReadAllText((Get-HelperStatePath))
        . $leave
        [System.IO.File]::ReadAllText((Get-HelperStatePath)) | Should -BeExactly $was
        $global:HVHelperCode = 1
        $null = Invoke-HelperOf 'R'
        (Get-HelperNote 'R').code | Should -Be 1
        $global:HVHelperCode = 0
        $null = Invoke-HelperOf 'S'
        (Get-HelperNote 'S').code | Should -Be 0 -Because 'a look into another helper before it says nothing of this one'
    }

    # Given D and F; When a RAID drive is made in D, and a VM is fixed in F, each with its own end; When D cannot reach the iDRAC; Then each is
    # noted with that end; So that the work done in these pages is seen on the first page; As measured by the notes.
    It 'S-HELPERRUN-5: work done in the storage page and in the fixes is noted, and so is a page that failed' {
        Mock Test-ThisIsClusterNode { $false }
        Mock Stop-AtOpenFolder { $false }
        Mock Open-IdracSession { @{ Name = 'a session' } }
        Mock Close-IdracSession { }
        Mock Read-RaidState { @{ Controllers = @(@{ Id = 'one' }) } }
        Mock Get-RaidPageRecord { @{ Error = ''; LeftOut = @{} } }
        Mock Show-RaidState { }
        Mock Invoke-RaidMake { Set-HelperTask; 0 }
        Set-HVAnswers @('1', '2', '5', '2')
        Invoke-HelperOf 'D' | Should -Be 0
        (Get-HelperNote 'D').code | Should -Be 0
        Mock Open-IdracSession { $null }
        Set-HVAnswers @('1', '2')
        Invoke-HelperOf 'D' | Should -Be 1
        (Get-HelperNote 'D').code | Should -Be 1 -Because 'nothing was chosen in it, and it did not go through'
        Mock Test-HyperVMissing { $false }
        Mock Read-FixPage { @{ Rows = @([pscustomobject]@{ Name = 'APP-VM-01' }); Code = $null } }
        Mock Write-FixList { }
        Mock Write-FixNoHelper { }
        Mock Get-FixRowsOf { if ($Waiting) { return }; $Rows }
        Mock Read-FixVMs { $Rows }
        Mock New-FixStep { @{ Id = 'F.1' } }
        Mock Invoke-FlowSteps { @{ Exit = 0; Rows = @(@{ Result = 'OK' }) } }
        Set-HVAnswers @('1', '')
        Invoke-HelperOf 'F' | Should -Be 0
        (Get-HelperNote 'F').code | Should -Be 0
    }

    # Given the RAID page of D; When no disk was free for a new drive, or a list was opened and left; Then D gets no note; When a drive was made
    # or deleted, and a list was looked at after that; Then the note is that of the work, not of the look; So that D never says done for a
    # drive that nobody made, and never loses what was done to a look; As measured by the note and the line of D.
    It 'S-HELPERRUN-11: the storage page is done when a drive was made or deleted, and a look at a list changes nothing' {
        Mock Test-ThisIsClusterNode { $false }
        Mock Stop-AtOpenFolder { $false }
        Mock Open-IdracSession { @{ Name = 'a session' } }
        Mock Close-IdracSession { }
        Mock Read-RaidState { @{ Controllers = @(@{ Id = 'one'; Disks = @(); Volumes = @() }) } }
        Mock Get-RaidPageRecord { @{ Error = ''; LeftOut = @{} } }
        Mock Show-RaidState { }
        Mock Get-RaidDiskRows { @([pscustomobject]@{ Disk = '0'; Free = $false }) }
        Set-HVAnswers @('1', '2', '5', '2')
        $null = Invoke-HelperOf 'D'
        ($global:HVLines -join ' ') | Should -Match 'No disk is free for a new RAID drive'
        Get-HelperNote 'D' | Should -BeNullOrEmpty
        foreach ($case in @{ Task = 0; Want = 0 }, @{ Task = 3; Want = 3 }) {
            $global:HVHelperCode = $case.Task
            Mock Invoke-RaidMake { Set-HelperTask; $global:HVHelperCode }
            Mock Invoke-RaidDelete { 2 }
            Set-HVAnswers @('1', '2', '1', '5', '1', '1', '5', '2')
            Invoke-HelperOf 'D' | Should -Be $case.Want
            (Get-HelperNote 'D').code | Should -Be $case.Want -Because 'what came after the drive was a look'
        }
        Mock Invoke-RaidMake { 1 }
        Set-HVAnswers @('1', '2', '5', '2')
        Invoke-HelperOf 'D' | Should -Be 1
        (Get-HelperNote 'D').code | Should -Be 1 -Because 'it could not go on: no task began, and that is no look'
    }

    # Given F, and a fix that failed; When another kind is opened after it and no VM is marked; Then the note says that a task failed; So that a
    # look hides no fix that did not go through; As measured by the note.
    It 'S-HELPERRUN-12: a fix that failed stays failed when another kind is only looked at after it' {
        Mock Test-HyperVMissing { $false }
        Mock Read-FixPage { @{ Rows = @([pscustomobject]@{ Name = 'APP-VM-01' }); Code = $null } }
        Mock Write-FixList { }
        Mock Write-FixNoHelper { }
        Mock Get-FixRowsOf { if ($Waiting) { return }; $Rows }
        $global:HVHelperCode = 0
        Mock Read-FixVMs { $global:HVHelperCode++; if ($global:HVHelperCode -eq 1) { $Rows } }
        Mock New-FixStep { @{ Id = 'F.1' } }
        Mock Invoke-FlowSteps { @{ Exit = 3; Rows = @(@{ Result = 'FAIL' }) } }
        Set-HVAnswers @('1', '1', '')
        Invoke-HelperOf 'F' | Should -Be 3
        $global:HVHelperCode | Should -Be 2 -Because 'two kinds were opened'
        (Get-HelperNote 'F').code | Should -Be 3
        $global:HVHelperCode = 0
        Mock Read-FixVMs { $Rows }
        Mock Invoke-FlowSteps { $global:HVHelperCode++; @{ Exit = @(3, 0)[$global:HVHelperCode - 1]; Rows = @() } }
        Set-HVAnswers @('1', '1', '')
        Invoke-HelperOf 'F' | Should -Be 0 -Because 'the fix that was made last went through'
    }
}

Describe 'The notes on the helpers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Show-Settings { 0 }
    }

    # Given a file of notes that is cut in the middle, one that another server wrote, and one with a note that is none; When the page is shown;
    # Then no helper says that it was used, and the page is whole; and When a helper runs; Then the file is whole again; So that a copied
    # folder or a broken file never says what did not happen on this server; As measured by the page and the notes.
    It 'S-HELPERRUN-6: notes that cannot be read, or are of another server, say nothing, and the next use writes them anew' {
        $other = '{ "_computer": "OTHER-01", "S": { "code": 0, "at": "2026-12-01 10:00 UTC+01:00" } }'
        $odd = '{ "_computer": "HV-NODE-01", "S": { "code": "well", "at": 5 }, "L": null, "Settings": { "code": 0, "at": "x" } }'
        foreach ($text in '{ "_computer": "HV-NODE-01", "S": { "co', $other, $odd) {
            [System.IO.File]::WriteAllText((Get-HelperStatePath), $text)
            $page = Get-HelperPage
            $page | Should -Not -Match 'last run'
            $page | Should -Match '(?m)^     S\) Settings: show them, or have the questions asked again$'
        }
        $null = Invoke-HelperOf 'S'
        $file = [System.IO.File]::ReadAllText((Get-HelperStatePath)) | ConvertFrom-Json
        "$($file._computer) $($file.S.code) $(@($file.PSObject.Properties | Where-Object { $_.Name -notlike '_*' }).Count)" | Should -Be 'HV-NODE-01 0 1'
    }

    # Given a folder that a version without these notes updated to this one: the copy of that update stands next to it; When the page is
    # shown; Then U says done with the time of the copy; not for the copy of an update to another version, not while the pages of the folder
    # are old (that update broke off), and a note of U itself wins; So that the update that somebody just did is seen; As measured by the
    # line of U.
    It 'S-HELPERRUN-7: an update by an earlier version is seen by the copy that it left next to the folder' {
        $top = [System.IO.Directory]::CreateDirectory([System.IO.Path]::Combine((Get-HVFolder), 'top')).FullName
        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::Combine($top, 'in use.before-1.0.0-20260101-080000'))
        Mock Get-ScriptFolder { [System.IO.Path]::Combine((Get-HVFolder), 'top', 'in use') }
        $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::Combine($top, 'in use'))
        $guide = [System.IO.Path]::Combine($top, 'in use', 'GUIDE.html')
        [System.IO.File]::WriteAllText($guide, "<p>V $($script:ScriptVersion)</p>")
        Get-HelperPage | Should -Match '(?m)^     U\) Update: put a newer version' -Because 'the only copy is of an update to another version'
        [System.IO.File]::Delete($guide)
        foreach ($stamp in '20260131-101500', '20260202-091500') {
            $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::Combine($top, "in use.before-$($script:ScriptVersion)-$stamp"))
        }
        Get-HelperPage | Should -Match '(?m)^     U\) Update: put a newer version' -Because 'the folder has no pages'
        [System.IO.File]::WriteAllText($guide, '<p>V 1.0.0</p>')
        Get-HelperPage | Should -Match '(?m)^     U\) Update: put a newer version' -Because 'its pages are of the version before'
        [System.IO.File]::WriteAllText($guide, "$('x' * 9000)<p>V $($script:ScriptVersion)</p>$('x' * 90000)")
        Get-HelperPage | Should -Match "(?m)^ $($script:Check)   U\) Update {31}done \(last run 2026-02-02 09:15 UTC[+-]\d\d:\d\d\)$"
        Save-HelperResult -Key 'U' -Code 1
        Get-HelperPage | Should -Match "(?m)^ !   U\) Update {31}not complete $($script:At)$"
    }

    # Given a helper that ends with an error nobody caught, and one whose questions nobody answers any more; Then the first is noted as failed
    # and its error goes on to the end of the run; the second is not noted, as a step is not; So that the page says neither done nor
    # nothing of a helper that broke; As measured by the note and the error.
    It 'S-HELPERRUN-8: a helper that breaks is noted as failed, and a run that nobody could answer is not noted' {
        Mock Show-Settings { throw 'the stand-in broke' }
        { Invoke-HelperOf 'S' } | Should -Throw 'the stand-in broke'
        Get-HelperPage | Should -Match "(?m)^ !   S\) Settings {29}a task failed $($script:At)$"
        Mock Invoke-SupportZip { $script:EmptyAnswers = 40; 0 }
        Mock Test-CanAsk { $script:EmptyAnswers -lt 40 }
        Invoke-HelperOf 'L' | Should -Be 0
        Get-HelperNote 'L' | Should -BeNullOrEmpty
    }

    # Given a helper that was used; When a step is noted, and the wizard starts over; Then the helper still says how it ended, the steps say
    # not run yet, the copy of the start over holds the notes, and the zip for support has them too; So that nothing about the helpers is
    # lost with the notes of the steps; As measured by the notes, the copy and the names of the zip.
    It 'S-HELPERRUN-9: the notes on the helpers stay when a step is noted and when the wizard starts over, and go into the zip for support' {
        $null = Invoke-HelperOf 'S'
        $was = [System.IO.File]::ReadAllText((Get-HelperStatePath))
        Save-PhaseResult -Phase 1 -Code 0
        Invoke-StartOver -Cfg $script:Cfg
        @((Read-PhaseState).Keys).Count | Should -Be 0
        [System.IO.File]::ReadAllText((Get-HelperStatePath)) | Should -BeExactly $was
        $copy = @([System.IO.Directory]::GetDirectories((Get-HVFolder), 'HyperV-Node.before-start-over-*'))[0]
        [System.IO.File]::ReadAllText([System.IO.Path]::Combine($copy, 'HyperV-Node.helpers.json')) | Should -BeExactly $was
        @(Get-SupportFiles -Folder (Get-HVFolder) -WithVmList $false | ForEach-Object { [System.IO.Path]::GetFileName($_) }) |
            Should -Contain 'HyperV-Node.helpers.json'
        Get-SupportFileKind -Name 'HyperV-Node.helpers.json' | Should -Be 'the notes of the helpers'
    }

    # Given a fresh folder in which a helper was used, and an earlier install with notes of its own helpers and with its answers; When the
    # import looks at both and takes the files; Then the two notes are no sign of two installs, the answers come, and the notes of this
    # folder stay; So that a look around in the new folder does not shut the import; As measured by the reason and the files.
    It 'S-HELPERRUN-10: the notes on the helpers do not stop an import, and are not replaced by it' {
        $new = [System.IO.Directory]::CreateDirectory([System.IO.Path]::Combine((Get-HVFolder), 'new')).FullName
        $old = [System.IO.Directory]::CreateDirectory([System.IO.Path]::Combine((Get-HVFolder), 'old')).FullName
        [System.IO.File]::WriteAllText([System.IO.Path]::Combine($new, 'HyperV-Node.helpers.json'), 'of the new folder')
        [System.IO.File]::WriteAllText([System.IO.Path]::Combine($old, 'HyperV-Node.helpers.json'), 'of the earlier install')
        [System.IO.File]::WriteAllText([System.IO.Path]::Combine($old, 'HyperV-Node.answers.json'), 'the answers')
        @(Get-ImportClash -Folder $old -Root $new).Count | Should -Be 0
        $done = Copy-ImportFiles -Folder $old -Root $new
        "$($done.Taken) | $($done.Here)" | Should -Be 'HyperV-Node.answers.json | HyperV-Node.helpers.json'
        [System.IO.File]::ReadAllText([System.IO.Path]::Combine($new, 'HyperV-Node.helpers.json')) | Should -Be 'of the new folder'
    }
}
