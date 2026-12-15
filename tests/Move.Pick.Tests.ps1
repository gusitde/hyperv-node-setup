# Phase 5, the marking of VMs (Move/Pick.ps1): VMs are marked in a list, never typed. A window with check boxes where the server has
# a desktop, else a console list in pages of 30 with the marks kept from page to page; Esc cancels. The two lists of a flow, the live
# question (asked once, only when a marked VM runs) and the confirmation per VM that it was not made in Azure (the typed word yes).
# Nothing here changes anything. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:New-PickRow {
        param([string]$Name, [string]$State = 'Running', [bool]$Clustered = $true, [double]$Used = 40)
        return [pscustomobject]@{ name = $Name; id = [guid]::NewGuid().ToString(); computer = 'AZL-N1'; state = $State; running = ($State -eq 'Running')
            usedGB = $Used; memNeedGB = 8; switches = 'ExtSwitch'; clustered = $Clustered }
    }
    function script:New-PickRows {
        param([int]$Count)
        return @(1..$Count | ForEach-Object { New-PickRow -Name ('VM{0:D2}' -f $_) })
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The lines of the lists' {
    BeforeEach { Initialize-HVMoveTest }
    It 'Format-MoveLine: the whole name (a cut name could look like another VM), where it is, its state, its disks and its switches' {
        $long = 'APP-A-VERY-LONG-NAME-THAT-IS-LONGER-THAN-THE-COLUMN-01'
        $line = Format-MoveLine -Row (New-PickRow -Name $long)
        $line | Should -BeLike "$long *AZL-N1*Running*40*ExtSwitch"
        $line | Should -Not -Match '\s$'
    }
    It 'ConvertTo-MoveTableRow: name, node, state, disks, memory, switch, the cluster role as yes or no, and the note' {
        $r = ConvertTo-MoveTableRow -Row (New-PickRow -Name 'A' -Clustered $true)
        $r.VM | Should -Be 'A'
        $r.On | Should -Be 'AZL-N1'
        $r.State | Should -Be 'Running'
        $r.'Cluster role' | Should -Be 'yes'
        $r.Note | Should -Be ''
        (ConvertTo-MoveTableRow -Row (New-PickRow -Name 'B' -Clustered $false)).'Cluster role' | Should -Be 'no'
        $noted = New-PickRow -Name 'C'
        $noted | Add-Member -NotePropertyName note -NotePropertyValue 'came from this server' -Force
        (ConvertTo-MoveTableRow -Row $noted).Note | Should -Be 'came from this server'
    }
    It 'Write-MoveLists: the VMs that can move in one list, the VMs that cannot in another with their reasons joined' {
        $no = New-PickRow -Name 'STUCK'
        Write-MoveLists -Can @(New-PickRow -Name 'FREE') -Cannot @(@{ Row = $no; Why = @('it has an ISO', 'its state is Saved') })
        $text = (@($global:HVConsole) -join "`n")
        $text | Should -Match 'VMS THAT CAN MOVE'
        $text | Should -Match 'FREE'
        $text | Should -Match 'CANNOT MOVE AS THEY ARE'
        $text | Should -Match 'STUCK'
        $text | Should -Match 'it has an ISO; its state is Saved'
    }
    It 'Write-MoveLists: with nothing that can move it says None, and the second list is left out when nobody is stopped' {
        Write-MoveLists -Can @() -Cannot @()
        @(Get-HVLineMatch '^INFO None\.').Count | Should -Be 1
        @(Get-HVConsoleMatch 'CANNOT MOVE AS THEY ARE').Count | Should -Be 0
    }
}

