# Step 5, a move by copy that keeps the old disk files at the source: what stands around the six scenarios of Move.Keep.Tests.ps1.
# A no works as before, the files are noted before the VM starts, what the record takes as a kept file, when the stop on a move back
# applies, what the clean-up will not offer, the other direction, a removal that fails, and when the page shows the choice.
# The files are real files in the temp folder of the test (Helpers/Extra.MoveKeep.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Choice = 'Remove the old files that earlier moves kept'
    $script:Folder = 'C:\ClusterStorage\Volume1\APP-VM-01'
    $script:Stop = @{ Vm = $null; Ran = $true; Beat = '' }
}
AfterAll { Restore-HVEnvironment }

Describe 'The move by copy and the old disk files' {
    BeforeEach { Initialize-HVKeep; Mock Remove-VM { } }

    It 'a no removes the old disk files as before, and the plan names none' {
        $plan = New-HVKeepPlan -Keep $false
        $list = @(New-HVKeepList -Plan $plan)
        Mock Start-MoveCopyVM { }
        Complete-MoveCopy -Plan $plan -Cfg @{ CopyVerify = 'hash' } -Stop $script:Stop -List $list
        @(Get-HVKeepState) | Should -Be @('gone', 'gone')
        @($plan.Kept).Count | Should -Be 0
        @(Get-HVLineMatch '^INFO The old disk files on AZL-N1 are removed: the VM is the copy now').Count | Should -Be 1
        @(Get-HVLineMatch '^WARN Kept on ').Count | Should -Be 0
    }
    It 'the kept files are noted as soon as the VM is off its source, also when it does not start at the other side' {
        $plan = New-HVKeepPlan -Keep $true
        $list = @(New-HVKeepList -Plan $plan)
        Mock Start-MoveCopyVM { throw 'not enough memory' }
        { Complete-MoveCopy -Plan $plan -Cfg @{ CopyVerify = 'hash' } -Stop $script:Stop -List $list } | Should -Throw '*did not start there*'
        @($plan.Kept) | Should -Be $global:HVKeepDisks
        @(Get-HVKeepState | Where-Object { $_ -eq 'gone' }).Count | Should -Be 0
    }
    It 'a yes keeps the files also when the copies are compared by their size only, and the setting stays as it is' {
        $plan = New-HVKeepPlan -Keep $true
        $list = @(New-HVKeepList -Plan $plan)
        $cfg = @{ CopyVerify = 'size' }
        Mock Start-MoveCopyVM { }
        Complete-MoveCopy -Plan $plan -Cfg $cfg -Stop $script:Stop -List $list
        $cfg.CopyVerify | Should -Be 'size'
        @($plan.Kept) | Should -Be $global:HVKeepDisks
        @(Get-HVLineMatch '^WARN Kept on AZL-N1: ').Count | Should -Be 2
    }
    It 'the words of the move task say what becomes of the old disk files: removed, or kept as the run asked' {
        $plan = New-HVKeepPlan -Keep $false
        (Get-MoveCopyWords -Plan $plan)[-1] |
            Should -Match 'only then is it taken off AZL-N1 and its old disk files removed, unless another VM uses one of them\.\z'
        $plan.Keep = $true
        $stay = 'taken off AZL-N1 and its old disk files stay there, as no yes was typed to delete them: a second copy'
        (Get-MoveCopyWords -Plan $plan)[-1] | Should -Match $stay
    }
    It 'a disk whose path the record does not take is kept too, and its WARN line says that it must be removed by hand' {
        $plan = New-HVKeepPlan -Keep $true
        $odd = 'C:\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01.disk'
        Set-MovePlanKept -Plan $plan -List @(@{ Kind = 'disk'; Source = $odd }, @{ Kind = 'disk'; Source = $global:HVKeepDisks[0] })
        @($plan.Kept) | Should -Be @($global:HVKeepDisks[0])
        Write-MoveKept -Plan $plan -Old @(@{ Kind = 'disk'; Source = $odd })
        @(Get-HVLineMatch ('^WARN Kept on AZL-N1: ' + [regex]::Escape($odd) + '.*cannot name this path: remove the file by hand later')).Count | Should -Be 1
    }
}

