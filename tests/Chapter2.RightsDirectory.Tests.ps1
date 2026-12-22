# Step 7 of chapter 2, task 7.5 for real: the rights of the Active Directory account (S-RDIR-1 to S-RDIR-6). The
# task reads, from the access list of the place that task 7.2 named, whether the account of the person who does the
# work may make units there. It changes nothing and asks nothing: step 8 gives what is missing. The stand-in holds
# the directory and its access lists: Helpers/Extra.Who.ps1 and Extra.Give.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    function script:Invoke-RdirRun { return (Invoke-HVEntryRun -Key 7 -Ids '7.5') }
    function script:Get-RdirText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 7, task 7.5: the rights of the Active Directory account are read' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVDirectoryRightsMocks
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } }) }
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
    }

    # Given an account whose access to the place that was named allows it to make units; When task 7.5 runs; Then the
    # line of that right is OK and nothing is asked or changed; So that the person who does the work knows before the
    # work that the directory will let it; As measured by the line, the row and the questions that were asked.
    It 'S-RDIR-1: an account that may make units in the place reads OK; nothing is asked and nothing is changed' {
        Set-HVGiveFile
        Add-HVDirectoryAllow -Path $script:Place -Sid 'SID-helper' -Rights 'CreateChild' -Class $script:ChapterTwoUnitClass
        $run = Invoke-RdirRun
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be '1 of 1 lines are OK'
        @($global:HVLines | Where-Object { $_ -eq "INFO The rights of CORP\helper in Active Directory are read. Where: $($script:Place)." }).Count |
            Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq "OK R-1 the access list of $($script:Place) allows it." }).Count | Should -Be 1
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
        @($global:HVWho.Changes).Count | Should -Be 0
    }

    # Given an account that the access list does not allow to make units; When task 7.5 runs; Then the line is MISSING
    # and says that step 8 gives it, the row reads GAPS and the step goes on; So that a missing right is found
    # before the work and never shown as OK; As measured by the line, the row and the exit code 1.
    It 'S-RDIR-2: a right that the access list does not allow is MISSING, with what gives it; the row reads GAPS' {
        Set-HVGiveFile
        $run = Invoke-RdirRun
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '0 of 1 lines are OK; MISSING: R-1'
        $said = "FAIL R-1 MISSING: the access list of $([regex]::Escape($script:Place)) does not allow it to the account\. Step 8 gives it \(task 8\.6\)\."
        (Get-RdirText) | Should -Match $said
    }

    # Given the access list cannot be read, the directory does not have the account any more, or the directory does
    # not answer the question about the account; When task 7.5 runs; Then the line is NOT CHECKED with the reason and
    # the step reads on; So that a failed read is never taken for a right that is there, or for one that is missing,
    # and never stops the step; As measured by the lines, the rows and the exit code.
    It 'S-RDIR-3: an access list or an account that cannot be read, or an account that is gone, reads NOT CHECKED and the step goes on' {
        Set-HVGiveFile
        $global:HVWho.AclUnread = $true
        $unread = Invoke-RdirRun
        $unread.Rows[0].Result | Should -Be 'GAPS'
        $unread.Rows[0].Detail | Should -Be '0 of 1 lines are OK; NOT CHECKED: R-1'
        (Get-RdirText) | Should -Match 'WARN R-1 NOT CHECKED: it could not be read: The server is not operational\.'
        Reset-HVGive
        Set-HVGiveFile -Worker 'CORP\nobody'
        $global:HVLines.Clear()
        $gone = Invoke-RdirRun
        $gone.Rows[0].Detail | Should -Be '0 of 1 lines are OK; NOT CHECKED: R-1'
        (Get-RdirText) | Should -Match 'WARN R-1 NOT CHECKED: Active Directory has no account CORP\\nobody\. Task 7\.2 names the account again\.'
        Reset-HVGive
        Set-HVGiveFile
        $global:HVLines.Clear()
        Mock Get-ADUser { throw 'The server is not operational' }
        $down = Invoke-RdirRun
        $down.Exit | Should -Be 1
        $down.Rows[0].Result | Should -Be 'GAPS'
        $down.Rows[0].Detail | Should -Be '0 of 1 lines are OK; NOT CHECKED: R-1'
        (Get-RdirText) | Should -Match 'WARN R-1 NOT CHECKED: it could not be read: The server is not operational\.'
    }

    # Given the person at the console does the work with their own account and is an administrator of the domain; When
    # task 7.5 runs; Then the right reads OK through that group, without a look at the access list; and Given the
    # same account is no administrator; Then the access list is read; So that an administrator is not told that a
    # right is missing which the group gives; As measured by the lines, with an access list that cannot be read.
    It 'S-RDIR-4: an administrator of the domain at the console holds the right through its group; any other account is read from the list' {
        Set-HVGiveFile -By 'both' -Worker 'CORP\admin' -Azure 'admin@corp.example'
        $global:HVWho.AclUnread = $true
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-544', 'S-1-5-21-1-2-3-512') }
        $run = Invoke-RdirRun
        $run.Rows[0].Result | Should -Be 'OK'
        @($global:HVLines | Where-Object { $_ -eq 'OK R-1 the account is an administrator of the domain: it may.' }).Count | Should -Be 1
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
        $plain = Invoke-RdirRun
        $plain.Rows[0].Detail | Should -Be '0 of 1 lines are OK; NOT CHECKED: R-1'
    }

    # Given task 7.2 has not been answered, or the commands for Active Directory are not on the server; When task
    # 7.5 comes up; Then it is left out with the reason; and the step says that every task of it is real; So that
    # the step goes on and nobody takes a dry task for a real one; As measured by the rows, the head and the list.
    It 'S-RDIR-5: without the answers of task 7.2, or without the tool, the task is left out with the reason; the step names it as real' {
        $none = Invoke-RdirRun
        $none.Exit | Should -Be 0
        $none.Rows[0].Result | Should -Be 'SKIP'
        $none.Rows[0].Detail | Should -Be 'task 7.2 has not said yet who does the work and where: it writes the account and the place that are read here'
        Set-HVGiveFile
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'missing'; Text = 'missing' } }) }
        $tool = Invoke-RdirRun
        $tool.Rows[0].Detail | Should -Be 'a tool for it is not on this server (RSAT-AD-PowerShell): task 7.1 installs it'
        $global:HVLines.Clear()
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 7
        $real = '^WARN IN THIS VERSION every task of this step does its work for real, each after its own questions\.'
        @(Get-HVLineMatch $real).Count | Should -Be 1
        $list = 'INFO 7.5 The rights of the Active Directory account (real in this version): it reads'
        @($global:HVLines | Where-Object { $_ -eq $list }).Count | Should -Be 1
    }

    # Given task 7.2 chose an OU made for the new cluster beforehand; When task 7.5 runs; Then it reads no right to
    # make an OU, and its one line reads OK when the OU is there and MISSING when it is gone; and task 8.6 is left out
    # with the reason, its list of rights empty; So that a customer who prepared the OU sees no false gap and is offered
    # no right; As measured by the lines, the rows and the reason.
    It 'S-RDIR-6: for an OU made beforehand no right to make one is read or given; the OU is read to be there' {
        Set-HVGiveFile
        $made = [ordered]@{ unitPlace = $script:Place; unitThere = $true; unit = 'AzureLocal' }
        Save-ChapterTwoParameters -Sections ([ordered]@{ directory = $made })
        Mock Test-ChapterTwoDirectoryPath { "$Path" -eq 'OU=AzureLocal,OU=Servers,DC=corp,DC=example' }
        $run = Invoke-RdirRun
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be '1 of 1 lines are OK'
        (Get-RdirText) | Should -Match 'OK R-1 OU=AzureLocal,OU=Servers,DC=corp,DC=example is there: no right to make an OU is needed\.'
        (Get-RdirText) | Should -Not -Match 'Active Directory are read\. Where'
        Mock Test-ChapterTwoDirectoryPath { $false }
        (Invoke-RdirRun).Rows[0].Detail | Should -Be '0 of 1 lines are OK; MISSING: R-1'
        $directory = (Read-ChapterTwoParameters).directory
        Get-GiveDirectoryLeftOut -Ctx @{ Give = @{ Directory = $directory; Both = $false } } |
            Should -Be 'the OU AzureLocal was made for the new cluster beforehand: no right to make one is given'
        @(Get-GiveDirectoryRights -Give @{ Directory = $directory }).Count | Should -Be 0
    }
}
