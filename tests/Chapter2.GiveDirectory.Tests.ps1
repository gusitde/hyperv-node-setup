# Step 8 of chapter 2, task 8.6 for real: rights in Active Directory (S-GDIR-1 to S-GDIR-8). The task gives the
# account of the person who does the work the rights of the work that it does not hold, each on the one object it
# names. In this version that is one right: to make units in the place that task 7.2 named. It reads first, lists on
# the screen what it will give, asks for the sign-in name of the account, adds one entry for that object only, notes
# it in the record, and reads it back from the access list. The stand-in: Helpers/Extra.Give.ps1. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Worker = 'CORP\helper'
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    $script:Does = "allow SID-helper CreateChild bf967aa5-0de6-11d0-a285-00aa003049e2 on $($script:Place), this object only"
    function script:Get-DirText { return ($global:HVConsole -join "`n") }
    function script:Invoke-DirRun { param([string[]]$Answers) return (Invoke-HVGrantRun -Answers $Answers -Ids '8.1', '8.6') }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 8, task 8.6: the rights in Active Directory are given' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVGiveMocks
        Install-HVDirectoryRightsMocks
    }

    # Given an account that may not make units in the place that was named; When task 8.6 runs and the sign-in name
    # of the account is typed; Then the right is listed on the screen with its object and what it lets the account do,
    # what is added to the access list is shown, the right is given for that object only, noted in the record, and
    # read back from the access list; So that the administrator sees every right before giving it, and the giving is
    # validated; As measured by the list, the question, the typed word, the one change, the record, the line and the row.
    It 'S-GDIR-1: the right is listed on the screen; the typed sign-in name gives it for that object only, notes it, and reads it back' {
        Set-HVGiveFile
        $run = Invoke-DirRun -Answers @('', $script:Worker)
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '1 right(s) given, each for its object only; all are held: 1 of 1 lines are OK'
        $text = Get-DirText
        $flat = $text -replace '\s+', ' '
        $text | Should -Match '(?m)^  TASK 2/2  8\.6  Rights in Active Directory  \[CHANGES ACTIVE DIRECTORY\]$'
        $flat | Should -Match 'To give now, in Active Directory, to CORP\\helper, and nothing else:'
        $flat | Should -Match '- Make units in the place that was named, OU=Servers,DC=corp,DC=example: make the unit of the new cluster there\.'
        $flat | Should -Match 'there\. That is not enough for the deployment account in the unit: step 15 reads whether the place hands down the rights for it'
        $flat | Should -Match 'Each is one entry for that object only: it is not handed down to the units below\.'
        $flat | Should -Match 'Not given: a right on any unit, account or record that is there today, and no membership of a group\.'
        $text | Should -Match 'Command: access list of the place: allow CORP\\helper to create units, this object only'
        $text | Should -Match '(?m)^  Give these 1 right\(s\) in Active Directory to CORP\\helper\?$'
        @($global:HVPrompts | Where-Object { $_ -eq "  Type the account's sign-in name to do it (anything else: not done)" }).Count | Should -Be 1
        @($global:HVWho.Changes) | Should -Be @($script:Does)
        $given = @(Get-HVGiven)
        $given.Count | Should -Be 1
        "$($given[0].what)|$($given[0].name)|$($given[0].where)|$($given[0].to)|$($given[0].id)|$($given[0].by)" |
            Should -Be ("directory right|Make units in the place that was named|$($script:Place)|CORP\helper|" +
                'CreateChild organizationalUnit, this object only|CORP\admin')
        $text | Should -Match '(?m)^R-1\s+Make units in the place that was named\s+OK\s*$'
        @($global:HVLines | Where-Object { $_ -eq "OK R-1 the access list of $($script:Place) allows it." }).Count | Should -Be 1
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given the same account; When another word is typed, or nothing; Then no right is given, no record is written
    # and the step stops; So that the wrong account cannot be meant; As measured by no change and the row STOP.
    It 'S-GDIR-2: any other typed word gives no right and writes no record; the step stops there' {
        foreach ($word in @('yes', 'CORP\admin', '')) {
            Reset-HVGive; Set-HVGiveFile
            $run = Invoke-DirRun -Answers @('', $word)
            $run.Exit | Should -Be 2
            $run.Rows[1].Result | Should -Be 'STOP'
            @($global:HVWho.Changes).Count | Should -Be 0
            @(Get-HVGiven).Count | Should -Be 0
        }
    }

    # Given an account whose access to the place already allows it to make units, by that right or by full control;
    # When task 8.6 runs; Then it asks nothing, changes nothing, and its head claims no change; So that a right that
    # is there is never given twice; As measured by the questions asked, no change, the head and the row.
    It 'S-GDIR-3: a right that the access list already allows is not given again: nothing is asked, nothing is changed' {
        foreach ($held in @(@{ Rights = 'CreateChild'; Class = $script:ChapterTwoUnitClass }, @{ Rights = 'CreateChild, DeleteChild'; Class = '' },
                @{ Rights = 'GenericAll'; Class = '' })) {
            Reset-HVGive; Set-HVGiveFile
            Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' @held
            $global:HVConsole.Clear()
            $run = Invoke-DirRun -Answers @('')
            $run.Rows[1].Result | Should -Be 'OK'
            $run.Rows[1].Detail | Should -Be 'nothing to give; all are held: 1 of 1 lines are OK'
            @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
            @($global:HVWho.Changes).Count | Should -Be 0
            (Get-DirText) | Should -Match '(?m)^  TASK 2/2  8\.6  Rights in Active Directory$'
            (Get-DirText) | Should -Match 'Command: \(nothing to give\)'
        }
    }

    # Given a right for another class of object only (computers), full control that is limited to that other class, or
    # a right of another account; When task 8.6 reads; Then the right to make units reads as missing; So that a right
    # is never taken for a wider one; As measured by the right that is given.
    It 'S-GDIR-4: a right, or full control, for another class of object, or of another account, does not count: the right is still to give' {
        Set-HVGiveFile
        $computer = 'bf967a86-0de6-11d0-a285-00aa003049e2'
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'CreateChild' -Class $computer
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'GenericAll' -Class $computer
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-consultant' -Rights 'GenericAll'
        $run = Invoke-DirRun -Answers @('', $script:Worker)
        $run.Rows[1].Detail | Should -Be '1 right(s) given, each for its object only; all are held: 1 of 1 lines are OK'
        @($global:HVWho.Changes) | Should -Be @($script:Does)
    }

    # Given the directory refuses the change; When the right is given; Then the task fails with the right and the
    # reason that the directory gave, and nothing is noted; and Given the access list cannot be read; Then the task fails
    # before its question; So that a refusal is said in plain words and nothing is noted that was not given; As
    # measured by the FAIL sentences, the record and the changes.
    It 'S-GDIR-5: a refusal of the directory fails the task with its reason and notes nothing; an unreadable access list stops it earlier' {
        Set-HVGiveFile
        $global:HVWho.AllowFails = 'Access is denied.'
        $run = Invoke-DirRun -Answers @('', $script:Worker, '')
        $run.Exit | Should -Be 3
        $run.Rows[1].Result | Should -Be 'FAIL'
        $run.Rows[1].Detail | Should -Be "the right 'Make units in the place that was named' was not given: Access is denied."
        @(Get-HVGiven).Count | Should -Be 0
        Reset-HVGive; Set-HVGiveFile
        $global:HVWho.AclUnread = $true
        $unread = Invoke-DirRun -Answers @('', $script:Worker)
        $unread.Rows[1].Result | Should -Be 'FAIL'
        $said = 'it could not be prepared: the rights of CORP\\helper in Active Directory could not be read ' +
            '\(it could not be read: The server is not operational\)'
        $unread.Rows[1].Detail | Should -Match $said
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
        @($global:HVWho.Changes).Count | Should -Be 0
    }

    # Given the server of the directory that is asked is behind the one that took the change; When task 8.6 reads
    # back; Then it reads again until the right shows, and only a list that stays behind fails the task, with the
    # right in the record; So that a slow directory is no false failure; As measured by the waits and the rows.
    It 'S-GDIR-6: a directory that is behind is read again; a list that stays behind fails the task, and the record holds the right' {
        Set-HVGiveFile
        $global:HVWho.AclLag = 2
        $run = Invoke-DirRun -Answers @('', $script:Worker)
        $run.Rows[1].Result | Should -Be 'OK'
        @($global:HVCalls | Where-Object { $_ -eq 'Start-Sleep:5' }).Count | Should -Be 2
        Reset-HVGive; Set-HVGiveFile
        $global:HVWho.AclLag = 9
        $late = Invoke-DirRun -Answers @('', $script:Worker, '')
        $late.Rows[1].Result | Should -Be 'FAIL'
        $late.Rows[1].Detail | Should -Match 'after the giving, not every right reads as held: 0 of 1 lines are OK; MISSING: R-1'
        @(Get-HVGiven).Count | Should -Be 1
    }

    # Given task 8.1 did not run, or one account gives the rights and does the work; When task 8.6 comes up; Then it
    # is left out with the reason and gives nothing; and the step names task 8.6 among its real tasks; So that
    # nobody takes a dry task for a real one, and an administrator is given nothing they hold; As measured by the
    # rows, the head and the list of the step.
    It 'S-GDIR-7: the task is left out with the reason when task 8.1 did not run, or when one account is both; the step names it as real' {
        Set-HVGiveFile -By 'both' -Worker 'CORP\admin' -Azure 'admin@corp.example'
        $both = Invoke-DirRun -Answers @('')
        $both.Rows[1].Result | Should -Be 'SKIP'
        $both.Rows[1].Detail | Should -Be 'one account gives the rights and does the work: this step gives that account no right in Active Directory'
        @($global:HVWho.Changes).Count | Should -Be 0
        $global:HVConsole.Clear(); $global:HVLines.Clear()
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 8
        $real = '^WARN IN THIS VERSION every task of this step does its work for real, each after its own questions\.'
        @(Get-HVLineMatch $real).Count | Should -Be 1
        $list = 'TODO 8.6 Rights in Active Directory (real in this version): Give the rights that are missing'
        @($global:HVLines | Where-Object { $_ -eq $list }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -like 'INFO 8.6 *: not done, task 8.1 did not run this time*' }).Count | Should -Be 1
        @($global:HVConsole | Where-Object { $_ -like '  TODO  8.6 *' -and $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given an entry that this task added comes out handed down to the units below the place; When task 8.6 reads
    # back, in that run and in a later one; Then the task fails and names the right and its object, although the right
    # reads as held; and an entry that comes from above, or that somebody else gave (the record does not name it),
    # does not fail it; So that a right is never wider than the one object that was listed, without it being said; As
    # measured by the FAIL sentence of both runs, the one change, and the OK rows of the other cases.
    It 'S-GDIR-8: a right that reads as handed down to the units below fails the task, in that run and in the next one' {
        Set-HVGiveFile
        $global:HVWho.AllowDown = $true
        $run = Invoke-DirRun -Answers @('', $script:Worker, '')
        $run.Exit | Should -Be 3
        $run.Rows[1].Result | Should -Be 'FAIL'
        $said = "a right reads as handed down to the objects below, and it was to hold for its object only: " +
            "'Make units in the place that was named' on OU=Servers,DC=corp,DC=example\. Remove that entry and send the log"
        $run.Rows[1].Detail | Should -Match $said
        @(Get-HVGiven).Count | Should -Be 1
        $global:HVWho.AllowDown = $false
        $again = Invoke-DirRun -Answers @('y', '')
        $again.Rows[1].Result | Should -Be 'FAIL'
        $again.Rows[1].Detail | Should -Match $said
        @($global:HVWho.Changes).Count | Should -Be 1
        Reset-HVGive; Set-HVGiveFile
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'ReadProperty' -Down $true -Inherited $true
        $fine = Invoke-DirRun -Answers @('', $script:Worker)
        $fine.Rows[1].Result | Should -Be 'OK'
        Reset-HVGive; Set-HVGiveFile
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass -Down $true
        $theirs = Invoke-DirRun -Answers @('')
        $theirs.Rows[1].Result | Should -Be 'OK'
        $theirs.Rows[1].Detail | Should -Be 'nothing to give; all are held: 1 of 1 lines are OK'
    }
}
