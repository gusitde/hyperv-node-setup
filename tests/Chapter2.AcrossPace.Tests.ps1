# Step 16 of chapter 2 for real, the time of its moves (S-PACE-1 to -7): the record keeps what the copy of each VM came to, and the scan,
# the page and the marking tell from it how long the next moves take. The stand-ins: Helpers/Extra.Across.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-PaceRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-PaceText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-PacePage {
        $html = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html'))
        return ($html -replace '<[^>]+>', ' ' -replace '&#39;', "'" -replace '\s+', ' ')
    }
    # A move of the record that ended: $GB were copied and read back in $Seconds, and the VM was away for 30 seconds more.
    function script:New-PaceMove {
        param([double]$GB, [int]$Seconds, [string]$From = 'AZL-OLD', [string]$To = 'AZL-NEW', [string]$At = '2026-12-20T10:00:00Z')
        return [ordered]@{ id = [guid]::NewGuid().ToString(); name = 'SRV-OLD'; fromCluster = $From; fromNode = 'AZL-N1'; fromFolder = 'x'; toCluster = $To
            toNode = 'AZN-01'; toFolder = 'y'; startedAt = $At; endedAt = '2026-12-20T11:00:00Z'; result = 'moved by copy'; state = 'Running'; role = ''
            seconds = ($Seconds + 30); bytes = [int64]($GB * 1GB); copySeconds = $Seconds; disks = @(); kept = @(); group = $null }
    }
    $script:Unknown = 'How long a move from AZL-OLD to AZL-NEW takes is not known yet: this step has moved no VM of 1 GB or more on that way.'
}
AfterAll {
    Remove-Variable -Name HVAcross, HVPaceSaid -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: how long the moves take is told from the moves before' {
    BeforeEach { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }

    # Given the copy of a VM came to 20 GB in 200 seconds and its read back took 190; When its move has ended; Then its entry in the record
    # holds the bytes and the 390 seconds; and Given a move that failed; Then its entry holds 0 for both; So that the next times are told
    # from what was measured here; As measured by the record.
    It 'S-PACE-1: the entry of a moved VM holds what its copy came to, and that of a failed move does not' {
        $global:HVAcross.Sum = @{ Bytes = [int64]20GB; Copy = 200.4; Back = 189.7 }
        $null = Invoke-PaceRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $entry = @(Get-HVAcrossRecord)[0]
        $entry.result | Should -Match '\Amoved by copy'
        $entry.bytes | Should -Be ([int64]20GB)
        $entry.copySeconds | Should -Be 390
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        $global:HVAcross.Sum = @{ Bytes = [int64]20GB; Copy = 200.4; Back = 189.7 }
        $global:HVAcross.CopyFails = 'the network path was not found'
        $null = Invoke-PaceRun -Answers 'y', 'y', 'y', 'y', 'y', 'y'
        $entry = @(Get-HVAcrossRecord)[0]
        $entry.result | Should -Match '\Anot moved'
        $entry.bytes | Should -Be 0
        $entry.copySeconds | Should -Be 0
    }

    # Given two moves on this way were measured (30 GB in 600 s, 10 GB in 200 s), each VM away for 30 s more; When the scan has read a VM
    # of 200 GB and one of 20 GB; Then it says what both have and take, the longest one, and the rate with the number of moves; So that
    # whoever plans a night knows how much fits into it; As measured by the lines after the lists.
    It 'S-PACE-3: the scan says how long all VMs take, which one the longest, and from how many moves it is told' {
        Save-HVAcrossMoves -Moves (New-PaceMove -GB 30 -Seconds 600), (New-PaceMove -GB 10 -Seconds 200 -At '2026-12-20T12:00:00Z')
        $global:HVAcross.Mark = @()
        @($global:HVAcross.Rows)[0].usedGB = 200
        $null = Invoke-PaceRun -Answers 'y'
        $text = Get-PaceText
        # 220 GB at 0.05 GB a second is 4400 s, and twice 30 s: 74.3 minutes; 200 GB: 4030 s
        $text | Should -Match ([regex]::Escape('The 2 VM(s) that can move have 220 GB on disk. One after the other, their moves take about 75 min.'))
        $text | Should -Match ([regex]::Escape('Each VM is off during its own move only. The longest: APP-VM-01 with 200 GB, about 68 min.'))
        $text | Should -Match ([regex]::Escape('Told from the last 2 move(s) from AZL-OLD to AZL-NEW: 51 MB/s for the copy and its read back together.'))
    }

    # Given no VM was moved on this way before; When the scan ends; Then it says that the time is not known, and to move one small VM first;
    # So that no time is made up; As measured by the lines after the lists and the page.
    It 'S-PACE-4: without a measure it says so, and how to get one' {
        $global:HVAcross.Mark = @()
        $null = Invoke-PaceRun -Answers 'y'
        $text = Get-PaceText
        $text | Should -Match ([regex]::Escape($script:Unknown))
        $text | Should -Match 'Move one small VM first, then choose this step again: it says the time for every VM then\.'
        $text | Should -Not -Match 'MB/s for the copy'
        Get-PacePage | Should -Match 'APP-VM-01 AZL-N1 Running 4 GB 20 GB not known yet'
    }

    # Given a move of another way, one that copied less than 1 GB, one without a measure (an entry of an older version), and six good ones
    # of which the oldest was slow; When the time is told; Then only the newest five on this way count; So that a time is told from what is
    # like it; As measured by the rate and the number of moves.
    It 'S-PACE-5: another way, a small copy, an entry without a measure and the older ones do not count' {
        $scan = @{ From = @{ Name = 'AZL-OLD' }; To = @{ Name = 'AZL-NEW' } }
        $none = New-PaceMove -GB 30 -Seconds 600
        $none.Remove('bytes'); $none.Remove('copySeconds')
        $wrong = @((New-PaceMove -GB 30 -Seconds 10 -From 'AZL-THIRD'), (New-PaceMove -GB 30 -Seconds 10 -To 'AZL-THIRD'))
        $wrong += @((New-PaceMove -GB 0.9 -Seconds 1), $none)
        Save-HVAcrossMoves -Moves $wrong
        Get-AcrossPace -Scan $scan | Should -BeNullOrEmpty
        $good = @((New-PaceMove -GB 10 -Seconds 9000)) + @(1..5 | ForEach-Object { New-PaceMove -GB 10 -Seconds 100 -At "2026-12-21T1${_}:00:00Z" })
        Save-HVAcrossMoves -Moves (@($good) + @($wrong))
        $pace = Get-AcrossPace -Scan $scan
        $pace.Count | Should -Be 5
        [math]::Round($pace.Rate) | Should -Be ([math]::Round(50GB / 500))
        $pace.Rest | Should -Be 30
    }

    # Given moves on this way were measured; When the page is written; Then each VM has the time of its move beside its size, and the VM of
    # Azure Local itself, which stays, has none; So that the owner of a VM knows for how long it is off; As measured by the page.
    It 'S-PACE-6: the page gives each VM the time of its move' {
        Save-HVAcrossMoves -Moves @(New-PaceMove -GB 30 -Seconds 600)
        $global:HVAcross.Mark = @()
        $named = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f6071829-control-plane-0-1a2b3c4d'
        $own = New-HVAcrossRow -Name $named -Id '33333333-3333-4333-8333-333333333333' -On 'AZL-N2'
        $own.platform = $true
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($own)
        $null = Invoke-PaceRun -Answers 'y'
        $page = Get-PacePage
        $page | Should -Match 'APP-VM-01 AZL-N1 Running 4 GB 20 GB about 8 min'
        $page | Should -Match "4 GB 20 GB - yes it stays: Azure Local's own"
        $page | Should -Match 'the time is told from the VMs that this step has moved on this way before'
    }

    # Given moves on this way were measured and one of two VMs is marked; When the marking has ended; Then the time of the marked one alone
    # is said, before the first question of the run; So that a run is begun only when its time is there; As measured by the order of the
    # lines and the questions.
    It 'S-PACE-7: after the marking the time of the marked VMs is said, before the first question' {
        Save-HVAcrossMoves -Moves @(New-PaceMove -GB 30 -Seconds 600)
        $global:HVPaceSaid = @()
        Mock Read-YesNo { $global:HVPaceSaid += "$Question | $(Get-PaceText)"; $Question -notlike 'Shut running VMs down*' }
        $null = Invoke-PaceRun -Answers 'y'
        $first = @($global:HVPaceSaid | Where-Object { $_ -like 'Shut running VMs down*' })[0]
        $first | Should -Match ([regex]::Escape('The 1 VM(s) that are marked have 20 GB on disk. One after the other, their moves take about 8 min.'))
    }
}

