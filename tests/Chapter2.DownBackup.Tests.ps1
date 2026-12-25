# Step 17 of chapter 2, task 17.2: the four questions about the backup, and the line U-3 (S-DOWN-48, S-DOWN-49). After the release every VM lives
# on one server until the next one has joined, so nobody releases a server on the word of a backup from which no VM was ever restored.
# The stand-in: Helpers/Extra.DownFiles.ps1. No test reaches a server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # A day so many days from today, as it is typed.
    function script:Get-BackupDay { param([int]$Days) return [DateTime]::Now.AddDays($Days).ToString('yyyy-MM-dd') }
    # The questions about the backup, answered with these texts. Returns what the page said.
    function script:Invoke-BackupAsk {
        param([string[]]$Answers)
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts) { $list.Clear() }
        Set-HVAnswers $Answers
        Read-DownBackup -Ctx @{}
        return (($global:HVConsole -join ' ') -replace '\s+', ' ')
    }
    function script:Get-BackupLine { $line = Get-DownBackupLine -Ctx @{}; return "$($line.Result): $($line.Found)" }
    # One field of the answers in the list, written by hand. An empty text for a list means that nobody answered it.
    function script:Set-BackupField {
        param([string]$Name, $Value)
        $now = (Read-GuardFile -Kind 'takedown')['backup']; $new = [ordered]@{}
        foreach ($key in 'name', 'without', 'restoredVm', 'restoredOn', 'by', 'at', 'vms') { $new[$key] = $now.$key }
        $new[$Name] = $Value
        Save-DownSections -Sections ([ordered]@{ backup = $new })
    }
    $script:Good = @('Weekly job on share Backup2', 'WEB-01', 'APP-VM-03', (Get-BackupDay -11))
}
AfterAll { Remove-Variable -Name 'HVOldFiles', 'HVOldVolume' -Scope Global -ErrorAction SilentlyContinue; Restore-HVEnvironment }

