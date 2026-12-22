# Task 15.1 of chapter 2 for a unit that is still to be made, at the window of somebody who is no domain administrator
# (S-FTHERE-14 to S-FTHERE-16), after the fourth review of release 2.6.0: the right of task 8.6 makes the unit and gives
# nothing in it, so what its place hands down to a new unit is read before the question; and a file that cannot be written
# hides no reason. The stand-in is Helpers/Extra.Form.ps1: no test reaches a real directory. Fictional names only. ASCII
# only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Deploy = 'Deploy-Account-Pw-9$'
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    $script:Unit = "OU=AZL-NEW,$($script:Place)"
    $script:Commands = 'HyperV-Node.newcluster-directory-commands.txt'
    # Task 15.1 alone, with a yes to its question and the password of a new account typed twice. Returns its row.
    function script:Invoke-MayRun {
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $script:Deploy, $script:Deploy
        $run = Invoke-HVEntryRun -Key 15 -Ids '15.1' -Answers 'y', ''
        return @($run.Rows | Where-Object { $_.Id -eq '15.1' })[0]
    }
    # The world afresh, at the window of a person who is no domain administrator. -Make: they hold the right of task 8.6 on
    # the place. -Handed: the place hands down to them what they need in a new unit.
    function script:Reset-MayWorld {
        param([switch]$Make, [switch]$Handed)
        Set-HVForm
        Set-HVDirectoryRights
        if ($Make) { Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-admin' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass }
        if ($Handed) { Set-HVFormHanded }
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15, task 15.1: who may make the unit, and the account in it' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVDirectoryRightsMocks
        Set-HVPlanFile -Servers 1
        Reset-MayWorld
        Install-HVFormDirectoryMocks -RealMay
        Install-HVFormAzureMocks
    }

    # Given a unit that is still to be made, and a person who may make units in its place by the right of task 8.6 alone, or
    # who may do nothing there, or whom the place gives all but that right; When task 15.1 is reached; Then it fails before
    # its question and before a password is asked, says what the person may do and what not, names task 8.6 only where its
    # right is all that is missing, writes and names the file with the commands for a domain administrator, and the tool
    # never runs; and a person who holds all of it is asked, and the tool makes both; So that the right to make a unit is
    # never taken for the right to make the account in it; As measured by the rows, the file, the questions and the calls.
    It 'S-FTHERE-14: the right to make the unit is not taken for the right to make the account in it' {
        $rest = 'make an account in it, nor block the policies from above for it'
        $file = "a domain administrator runs the commands of .*$([regex]::Escape($script:Commands))\. Nothing is made\z"
        $cases = @(@{ Make = $true; Says = "your account may make the unit $($script:Unit), but not $($rest): $file" }
            @{ Says = "your account may not make the unit $($script:Unit), nor $($rest): $file" }
            @{ Handed = $true; Says = "your account may not make the unit $($script:Unit): task 8\.6 gives the right to make units there\. Or $file" })
        $path = Join-Path (Get-HVFolder) $script:Commands
        foreach ($case in $cases) {
            Reset-MayWorld -Make:([bool]$case.Make) -Handed:([bool]$case.Handed)
            $row = Invoke-MayRun
            $row.Result | Should -Be 'FAIL'
            $row.Detail | Should -Match $case.Says
            [System.IO.File]::ReadAllText($path) | Should -Match "-AsHciOUName '$($script:Unit)'"
            [System.IO.File]::Delete($path)
            @($global:HVForm.Prompts).Count + @($global:HVForm.Directory.Calls).Count | Should -Be 0
        }
        @($global:HVPrompts | Where-Object { $_ -like '*y/N*' }).Count | Should -Be 0
        Reset-MayWorld -Make -Handed
        (Invoke-MayRun).Detail | Should -Be 'the unit and the account are there (made now); the three rights on the unit; password taken'
        @($global:HVForm.Directory.Calls).Count | Should -Be 1
        [System.IO.File]::Exists($path) | Should -BeFalse
    }

    # Given the file for the commands is open in another program, so that it cannot be written; When Microsoft's tool is
    # refused, and when the account at the window may not make the account in the unit; Then the task fails with the words of
    # the tool as they came, and with what the account may not do; and both say that a domain administrator runs the step,
    # and that the file could not be written; So that the reason of a failure is never lost behind a file; As measured by
    # the rows and the lines.
    It 'S-FTHERE-15: a file that cannot be written hides neither the words of Microsoft''s tool nor what the account may not do' {
        $instead = 'a domain administrator runs this step \(the file with the commands for one could not be written: .+\)'
        $held = [System.IO.File]::Open((Join-Path (Get-HVFolder) $script:Commands), 'Create', 'Write', 'None')
        try {
            Reset-MayWorld -Make -Handed
            $global:HVForm.Directory.ToolFails = 'Access is denied'
            (Invoke-MayRun).Detail | Should -Be 'Access is denied'
            $said = (@($global:HVLines) -join ' ') -replace '\s+', ' '
            $said | Should -Match "WARN Microsoft's tool failed\. If your account may not make this, $($instead): the tool keeps what is there\."
            Reset-MayWorld -Make
            (Invoke-MayRun).Detail | Should -Match "but not make an account in it, nor .* for it: $instead\. Nothing is made\z"
        }
        finally { $held.Dispose() }
    }

    # Given the access list of the place of a unit that is still to be made, as the directory writes it, and a person in one
    # group of the domain; When step 15 asks what they may not do in the new unit; Then an entry counts, to give or to deny,
    # when it is handed down to a unit in that place, however far, and not when it holds for the place alone or for another
    # kind of object; and the person, who will own the unit, may change its access list without an entry, until one for
    # OWNER RIGHTS that is handed down says less; So that the answer is the one the directory would give once the unit is
    # made; As measured by what is named for each access list, and by the object whose list was read.
    It 'S-FTHERE-16: what a person may do in a unit that is still to be made is read from what its place hands down' {
        $group = 'S-1-5-21-1-2-3-2000'; $computer = 'bf967a86-0de6-11d0-a285-00aa003049e2'
        Mock Get-PreparedRules { $script:Read = "$Unit"; Get-HVFormAboveRules }
        $global:HVForm.Directory.Groups += $group
        $give = {
            param($how, $below = '')
            "(OA;$how;CC;bf967aba-0de6-11d0-a285-00aa003049e2;$below;$group)(OA;$how;WP;f30e3bbf-9ff0-11d1-b603-0000f80367c1;$below;$group)"
        }
        $words = @{ L = 'change its access list'; A = 'make an account in it'; P = 'block the policies from above for it' }
        $cases = @(@{ Why = 'nothing is handed down'; List = '(A;;RPLCLORC;;;AU)'; Not = 'AP' }
            @{ Why = 'given on the place alone'; List = (& $give ''); Not = 'AP' }
            @{ Why = 'given on the place and all below it'; List = (& $give 'CI') }
            @{ Why = 'given on all below it alone'; List = (& $give 'CIIO') }
            @{ Why = 'given on the place and what lies directly in it'; List = (& $give 'CINP') }
            @{ Why = 'given on what lies directly in it alone'; List = (& $give 'CIIONP') }
            @{ Why = 'given from further up'; List = (& $give 'CIID') }
            @{ Why = 'given on the units below'; List = (& $give 'CIIO' $script:ChapterTwoUnitClass) }
            @{ Why = 'given on the computers below'; List = (& $give 'CIIO' $computer); Not = 'AP' }
            @{ Why = 'denied to everyone on all below it'; List = "(D;CI;CC;;;WD)$(& $give 'CI')"; Not = 'A' }
            @{ Why = 'denied to everyone on the place alone'; List = "(D;;CC;;;WD)$(& $give 'CI')" }
            @{ Why = 'OWNER RIGHTS may only read the list, on all below'; List = "(A;CI;RC;;;OW)$(& $give 'CI')"; Not = 'L' }
            @{ Why = 'OWNER RIGHTS may only read the list, on the place alone'; List = "(A;;RC;;;OW)$(& $give 'CI')" }
            @{ Why = 'OWNER RIGHTS may only read the list, on the computers below'; List = "(OA;CIIO;RC;;$computer;OW)$(& $give 'CI')" })
        foreach ($case in $cases) {
            $global:HVForm.Directory.Above = $case.List
            $not = @(Get-FormUnitLacks -Unit $script:Unit -Now @{ Unit = $false; Account = $false; Blocks = $false })
            $not -join '|' | Should -Be (@("$($case.Not)".ToCharArray() | ForEach-Object { $words["$_"] }) -join '|') -Because $case.Why
        }
        $script:Read | Should -Be $script:Place
    }
}
