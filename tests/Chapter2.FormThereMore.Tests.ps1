# Step 15 of chapter 2 with what is in the directory already, after the third review of release 2.6.0 (S-FTHERE-6 to
# S-FTHERE-13, S-PTHERE-11): a task that is tried again in place, who may complete a unit that is there, a unit whose
# name Microsoft's tool would find twice, and an OU of task 9.2 that task 7.2 replaced. The stand-in is
# Helpers/Extra.Form.ps1: no test reaches a real directory. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Deploy = 'Deploy-Account-Pw-9$'
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    $script:Unit = "OU=AZL-NEW,$($script:Place)"
    $script:Commands = 'HyperV-Node.newcluster-directory-commands.txt'
    function script:Invoke-FormRun {
        param([string[]]$Ids, [string[]]$Answers = @(), [string[]]$Typed = @())
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $Typed
        return (Invoke-HVEntryRun -Key 15 -Ids $Ids -Answers $Answers)
    }
    function script:Get-FormRow { param($Run, [string]$Id = '15.1') return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Get-FormAll {
        $all = @($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts) + @($global:HVForm.Prompts)
        return (($all -join "`n") -replace '\s+', ' ')
    }
    # The world afresh, at the window of a domain administrator, or of a person who holds the right of task 8.6; with
    # -Handed the place also hands down to that person what they need in a new unit.
    function script:Reset-FormWorld {
        param([switch]$Person, [switch]$Handed)
        Set-HVForm
        if (-not $Person) { $global:HVForm.Directory.Groups = @('S-1-5-21-1-2-3-512'); return }
        Set-HVDirectoryRights
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-admin' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        if ($Handed) { Set-HVFormHanded }
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15, task 15.1: what is there is read again when the work is done' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVDirectoryRightsMocks
        Set-HVPlanFile -Servers 1
        Reset-FormWorld
        Install-HVFormDirectoryMocks -RealMay
        Install-HVFormAzureMocks
    }

    # Given Microsoft's tool made the unit and the account and failed after it, and the letter r tries the task again in
    # place; When another password is typed than the one the account got; Then it is asked once, tried on the directory
    # once, the tool does not run a second time, and the task fails; and with the password that the account got the tool
    # completes what it began and the row says so; So that a slip after a failure never locks the account that was just
    # made; As measured by the prompts, the calls of the tool, the count of the sign-ins and the rows.
    It 'S-FTHERE-6: tried again in place after the tool failed, an account that it had made is asked and proven once' {
        $one = '  Password of azl-new-deploy (it is not shown)'
        $global:HVForm.Directory.ToolStops = 'The server is not operational'
        $run = Invoke-FormRun -Ids '15.1' -Answers 'y', 'r', '' -Typed $script:Deploy, $script:Deploy, 'Another-Password-2!'
        (Get-FormRow $run).Result | Should -Be 'FAIL'
        (Get-FormRow $run).Detail | Should -Be 'Active Directory does not take the password that was typed for azl-new-deploy. Nothing was made with it'
        @($global:HVForm.Prompts) | Should -Be @($one, '  The same password again', $one)
        @($global:HVForm.Directory.Calls).Count | Should -Be 1
        $global:HVForm.Directory.Asked | Should -Be 1
        Reset-FormWorld
        $global:HVForm.Directory.ToolStops = 'The server is not operational'
        $good = Invoke-FormRun -Ids '15.1' -Answers 'y', 'r' -Typed $script:Deploy, $script:Deploy, $script:Deploy
        (Get-FormRow $good).Detail | Should -Be 'the unit and the account are there (made now); the three rights on the unit; password taken'
        @($global:HVForm.Directory.Calls).Count | Should -Be 2
        # once before the tool ran again, once when the task was read back
        $global:HVForm.Directory.Asked | Should -Be 2
    }

    # Given a unit whose name holds signs that a pattern would read, and an account in another unit that such a pattern
    # would match; When step 15 and task 9.3 read the directory; Then both say that the account does not lie in the unit
    # and where it lies; So that neither takes an account elsewhere for the one of the cluster; As measured by what the
    # two reads return.
    It 'S-FTHERE-7: neither step 15 nor task 9.3 reads the name of a unit as a pattern' {
        $global:HVForm.Directory.Unit = $true
        foreach ($name in 'Lab[1-9]', 'Lab?', 'Lab*') {
            $lies = 'CN=azl-new-deploy,OU=Lab1,DC=corp,DC=example'
            $global:HVForm.Directory.Account = @{ Place = $lies; Enabled = $true; Sid = 'S-1-5-21-1-2-3-4444' }
            $unit = "OU=$name,DC=corp,DC=example"
            $now = Get-FormDirectoryNow -Plan @{ Unit = $unit; Account = 'azl-new-deploy' }
            "$($now.Account)|$($now.Inside)|$($now.Elsewhere)" | Should -Be "True|False|$lies" -Because "step 15 reads the unit $name"
            $state = Get-PreparedState -Unit $unit -Account 'azl-new-deploy'
            "$($state.Account)|$($state.Inside)|$($state.Elsewhere)" | Should -Be "True|False|$lies" -Because "task 9.3 reads the unit $name"
        }
    }

    # Given a unit that somebody else made in the meantime, not whole yet, while task 9.2 holds it as new; and a person
    # who may make units in the place and holds no right on that unit; When task 15.1 is reached; Then it fails before
    # its question, says that the unit is there and not whole yet and what the person may not do there, names the file
    # with the commands for a domain administrator, and the tool never runs; So that the right to make a unit is never taken for a right on the unit of
    # somebody else; As measured by the row, the file, the questions and the calls.
    It 'S-FTHERE-8: a unit that somebody else made is not completed by a person who only may make units in its place' {
        Reset-FormWorld -Person
        $global:HVForm.Directory.Unit = $true
        $run = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $run).Result | Should -Be 'FAIL'
        $not = 'change its access list, nor make an account in it, nor block the policies from above for it'
        $who = 'a domain administrator, or an account that the access list of the unit gives these rights, runs this step'
        (Get-FormRow $run).Detail | Should -Match "the unit $($script:Unit) is there and not whole yet, and your account may not $($not): $who; or a domain"
        (Get-FormRow $run).Detail | Should -Match "a domain administrator runs the commands of .*$([regex]::Escape($script:Commands))\. Nothing is made\z"
        [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) $script:Commands)) | Should -Match "-AsHciOUName '$($script:Unit)'"
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -like '*y/N*' }).Count | Should -Be 0
    }

    # Given a person who is no domain administrator, may make units in the place, and holds in a new unit what the place
    # hands down; When their first run makes the unit and stops, and they choose step 15 again; Then the second run asks to
    # complete the unit and completes it, for they own it and hold the other rights on it; and when those are taken away in
    # between, it stops before its question: whoever owns a unit may not make an account in it for that; So that nobody has
    # to find a domain administrator to finish what they may finish themselves, and nobody is sent on who may not; As
    # measured by the question, the calls and the rows.
    It 'S-FTHERE-9: a person who made the unit in an earlier run completes it in the next one, with the rights for it' {
        Reset-FormWorld -Person -Handed
        $global:HVForm.Directory.ToolFailsOnce = 'The server is not operational'
        $first = Invoke-FormRun -Ids '15.1' -Answers 'y', '' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $first).Detail | Should -Be 'The server is not operational'
        $global:HVForm.Directory.Owner | Should -Be 'SID-admin'
        $handed = @($global:HVForm.Directory.Rules)
        $global:HVForm.Directory.Rules = @()
        $bare = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $bare).Detail | Should -Match 'is there and not whole yet, and your account may not make an account in it: a domain administrator, or'
        @($global:HVForm.Directory.Calls).Count | Should -Be 1
        $global:HVForm.Directory.Rules = $handed
        $second = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $second).Detail | Should -Be 'the unit and the account are there (made now); the three rights on the unit; password taken'
        (Get-FormAll) | Should -Match 'Complete the unit of AZL-NEW and its deployment account azl-new-deploy\?'
        @($global:HVForm.Directory.Calls).Count | Should -Be 2
    }

    # Given a person who holds every right that the wizard reads, and a directory that refuses what Microsoft's tool does
    # in the new unit; When task 15.1 runs; Then it fails with the words of the tool as they came, and a line before them names the
    # file with the commands for a domain administrator; and a domain administrator, who has no use for that file, gets
    # the words alone; So that a refused right never leaves a person without a way on; As measured by the row, the lines
    # and the file.
    It 'S-FTHERE-11: when Microsoft''s tool is refused, the commands for a domain administrator are written and named' {
        Reset-FormWorld -Person -Handed
        $global:HVForm.Directory.ToolFails = 'Access is denied'
        $run = Invoke-FormRun -Ids '15.1' -Answers 'y', '' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $run).Detail | Should -Be 'Access is denied'
        # a long path is cut where a line ends: the words are compared without their spaces
        $line = "WARN Microsoft's tool failed\. If your account may not make this, a domain administrator runs the commands of .*"
        $line = "$line$([regex]::Escape($script:Commands)): the tool keeps what is there\."
        ((Get-FormAll) -replace ' ', '') | Should -Match ($line -replace ' ', '')
        $file = Join-Path (Get-HVFolder) $script:Commands
        [System.IO.File]::Exists($file) | Should -BeTrue
        [System.IO.File]::Delete($file)
        Reset-FormWorld
        $global:HVForm.Directory.ToolFails = 'Access is denied'
        $admin = Invoke-FormRun -Ids '15.1' -Answers 'y', '' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $admin).Detail | Should -Be 'Access is denied'
        [System.IO.File]::Exists($file) | Should -BeFalse
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given another OU of the name of the unit deeper in the same place, which Microsoft's tool would find by its name;
    # When task 15.1 is reached with the unit still to be made, and with the unit there and not whole; Then both stop
    # before the question and name the other OU, and the tool never runs; and with the unit whole the other OU is no
    # reason, for nothing is made; So that the tool never writes to an OU that nobody chose; As measured by the rows and
    # the calls.
    It 'S-FTHERE-12: another OU of that name deeper in the same place stops the task while something is to be made' {
        $other = "OU=AZL-NEW,OU=Old,$($script:Place)"
        $said = "the unit $($script:Unit) cannot be used: another OU of that name lies deeper in the same place ($other), and Microsoft's tool"
        $global:HVForm.Directory.Namesakes = @($other)
        $new = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $new).Result | Should -Be 'FAIL'
        (Get-FormRow $new).Detail | Should -Match ([regex]::Escape($said))
        $global:HVForm.Directory.Unit = $true
        $there = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $there).Detail | Should -Match ([regex]::Escape($said))
        Set-HVFormDirectoryThere
        $whole = Invoke-FormRun -Ids '15.1' -Typed $script:Deploy
        (Get-FormRow $whole).Result | Should -Be 'OK'
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
    }

    # Given an account that is there, and one that is still to be made; When the password is asked; Then for the one that
    # is there the person reads what a wrong password costs, and for a new one not; So that nobody guesses at the
    # password of an account that a customer made; As measured by the text before the question.
    It 'S-FTHERE-13: what a wrong password costs is said before it is asked, for an account that is there' {
        $cost = 'A wrong one stops the task before anything is changed, and is not tried a second time\. In the directory it is a failed sign-in, ' +
            'in some domains two: an account can be locked after a few\.'
        $null = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormAll) | Should -Not -Match $cost
        $null = Invoke-FormRun -Ids '15.1' -Typed $script:Deploy
        (Get-FormAll) | Should -Match $cost
    }
}