Describe 'Step 17, task 17.2: the backup of the VMs' {
    BeforeEach { Reset-HV; Install-HVMocks; Set-HVOldWorld; Install-HVOldFilesMocks }

    # Given the VMs of the lists, of which one was given up; When the questions are answered with a name of one letter, a VM that was given up, one that
    # nobody knows, a restored VM that was said not to be in the backup, a date in another form and a day in the future, each followed by a right
    # answer; Then every wrong one is refused with its reason and asked again, and the right ones are kept as the lists write them; So that the
    # release does not rest on a backup that nobody ever restored; As measured by the questions, the section backup and U-3.
    It 'S-DOWN-48: an answer that cannot be true is asked again, and the right ones are kept' {
        $page = Invoke-BackupAsk @('x', 'Weekly job on share Backup2', 'LAB-09', 'web-01; payroll-01', 'NOBODY-01', 'WEB-01', 'app-vm-03', '12.12.2026',
            (Get-BackupDay 2), (Get-BackupDay -11))
        $global:HVPrompts.Count | Should -Be 10
        $page | Should -Match 'The VMs of the lists \(3\): APP-VM-03; PAYROLL-01; WEB-01\.'
        foreach ($said in "'x' cannot be used: the name of a backup, a job or a place has 3 to 120 characters",
            "'LAB-09' cannot be used: no VM of the lists has this name: LAB-09", "'NOBODY-01' cannot be used: no VM of the lists has this name",
            "'WEB-01' cannot be used: it was said just now that this VM is not in the backup",
            "'12.12.2026' cannot be used: a date is typed as year-month-day, like 2026-12-12", 'this day has not come yet by the clock of this server') {
            $page | Should -Match ([regex]::Escape($said))
        }
        $back = Get-DownBackup
        "$($back.Name)|$($back.Without)|$($back.RestoredVm)|$($back.RestoredOn)|$($back.By)" |
            Should -Be "Weekly job on share Backup2|PAYROLL-01 WEB-01|APP-VM-03|$(Get-BackupDay -11)|CORP\hvadmin"
        $back.At | Should -Match '\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z'
        Get-BackupLine | Should -Match ("\AOK: CORP\\hvadmin said on .+ UTC of the backup 'Weekly job on share Backup2': 2 of 3 VMs have NO BACKUP: " +
            'PAYROLL-01; WEB-01; APP-VM-03 was restored from it on \d{4}-\d\d-\d\d, 11 day\(s\) ago\z')
    }

    # Given the answers of an earlier run; When the questions come again and Enter is pressed four times, when another backup is named, and when a VM came
    # to the lists since; Then Enter keeps every answer, another backup gets no proposal from the old one, and for the new VM nobody is said to
    # have answered; So that a person does not type everything again, and no answer about one backup stands for another; As measured by the
    # texts of the questions and by the list.
    It 'S-DOWN-48: a later run proposes the answers, but only while they are about the same backup and the same VMs' {
        $null = Invoke-BackupAsk $script:Good
        $null = Invoke-BackupAsk @('', '', '', '')
        @($global:HVPrompts) | Should -Be @('  The backup that holds the VMs: its name, and where it is [Weekly job on share Backup2]',
            '  The VMs that are not in it, with commas, or none [WEB-01]', '  The VM that was restored from it [APP-VM-03]',
            "  The day of that restore, like 2026-12-12 [$(Get-BackupDay -11)]")
        $back = Get-DownBackup
        "$($back.Name)|$($back.Without)|$($back.RestoredVm)" | Should -Be 'Weekly job on share Backup2|WEB-01|APP-VM-03'
        $back.RestoredOn | Should -Be (Get-BackupDay -11)
        $null = Invoke-BackupAsk @('Another job', '', '', '')
        @($global:HVPrompts | Select-Object -Skip 1 | Where-Object { $_ -notmatch '\(Enter = no answer\)\z' }).Count | Should -Be 0
        Get-BackupLine | Should -Be ('MISSING: nobody said which VMs are not in it; nobody said which VM was restored from it; the day of the restore ' +
            'is missing')
        $null = Invoke-BackupAsk $script:Good
        $global:HVOldFiles.Down.Vms += @{ Id = 'id-new'; Name = 'APP-VM-07'; From = @(); Where = 'new'; On = ''; Paths = @() }
        $null = Invoke-BackupAsk @('', 'none', '', '')
        "$($global:HVPrompts[1])|$($global:HVPrompts[2])" | Should -Be ('  The VMs that are not in it, with commas, or none (Enter = no answer)|' +
            '  The VM that was restored from it [APP-VM-03]')
        Get-BackupLine | Should -Match '\AOK: .+: it holds all 4 VMs; APP-VM-03 was restored'
    }

    # Given a VM whose name holds a comma; When it is named as not in the backup, alone, and with another one behind a semicolon; Then it is taken as one
    # name both times; and when three answers in a row cannot be used, the question stays open and the next one comes; So that every VM can be
    # named, and nobody is held at a question for ever; As measured by the list and the questions.
    It 'S-DOWN-48: a name with a comma can be typed, and after three answers that cannot be used the question stays open' {
        $global:HVOldFiles.Down.Vms += @{ Id = 'id-odd'; Name = 'OLD, FILES'; From = @(); Where = 'loaner'; On = ''; Paths = @() }
        $null = Invoke-BackupAsk @('Weekly job', 'old, files', 'APP-VM-03', (Get-BackupDay 0))
        (Get-DownBackup).Without | Should -Be @('OLD, FILES')
        Get-BackupLine | Should -Match '1 of 4 VMs have NO BACKUP: OLD, FILES; .+, 0 day\(s\) ago\z'
        $null = Invoke-BackupAsk @('Weekly job', 'old, files; WEB-01', 'APP-VM-03', (Get-BackupDay 0))
        (Get-DownBackup).Without | Should -Be @('OLD, FILES', 'WEB-01')
        [System.IO.File]::Delete((Get-GuardFilePath -Kind 'takedown'))
        $page = Invoke-BackupAsk @('Weekly job', 'one', 'two', ',', 'APP-VM-03', (Get-BackupDay -1))
        $page | Should -Match 'Three answers could not be used: this question stays open\.'
        $page | Should -Match "',' cannot be used: it names no VM: type none when every VM is in the backup"
        $global:HVPrompts.Count | Should -Be 6
        Get-BackupLine | Should -Be 'MISSING: nobody said which VMs are not in it'
    }

    # Given complete answers; When one of them is taken away, when a VM came to the lists later, when the restored VM is in none of the lists or not in the
    # backup by the same answers, and when the day has not come by the clock; Then U-3 is MISSING each time and says what; and without a VM in the
    # lists it is NOT CHECKED; So that task 17.6 never releases a server on an answer that is no longer true; As measured by U-3.
    It 'S-DOWN-49: an answer that is missing, or that no longer fits the lists, is told by its name' {
        Get-DownBackup | Should -BeNullOrEmpty
        Get-BackupLine | Should -Be 'MISSING: nothing was answered yet'
        $null = Invoke-BackupAsk $script:Good
        Get-BackupLine | Should -Match '\AOK: '
        foreach ($case in @('name', '', 'the name of the backup is missing'), @('without', $null, 'nobody said which VMs are not in it'),
            @('restoredVm', '', 'nobody said which VM was restored from it'),
            @('restoredVm', 'LAB-09', 'the VM that was restored, LAB-09, is in none of the lists'),
            @('restoredVm', 'WEB-01', 'WEB-01 cannot be restored from a backup that does not hold it'),
            @('restoredOn', '', 'the day of the restore is missing'), @('restoredOn', 'soon', 'the day of the restore is missing'),
            @('restoredOn', (Get-BackupDay 3), "the day of the restore, $(Get-BackupDay 3), has not come yet by the clock of this server")) {
            $null = Invoke-BackupAsk $script:Good
            Set-BackupField -Name $case[0] -Value $case[1]
            Get-BackupLine | Should -Be "MISSING: $($case[2])" -Because "$($case[0]) is '$($case[1])'"
        }
        $null = Invoke-BackupAsk $script:Good
        $global:HVOldFiles.Down.Vms += @{ Id = 'id-new'; Name = 'APP-VM-07'; From = @(); Where = 'new'; On = ''; Paths = @() }
        Get-BackupLine | Should -Be 'MISSING: 1 VM(s) came to the lists after the answer: APP-VM-07'
        $global:HVOldFiles.Down.Vms = @()
        Get-BackupLine | Should -Be 'NOT CHECKED: task 17.1 named no VM in this run, so nobody can say what a backup must hold'
        Invoke-BackupAsk @('Another job', 'none') | Should -Be ''
        "$($global:HVPrompts.Count) $((Get-DownBackup).Name)" | Should -Be '0 Weekly job on share Backup2' -Because 'nothing is asked without a VM'
    }

    # Given a list with a yes and answers about the backup; When task 17.6 has the three lines read again; Then they come back without a question and
    # without a word written into the list, and when a server is silent, or the list cannot be read, they come back as NOT CHECKED and nothing is
    # thrown; So that 17.6 can read everything again right before it writes a release; As measured by the lines, the questions and the file.
    It 'S-DOWN-49: Get-DownFileLines asks nothing, writes nothing and never throws' {
        Set-HVOldRecords
        $null = Invoke-HVEntryRun -Key 17 -Ids '17.2' -Answers (@('yes') + $script:Good)
        $was = [System.IO.File]::ReadAllText((Get-GuardFilePath -Kind 'takedown'))
        $global:HVPrompts.Clear()
        $lines = @(Get-DownFileLines -Ctx @{})
        @($lines | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('U-1 OK', 'U-2 OK', 'U-3 OK')
        @($global:HVOldFiles.Down.FileLines).Count | Should -Be 3
        $global:HVPrompts.Count | Should -Be 0
        [System.IO.File]::ReadAllText((Get-GuardFilePath -Kind 'takedown')) | Should -Be $was
        $global:HVOldFiles.Fails['AZL-N2 node'] = 'It is off.'
        $lines = @(Get-DownFileLines -Ctx @{})
        @($lines | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('U-1 NOT CHECKED', 'U-2 NOT CHECKED', 'U-3 OK')
        $lines[0].Found | Should -Match '\A1 not read: AZL-N2: its drives were not read \(It is off\)\z'
        [System.IO.File]::WriteAllText((Get-GuardFilePath -Kind 'takedown'), 'no list')
        @(Get-DownFileLines -Ctx @{} | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('U-1 NOT CHECKED', 'U-2 NOT CHECKED', 'U-3 NOT CHECKED')
        @($global:HVOldFiles.Down.FileLines | Where-Object { $_.Result -eq 'OK' }).Count | Should -Be 0
    }
}