Describe 'Show-MarkPages: the console list in pages of 30' {
    BeforeEach {
        Initialize-HVMoveTest
        $global:HVCanReadKey = $true
        $script:Lines = @(1..35 | ForEach-Object { 'VM{0:D2}' -f $_ })
    }
    It 'a list that fits on one page has no page line' {
        Set-HVKeys @('2', 'Enter')
        $r = Show-MarkPages -Lines @($script:Lines[0..4]) -Max 5
        $r.Shown | Should -BeTrue
        $r.Indexes | Should -Be @(1)
        @(Get-HVConsoleMatch 'Page \d+ of').Count | Should -Be 0
    }
    It 'exactly 30 lines are one page, 31 lines are two: the page line comes with the 31st' {
        Set-HVKeys @('Esc')
        $null = Show-MarkPages -Lines @($script:Lines[0..29]) -Max 30
        @(Get-HVConsoleMatch 'Page \d+ of').Count | Should -Be 0
        Clear-HVRun
        Set-HVKeys @('Esc')
        $null = Show-MarkPages -Lines @($script:Lines[0..30]) -Max 31
        @(Get-HVConsoleMatch 'Page 1 of 2: lines 1 to 30 of 31\.').Count | Should -Be 1
    }
    It 'more than 30 lines: the first page shows 30 lines and the page line with the keys and the marks of all pages' {
        Set-HVKeys @('Esc')
        $null = Show-MarkPages -Lines $script:Lines -Max 35
        @(Get-HVConsoleMatch 'VM30').Count | Should -Be 1
        @(Get-HVConsoleMatch 'VM31').Count | Should -Be 0
        @(Get-HVConsoleMatch 'Page 1 of 2: lines 1 to 30 of 35\. > next page, < page before\. Marked on all pages: 0\.').Count | Should -Be 1
    }
    It 'the keys > and < turn the page; the marks of the first page are kept when the second is shown, and the line number counts from the whole list' {
        Set-HVKeys @('1', '>', '1', '3', '<', 'Enter')
        $r = Show-MarkPages -Lines $script:Lines -Max 35
        $r.Cancelled | Should -BeFalse
        $r.Indexes | Should -Be @(0, 30, 32)
        @(Get-HVConsoleMatch 'Page 2 of 2: lines 31 to 35 of 35\. .* Marked on all pages: 1\.').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Page 1 of 2: .* Marked on all pages: 3\.').Count | Should -Be 1
    }
    It 'a mark is shown in its box and a key marks again to unmark' {
        Set-HVKeys @('2', 'Esc')
        $null = Show-MarkPages -Lines $script:Lines -Max 35
        @(Get-HVConsoleMatch '^  \[x\] 2  VM02').Count | Should -Be 1
        Clear-HVRun
        Set-HVKeys @('2', '2', '3', 'Enter')
        $r = Show-MarkPages -Lines $script:Lines -Max 35
        $r.Indexes | Should -Be @(2)
    }
    It 'the second page counts its keys from 1 again, and a key beyond the lines of the last page does nothing' {
        Set-HVKeys @('>', '9', '5', 'Enter')
        $r = Show-MarkPages -Lines $script:Lines -Max 35
        $r.Indexes | Should -Be @(34)
    }
    It 'a page turned past the last or before the first stays where it is' {
        Set-HVKeys @('<', '>', '>', '>', '1', 'Enter')
        $r = Show-MarkPages -Lines $script:Lines -Max 35
        $r.Indexes | Should -Be @(30)
    }
    It 'the letters mark the lines 10 to 30 of a page' {
        Set-HVKeys @('a', 'u', 'Enter')
        $r = Show-MarkPages -Lines $script:Lines -Max 35
        $r.Indexes | Should -Be @(9, 29)
    }
    It 'Esc cancels with nothing marked, also after marks on another page' {
        Set-HVKeys @('1', '>', '1', 'Esc')
        $r = Show-MarkPages -Lines $script:Lines -Max 35
        $r.Cancelled | Should -BeTrue
        $r.Shown | Should -BeTrue
        @($r.Indexes).Count | Should -Be 0
    }
    It 'Enter with nothing marked is not taken: the list stays and says so' {
        Set-HVKeys @('Enter', '1', 'Enter')
        $r = Show-MarkPages -Lines $script:Lines -Max 35
        $r.Indexes | Should -Be @(0)
        @(Get-HVLineMatch '^WARN Mark at least one line\.').Count | Should -Be 1
    }
    It 'more marks than allowed: a WARN line names the limit and the line is not marked' {
        Set-HVKeys @('1', '2', '3', 'Enter')
        $r = Show-MarkPages -Lines @($script:Lines[0..4]) -Max 2
        $r.Indexes | Should -Be @(0, 1)
        @(Get-HVLineMatch '^WARN At most 2 can be marked: unmark one first\.').Count | Should -Be 1
    }
    It 'a console that cannot read keys, and a list with no lines: nothing is shown' {
        $global:HVCanReadKey = $false
        (Show-MarkPages -Lines $script:Lines -Max 35).Shown | Should -BeFalse
        $global:HVCanReadKey = $true
        (Show-MarkPages -Lines @() -Max 0).Shown | Should -BeFalse
    }
}