Describe 'Step 15: who may complete a unit, and an OU that task 7.2 replaced' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        Install-HVFormAzureMocks
        Set-HVFormRun
        Install-HVFormRunMocks
    }

    # Given the owner and the access list of a unit as the directory writes them, and a person who is no domain
    # administrator, but an administrator of this server; When step 15 asks what they may not do to complete the unit; Then
    # nothing is missing for a person whose own entries or whose group give each right that Microsoft's tool needs there
    # now; the owner needs no entry to change the access list, and needs one for all the rest; an entry for OWNER RIGHTS
    # that holds for the unit says instead what the owner may; a right that is missing, that holds for the objects below
    # alone, that is denied, or that only the administrators of the domain's own computers have, is named; and the entry
    # that protects an OU from being deleted by accident takes nothing away; So that the answer is the one the directory
    # would give; As measured by what is named for each access list.
    It 'S-FTHERE-10: who may complete a unit is read from its owner and its access list, in the order of the directory' {
        Mock Get-ChapterTwoDirectoryObject { $global:HVForm.Object }
        Mock Get-ChapterTwoRunningSid { 'S-1-5-21-1-2-3-1105' }
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-544', 'S-1-5-21-1-2-3-513', 'S-1-5-21-1-2-3-2000') }
        $me = 'S-1-5-21-1-2-3-1105'; $group = 'S-1-5-21-1-2-3-2000'; $full = 'RPWPCRCCDCLCLORCWOWDSDDTSW'
        $list = "(A;CI;WD;;;$me)"
        $make = "(OA;CI;CC;bf967aba-0de6-11d0-a285-00aa003049e2;;$me)"
        $block = "(OA;CI;WP;f30e3bbf-9ff0-11d1-b603-0000f80367c1;;$me)"
        # what is named when it is missing: L the access list, A an account in the unit, P the policies from above
        $words = @{ L = 'change its access list'; A = 'make an account in it'; P = 'block the policies from above for it' }
        $cases = @(@{ Why = 'no right at all'; List = ''; Not = 'LAP' }, @{ Why = 'the owner'; List = ''; Owner = $me; Not = 'AP' }
            @{ Why = 'the owner, with the entries for the rest'; List = "$make$block"; Owner = $me }
            @{ Why = 'the owner, with the account and the block there'; List = ''; Owner = $me; Account = $true; Blocks = $true }
            @{ Why = 'a group of the person is the owner'; List = $make; Owner = $group; Not = 'P' }
            @{ Why = 'OWNER RIGHTS may only read the list'; List = "(A;;RC;;;OW)$make$block"; Owner = $me; Not = 'L' }
            @{ Why = 'OWNER RIGHTS for the objects below alone'; List = "(A;CIIO;RC;;;OW)$make$block"; Owner = $me }
            @{ Why = 'full control of OWNER RIGHTS, the owner'; List = "(A;;$full;;;OW)"; Owner = $me }
            @{ Why = 'full control of OWNER RIGHTS, not the owner'; List = "(A;;$full;;;OW)"; Not = 'LAP' }
            @{ Why = 'the three rights'; List = "$list$make$block" }
            @{ Why = 'the access list may not be written'; List = "$make$block"; Not = 'L' }
            @{ Why = 'no account may be made'; List = "$list$block"; Not = 'A' }
            @{ Why = 'no account may be made, and it is there'; List = "$list$block"; Account = $true }
            @{ Why = 'the policies may not be blocked'; List = "$list$make"; Not = 'P' }
            @{ Why = 'the policies may not be blocked, and are'; List = "$list$make"; Blocks = $true }
            @{ Why = 'full control of a group'; List = "(A;CI;$full;;;$group)" }
            @{ Why = 'full control of the objects below alone'; List = "(A;CIIO;$full;;;$me)"; Not = 'LAP' }
            @{ Why = 'denied to the person'; List = "(D;;CC;;;$me)$list$make$block"; Not = 'A' }
            @{ Why = 'denied to everyone'; List = "(D;;CC;;;WD)$list$make$block"; Not = 'A' }
            @{ Why = 'denied from above, and given on the unit itself'; List = "$list$make$block(D;CIID;CC;;;$me)" }
            @{ Why = 'protected from being deleted by accident'; List = "(D;;SDDT;;;WD)$list$make$block" }
            @{ Why = 'full control of the group Administrators'; List = "(A;CI;$full;;;BA)"; Not = 'LAP' })
        foreach ($case in $cases) {
            $owner = 'S-1-5-21-1-2-3-500'
            if ($case.Owner) { $owner = $case.Owner }
            $global:HVForm.Object = New-HVDirectoryObject -Owner $owner -List $case.List
            $not = @(Get-FormUnitLacks -Unit $script:Unit -Now @{ Unit = $true; Account = [bool]$case.Account; Blocks = [bool]$case.Blocks })
            $not -join '|' | Should -Be (@("$($case.Not)".ToCharArray() | ForEach-Object { $words["$_"] }) -join '|') -Because $case.Why
        }
    }

    # Given task 7.2 was answered again and names another OU as made beforehand, while task 9.2 still holds the older
    # one; and a server without Microsoft's preparation module, so that task 15.1 would be left out; When each of the
    # tasks that work on the OU is reached; Then each fails with the two answers before any reason to be left out, no
    # question is asked, and nothing is sent to Azure; and with answers that match task 15.1 is left out and task 15.3
    # asks its question; So that a task that is left out never lets an OU through that nobody chose any more; As
    # measured by the rows, the questions and the requests.
    It 'S-PTHERE-11: tasks 15.1, 15.3 and 15.4 each stop on an OU of task 9.2 that task 7.2 replaced, also when 15.1 is left out' {
        # the typed passwords too: a task that went on all the same would else wait at the console
        Install-HVFormDirectoryMocks
        Mock Get-ChapterTwoToolState {
            @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = @('there', 'missing')[[int]("$($_.Name)" -like 'AsHci*')]; Text = '' } })
        }
        Save-ChapterTwoParameters -Sections ([ordered]@{ directory = [ordered]@{ unitPlace = $script:Place; unitThere = $true; unit = 'AzureLocal' } })
        $said = "task 7.2 took the OU OU=AzureLocal,$($script:Place) as made beforehand, and task 9.2 the OU $($script:Unit): " +
            'task 7.2 was answered after task 9.2: choose task 9.2 again. Nothing is made or sent'
        foreach ($id in '15.1', '15.3', '15.4') {
            $row = Get-FormRow (Invoke-FormRun -Ids $id -Answers 'y') $id
            "$($row.Result)|$($row.Detail)" | Should -Be "FAIL|it could not be prepared: $said"
        }
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -like '*y/N*' }).Count | Should -Be 0
        Set-HVPlanFile -Servers 1
        (Get-FormRow (Invoke-FormRun -Ids '15.1')).Detail | Should -Match 'a tool for it is not on this server \(AsHciADArtifactsPreCreationTool\)'
        (Get-FormRow (Invoke-FormRun -Ids '15.3' -Answers 'n') '15.3').Result | Should -Be 'STOP'
        (Get-FormAll) | Should -Match 'Let Azure validate the plan for AZL-NEW\?'
    }
}