Describe 'What the record takes as a kept file' {
    BeforeEach { Initialize-HVKeep }

    It 'a list of drive paths of virtual disks, each once: nothing else is read as kept' {
        $good = @('C:\ClusterStorage\Volume1\A\a.vhdx', 'V:\Hyper-V\B\b.VHD', 'C:\ClusterStorage\Volume1\A\a.avhdx')
        $bad = @('C:\Windows\System32\config\SAM', 'C:\ClusterStorage\Volume1\..\x.vhdx', '\\evil\C$\x.vhdx', 'C:\a\b.vhdx.txt', 'x.vhdx', 7, $null)
        @(Get-RecordKept -Value @($good + $bad + @($good[0]))) | Should -Be $good
        @(Get-RecordKept -Value 'C:\ClusterStorage\Volume1\A\a.vhdx').Count | Should -Be 0
        @(Get-RecordKept -Value $null).Count | Should -Be 0
        @(Get-RecordKept -Value 5).Count | Should -Be 0
    }
    It 'an entry read from the record keeps the time its files were removed, and such an entry is not open any more' {
        $entry = New-HVKeepEntry -More @{ keptGone = '2026-12-10 09:15' }
        $back = ConvertTo-MoveEntry -Entry ((ConvertTo-Json -InputObject $entry -Depth 6) | ConvertFrom-Json)
        $back.keptGone | Should -Be '2026-12-10 09:15'
        @(Get-MoveKeptEntries -Record @{ Moves = @($back) }).Count | Should -Be 0
        @(Get-MoveKeptEntries -Record @{ Moves = @((New-HVKeepEntry), (New-HVKeepEntry -Kept @())) }).Count | Should -Be 1
        @(Get-MigrationNotes -Row @{ Entry = $back; Now = $null; Last = $false; Moved = $true }) |
            Should -Contain 'old files kept at the source (AZL-N1) were removed on 2026-12-10 09:15'
    }
    It 'a file that is asked for with a path the record would not take is never looked at' {
        (Get-MoveKeptFile -Fqdn '' -Path 'C:\Windows\System32\config\SAM').State | Should -Be 'unread'
        Should -Invoke ConvertTo-MoveCopyPath -Times 0 -Exactly
    }
}

Describe 'The stop on a move into a folder with kept files' {
    BeforeEach { Initialize-HVKeep; $script:Record = @{ Moves = @((New-HVKeepEntry)) } }

    It 'applies while a kept file is there, and no longer once the files were removed by hand' {
        $null = Add-HVKeepDisks
        Get-MoveKeptBlocker -Record $script:Record -Folder $script:Folder -Fqdn $global:HVKeepNode | Should -Match 'holds the old disk files'
        foreach ($path in $global:HVKeepDisks) { [System.IO.File]::Delete((Get-HVKeepOpen -Path $path -Fqdn $global:HVKeepNode)) }
        Get-MoveKeptBlocker -Record $script:Record -Folder $script:Folder -Fqdn $global:HVKeepNode | Should -Be ''
    }
    It 'a node that does not answer counts as holding them: a share that cannot be reached never looks like a file that is gone' {
        $global:HVKeepDown = @($global:HVKeepNode)
        Get-MoveKeptBlocker -Record $script:Record -Folder $script:Folder -Fqdn $global:HVKeepNode | Should -Match 'holds the old disk files'
    }
    It 'does not apply to another folder, to the other side, or to an entry whose files were removed' {
        $null = Add-HVKeepDisks
        Get-MoveKeptBlocker -Record $script:Record -Folder 'C:\ClusterStorage\Volume1\APP-VM-02' -Fqdn $global:HVKeepNode | Should -Be ''
        Get-MoveKeptBlocker -Record $script:Record -Folder $script:Folder -Fqdn '' | Should -Be ''
        $script:Record.Moves[0].keptGone = '2026-12-10 09:15'
        Get-MoveKeptBlocker -Record $script:Record -Folder $script:Folder -Fqdn $global:HVKeepNode | Should -Be ''
    }
}