Describe 'Select-MoveVMs: the VMs to move, marked in a list' {
    BeforeEach {
        Initialize-HVMoveTest
        $global:HVCanReadKey = $true
        $script:Rows = New-PickRows -Count 4
    }
    It 'the marked rows come back in the order of the list, whatever the order of the keys' {
        Set-HVKeys @('3', '1', 'Enter')
        $r = Select-MoveVMs -Rows $script:Rows -Title 'Move VMs'
        $r.Code | Should -Be 0
        $r.Rows.name | Should -Be @('VM01', 'VM03')
    }
    It 'more than 30 VMs: marks on the second page are rows of the second page' {
        $rows = New-PickRows -Count 33
        Set-HVKeys @('2', '>', '1', 'Enter')
        $r = Select-MoveVMs -Rows $rows -Title 'Move VMs'
        $r.Rows.name | Should -Be @('VM02', 'VM31')
    }
    It 'no VM to mark: FAIL, code 1, nothing is asked' {
        $r = Select-MoveVMs -Rows @() -Title 'Move VMs'
        $r.Code | Should -Be 1
        @(Get-HVLineMatch '^FAIL There is no VM to mark\. Nothing was moved\.').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'Esc: nothing marked, code 2, said plainly' {
        Set-HVKeys @('1', 'Esc')
        $r = Select-MoveVMs -Rows $script:Rows -Title 'Move VMs'
        $r.Code | Should -Be 2
        @($r.Rows).Count | Should -Be 0
        @(Get-HVLineMatch '^INFO No VM was marked\. Nothing was moved\.').Count | Should -Be 1
    }
    It 'a session with no window and no keys: FAIL says the VMs are marked in a list, never typed, and nothing is asked' {
        $global:HVCanReadKey = $false
        $r = Select-MoveVMs -Rows $script:Rows -Title 'Move VMs'
        $r.Code | Should -Be 1
        @(Get-HVLineMatch '^FAIL The VMs are marked in a list, never typed, and this session can show neither a window nor a list').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'where the server has a desktop the window is shown, with one line per VM and no limit but the list; the console list is not' {
        Mock Show-VmMarkDialog { @{ Indexes = @(1, 3); Cancelled = $false; Shown = $true } }
        $r = Select-MoveVMs -Rows $script:Rows -Title 'Move VMs'
        $r.Rows.name | Should -Be @('VM02', 'VM04')
        Should -Invoke Show-VmMarkDialog -Times 1 -Exactly -ParameterFilter { @($Guard.Lines).Count -eq 4 -and $Guard.CanCount -eq 4 }
        Get-HVCallCount 'Read-Key' | Should -Be 0
    }
    It 'a window that is closed (cancelled) is code 2' {
        Mock Show-VmMarkDialog { @{ Indexes = @(); Cancelled = $true; Shown = $true } }
        (Select-MoveVMs -Rows $script:Rows -Title 'Move VMs').Code | Should -Be 2
    }
    It 'a name with a control character is shown cleaned in the console list' {
        $hostile = New-PickRow -Name ("EVIL" + [char]27 + "[31mNAME")
        Set-HVKeys @('Esc')
        $null = Select-MoveVMs -Rows @($hostile) -Title 'Move VMs'
        @($global:HVConsole | Where-Object { $_.Contains([string][char]27) }).Count | Should -Be 0
    }
}

Describe 'Confirm-LiveMoves: the live question, asked once' {
    BeforeEach { Initialize-HVMoveTest }
    It 'no running VM in the rows: nothing is asked, the answer is empty' {
        Confirm-LiveMoves -Rows @(New-PickRow -Name 'OFF' -State 'Off') | Should -Be ''
        Confirm-LiveMoves -Rows @() | Should -Be ''
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'a running VM: the question in the words of the design, with the why; a yes is yes' {
        Set-HVAnswers @('y')
        Confirm-LiveMoves -Rows @(New-PickRow -Name 'ON') | Should -Be 'yes'
        $global:HVPrompts.Count | Should -Be 1
        @(Get-HVConsoleMatch 'Move running VMs although Microsoft does not support it\?').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Microsoft does not support live migration between Windows Server and Azure Local, in either direction\.').Count | Should -Be 1
        @(Get-HVConsoleMatch 'A no leaves every running VM of this run where it is; a VM that is off is moved as it is\.').Count | Should -Be 1
    }
    It 'a no, and the default answer of Enter, are no' {
        Set-HVAnswers @('n')
        Confirm-LiveMoves -Rows @((New-PickRow -Name 'ON')) | Should -Be 'no'
        Set-HVAnswers @('')
        Confirm-LiveMoves -Rows @((New-PickRow -Name 'ON')) | Should -Be 'no'
    }
    It 'a mix of VMs that run and VMs that are off is asked once, not once per VM' {
        Set-HVAnswers @('y')
        $rows = @((New-PickRow -Name 'A' -State 'Off'), (New-PickRow -Name 'B'), (New-PickRow -Name 'C'))
        Confirm-LiveMoves -Rows $rows | Should -Be 'yes'
        $global:HVPrompts.Count | Should -Be 1
    }
    It 'the why holds the second sentence of the WARN line of the page: what Microsoft supports in each direction' {
        Set-HVAnswers @('y')
        $null = Confirm-LiveMoves -Rows @(New-PickRow -Name 'ON')
        $want = 'Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all.'
        @(Get-HVConsoleMatch ([regex]::Escape($want))).Count | Should -Be 1
    }
}

Describe 'Confirm-NotAzureVM: the typed word yes that the VM was not made in Azure' {
    BeforeEach { Initialize-HVMoveTest }
    It 'the typed word yes (in any case) is yes; y, an empty answer and anything else are not' {
        $row = New-PickRow -Name 'APP-WEB01'
        foreach ($case in @(@('yes', $true), @('YES', $true), @('Yes', $true), @('y', $false), @('', $false), @('no', $false), @('yes please', $false))) {
            Set-HVAnswers @($case[0])
            Confirm-NotAzureVM -Row $row | Should -Be $case[1] -Because "'$($case[0])'"
        }
    }
    It 'the question names the VM, and the why carries Microsoft own words and the sentence that nothing is seen of Azure' {
        Set-HVAnswers @('yes')
        $null = Confirm-NotAzureVM -Row (New-PickRow -Name 'APP-WEB01')
        @(Get-HVConsoleMatch 'APP-WEB01 was NOT made in Azure: move it\?').Count | Should -Be 1
        @(Get-HVConsoleMatch "'Live migrate a VM from one cluster to another' and 'Storage live migration on a VM'").Count | Should -Be 1
        @(Get-HVConsoleMatch "'Performing these operations can lead to Azure Local VMs becoming unmanageable from the Azure portal\.'").Count | Should -Be 1
        @(Get-HVConsoleMatch "isn't supported\.' A VM made in Azure that is moved here cannot be made an Azure Local VM again\.").Count | Should -Be 1
        @(Get-HVConsoleMatch 'This server cannot see which VMs were made in Azure\. Type yes only when you know that APP-WEB01 was not\.').Count | Should -Be 1
    }
    It 'no text of the question promises a recovery' {
        Set-HVAnswers @('yes')
        $null = Confirm-NotAzureVM -Row (New-PickRow -Name 'APP-WEB01')
        @(Get-HVConsoleMatch '(?i)recover|restore|undo|bring it back').Count | Should -Be 0
    }
    It 'a name with a control character is shown without it' {
        Set-HVAnswers @('yes')
        $null = Confirm-NotAzureVM -Row (New-PickRow -Name ("EVIL" + [char]27 + "[31mNAME"))
        @($global:HVConsole | Where-Object { $_.Contains([string][char]27) -and $_ -notmatch '^\s+ASK' }).Count | Should -Be 0
    }
}