Describe 'A move by copy hands on what its copy came to' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # Given the files of a VM are copied and compared; When the copy ends; Then it hands on the bytes and the seconds of the copy and of the
    # read back, and the engine keeps them with the run and still returns the seconds alone; So that the time is measured and not guessed;
    # As measured by what the two functions return.
    It 'S-PACE-2: the copy hands on its bytes and its seconds, and the engine keeps them' {
        $folder = Join-Path (Get-HVFolder) 'pace'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $folder 'copy'))
        [System.IO.File]::WriteAllBytes((Join-Path $folder 'a.vhdx'), (New-Object byte[] 70000))
        $file = @{ Kind = 'disk'; Leaf = 'a.vhdx'; From = (Join-Path $folder 'a.vhdx'); To = (Join-Path $folder 'copy/a.vhdx')
            Made = $false; Whole = $false; Bytes = [int64]0; Hash = '' }
        $sum = Copy-MoveFiles -List @($file) -Cfg (New-HVCfg)
        $sum.Bytes | Should -Be 70000
        $sum.Copy | Should -BeGreaterThan 0
        $sum.Back | Should -BeGreaterThan 0
        Mock Copy-MoveFiles { @{ Bytes = [int64]70000; Copy = 2.5; Back = 1.5 } }
        Mock Stop-MoveCopyVM { @{ Was = 'Running' } }
        Mock Get-MoveCopyStale { }
        Mock Import-MoveCopy { 'said by the import' }
        Mock Complete-MoveCopy { }
        $run = @{ Stage = 'stopping'; Error = ''; Undo = '' }
        $plan = @{ Row = (New-HVAcrossRow -Name 'APP-VM-01' -Id '11111111-1111-4111-8111-111111111111'); ToLabel = 'AZN-01'; FromLabel = 'AZL-N1' }
        $back = @(Invoke-MoveCopySteps -Plan $plan -Cfg (New-HVCfg) -List @($file) -Run $run)
        $back.Count | Should -Be 1
        $back[0] | Should -BeOfType [int]
        $run.Sum.Bytes | Should -Be 70000
        ($run.Sum.Copy + $run.Sum.Back) | Should -Be 4
    }
}