Describe 'The clean-up of kept files' {
    BeforeEach { Initialize-HVKeep }

    It 'does not offer a file that a VM of the source side uses now' {
        $before = @(Add-HVKeepDisks)
        $run = New-HVKeepRun -Entries @(New-HVKeepEntry) -Used @($global:HVKeepDisks[1].ToUpperInvariant())
        Set-HVDefaultAnswer 'yes'
        Invoke-MoveKept -Run $run | Should -Be 1
        @(Get-HVLineMatch '^WARN The old files of APP-VM-01 are not offered: a VM uses .*APP-VM-01-data\.vhdx now: it is not an old file any more').Count |
            Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
    }
    It 'does not offer files on a node that step 5 cannot use, or files that cannot be looked at' {
        $before = @(Add-HVKeepDisks)
        $run = New-HVKeepRun -Entries @((New-HVKeepEntry -More @{ from = 'AZL-N9' }))
        Invoke-MoveKept -Run $run | Should -Be 1
        @(Get-HVLineMatch '^WARN The old files of APP-VM-01 are not offered: its old files are on AZL-N9, and step 5 cannot use that node now').Count |
            Should -Be 1
        $run = New-HVKeepRun -Entries @(New-HVKeepEntry)
        $global:HVKeepDown = @($global:HVKeepNode)
        Invoke-MoveKept -Run $run | Should -Be 1
        @(Get-HVLineMatch '^WARN The old files of APP-VM-01 are not offered: its old files on AZL-N1 could not be looked at').Count | Should -Be 1
        $global:HVKeepDown = @()
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
    }
    It 'an entry whose files are all gone already gets its note without a question' {
        $entry = New-HVKeepEntry
        $run = New-HVKeepRun -Entries @($entry)
        $null = Get-HVKeepOpen -Path 'C:\' -Fqdn $global:HVKeepNode
        Invoke-MoveKept -Run $run | Should -Be 0
        @(Get-HVLineMatch '^INFO The old files of APP-VM-01 are not there any more: the record of the moves says so now').Count | Should -Be 1
        $entry.keptGone | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\z'
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'a removal that fails leaves the entry open, says which file is still there, and can be tried again in place' {
        $null = Add-HVKeepDisks
        $entry = New-HVKeepEntry
        $run = New-HVKeepRun -Entries @($entry)
        Mock Remove-Item { throw 'the file is in use' }
        Set-HVAnswers @('yes', '')
        Invoke-MoveKept -Run $run | Should -Be 3
        @(Get-HVLineMatch '^FAIL .*the file is in use').Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match 'r = try this task again' }).Count | Should -Be 1
        $entry.keptGone | Should -Be ''
        @(Get-HVKeepState | Where-Object { $_ -eq 'gone' }).Count | Should -Be 0
    }
    It 'a removal that stopped half way is finished when the task is tried again: a file that is gone already is passed over' {
        $null = Add-HVKeepDisks
        $entry = New-HVKeepEntry
        $run = New-HVKeepRun -Entries @($entry)
        $global:HVKeepTries = 0
        Mock Remove-Item {
            $global:HVKeepTries++
            if ($global:HVKeepTries -eq 2) { throw 'the file is in use' }
            if (-not [System.IO.File]::Exists($LiteralPath)) { throw 'the path is not there' }
            [System.IO.File]::Delete($LiteralPath)
        }
        Set-HVAnswers @('yes', 'r')
        Invoke-MoveKept -Run $run | Should -Be 0
        @(Get-HVLineMatch '^FAIL .*the file is in use').Count | Should -Be 1
        $global:HVKeepTries | Should -Be 3
        @(Get-HVKeepState) | Should -Be @('gone', 'gone')
        $entry.keptGone | Should -Not -Be ''
    }
    It 'does not offer files on the cluster while step 5 does not use every node: the VMs there cannot be asked' {
        $before = @(Add-HVKeepDisks)
        $run = New-HVKeepRun -Entries @(New-HVKeepEntry)
        $run.Others = @(@{ Name = 'AZL-N3'; Why = 'live migration is off there' })
        Set-HVDefaultAnswer 'yes'
        Invoke-MoveKept -Run $run | Should -Be 1
        @(Get-HVLineMatch '^WARN The old files of APP-VM-01 are not offered: the VMs on AZL-N3 could not be asked whether one of them uses').Count |
            Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
    }
    It 'two VMs, a yes for the first and a no for the second: one row per VM in the table, the second keeps its files, exit 2' {
        $null = Add-HVKeepDisks
        $two = 'C:\ClusterStorage\Volume1\APP-VM-02\Virtual Hard Disks\APP-VM-02.vhdx'
        $null = Add-HVKeepFile -Path $two -Fqdn $global:HVKeepNode
        $first = New-HVKeepEntry
        $second = New-HVKeepEntry -Kept @($two) -More @{ vm = 'APP-VM-02'; id = '7a2d3c4b-5e6f-4a71-9b8c-0d1e2f3a4b5c' }
        $run = New-HVKeepRun -Entries @($first, $second)
        Set-HVAnswers @('yes', 'no')
        Invoke-MoveKept -Run $run | Should -Be 2
        (Get-HVConsoleMatch '^  K\.1 +Remove the old files: APP-VM-01 +OK ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  K\.2 +Remove the old files: APP-VM-02 +SKIP ').Count | Should -Be 1
        @(Get-HVKeepState) | Should -Be @('gone', 'gone')
        Test-HVKeepFile -Path $two -Fqdn $global:HVKeepNode | Should -BeTrue
        $first.keptGone | Should -Not -Be ''
        $second.keptGone | Should -Be ''
    }
    It 'the line of the folder a VM left says that the old disk files stay on purpose when the run kept them' {
        Mock Get-NodeFolderFiles { @{ State = 'files'; Files = @('APP-VM-01.vhdx') } }
        Write-MoveLeftFolder -Fqdn $global:HVKeepNode -Path $script:Folder -Where 'AZL-N1' -Copy -Kept
        $left = '^INFO left in .*APP-VM-01 on AZL-N1: APP-VM-01\.vhdx \(the old disk files stay there, as no yes was typed to delete them: '
        @(Get-HVLineMatch $left).Count | Should -Be 1
        Clear-HVRun
        Write-MoveLeftFolder -Fqdn $global:HVKeepNode -Path $script:Folder -Where 'AZL-N1' -Copy
        @(Get-HVLineMatch '^INFO left in .*\(the wizard removed only the files of the VM itself\)$').Count | Should -Be 1
        Clear-HVRun
        Mock Get-NodeFolderFiles { @{ State = 'empty'; Files = @() } }
        Write-MoveLeftFolder -Fqdn $global:HVKeepNode -Path $script:Folder -Where 'AZL-N1' -Copy -Kept
        @(Get-HVLineMatch '^INFO the folder .* holds no file now \(the old disk files that this run kept are not in this folder: ').Count | Should -Be 1
    }
    It 'the other direction: files kept on this server by a move to the cluster are removed once the VM is on a node alone' {
        $path = 'V:\Hyper-V\APP-VM-02\Virtual Hard Disks\APP-VM-02.vhdx'
        $null = Add-HVKeepFile -Path $path
        $entry = New-HVKeepEntry -Kept @($path) -More @{ vm = 'APP-VM-02'; way = 'to the cluster'; from = 'HV-NODE-01'; to = 'AZL-N1' }
        $run = New-HVKeepRun -Entries @($entry) -Where @{ Here = $true; Nodes = @(); Unread = @() }
        $run.Others = @(@{ Name = 'AZL-N3'; Why = 'live migration is off there' })
        Invoke-MoveKept -Run $run | Should -Be 1
        Test-HVKeepFile -Path $path | Should -BeTrue
        $global:HVKeepWhere = @{ Here = $false; Nodes = @('AZL-N2'); Unread = @() }
        Clear-HVRun
        Set-HVAnswers @('yes')
        Invoke-MoveKept -Run $run | Should -Be 0
        @(Get-HVConsoleMatch 'CHANGES THIS SERVER').Count | Should -BeGreaterThan 0
        Test-HVKeepFile -Path $path | Should -BeFalse
        $entry.keptGone | Should -Not -Be ''
    }
}

Describe 'The choice on the page of step 5' {
    BeforeEach {
        Initialize-HVKeep
        Mock Read-Choice { $global:HVKeepOptions = @($Options); return ($global:HVKeepOptions.Count - 2) }
    }

    It 'is offered while the record names kept files, as the last choice before "Back to the first page", and it starts the clean-up' {
        $run = New-HVKeepRun -Entries @(New-HVKeepEntry)
        $pick = Select-MovePhaseFlow -Run $run
        $global:HVKeepOptions[-2] | Should -Be $script:Choice
        $global:HVKeepOptions[-1] | Should -Be 'Back to the first page'
        $pick.Flow | Should -Be 'K'
        Mock Invoke-MoveKept { 7 }
        Invoke-MovePhaseFlow -Run $run -Pick $pick | Should -Be 7
    }
    It 'is not offered when the record names none, or when every kept file was removed: the page is as it was' {
        $run = New-HVKeepRun -Entries @((New-HVKeepEntry -More @{ keptGone = '2026-12-10 09:15' }), (New-HVKeepEntry -Kept @()))
        $null = Select-MovePhaseFlow -Run $run
        $global:HVKeepOptions | Should -Not -Contain $script:Choice
        $global:HVKeepOptions.Count | Should -Be 4
    }
}
