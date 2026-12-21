# Step 7 of chapter 2, task 7.6 for real, second part (S-SRVR-10 to S-SRVR-15): what the task does when the old
# cluster or the account cannot be read, what it says of the task that gives a missing right, and what its readers
# themselves return: two of the scripts as they run on a server, and the identifiers of an account. The first part
# is Chapter2.RightsServers.Tests.ps1. The stand-ins: Helpers/Extra.Servers.ps1, Extra.Drain.ps1 and
# Extra.AddNode.ps1 for the cluster, Extra.Who.ps1 for the directory. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVAdmins -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 7, task 7.6: what cannot be read does not end the step' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoin
        Install-HVJoinMocks
        Set-HVDrain
        Install-HVDrainMocks
        Set-HVAdmins
        Install-HVAdminsMocks
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
        Set-HVGiveFile
    }

    # Given an old cluster whose node refuses the account at the console, and then a person who chooses no
    # cluster; When the task runs; Then this server is still read, the two lines about the cluster are NOT CHECKED
    # with the reason, the row reads GAPS, the step goes on and nothing is written; So that the state this task is
    # there to report does not end the step; As measured by the exit code, the row, the lines, the reads and the file.
    It 'S-SRVR-10: a cluster that cannot be read, or that is not chosen, leaves its lines NOT CHECKED and the step goes on' {
        Add-HVServersMember
        Mock Get-ChapterTwoDrainCluster { throw 'Access is denied.' }
        $run = Invoke-HVServersRun
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '1 of 3 lines are OK; NOT CHECKED: SV-2, SV-3'
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $why = 'the old cluster was not read: RUN-N1 could not be read as a node of a cluster \(Access is denied\.\)\. It must answer by that '
        $why += 'name, and your account must be an administrator of it\. '
        $text | Should -Match ('WARN SV-2 NOT CHECKED: ' + $why + 'Run the task again and choose the old cluster, signed in as an')
        $text | Should -Match ('WARN SV-3 NOT CHECKED: ' + $why)
        $text | Should -Match 'INFO The rights of CORP\\helper are read: on this server only \(the old cluster was not read\)\.'
        @($global:HVAdmins.Reads) | Should -Be @('admins')
        "$((Read-ChapterTwoParameters).oldCluster.name)" | Should -Be ''
        $global:HVLines.Clear()
        $run = Invoke-HVServersRun -Answers @('9', '9', '9')
        $run.Exit | Should -Be 1
        $run.Rows[0].Detail | Should -Be '1 of 3 lines are OK; NOT CHECKED: SV-2, SV-3'
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match 'WARN SV-2 NOT CHECKED: the old cluster was not read: no cluster was chosen\.'
    }

    # Given an account that the directory does not have any more, and then a directory that does not answer; When
    # the task runs; Then every line is NOT CHECKED with the reason, nothing is asked, no server is read, nothing
    # is written and the step goes on; So that no right is read for an account that is not there; As measured by
    # the exit code, the row, the lines, the console, the reads and the file.
    It 'S-SRVR-11: an account that the directory does not have leaves every line NOT CHECKED, and nothing is asked' {
        $global:HVWho.Users.Remove('helper')
        $run = Invoke-HVServersRun
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '0 of 3 lines are OK; NOT CHECKED: SV-1, SV-2, SV-3'
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $text | Should -Match 'WARN SV-1 NOT CHECKED: Active Directory has no account CORP\\helper\. Task 7\.2 names the account again\.'
        ($global:HVConsole -join "`n") | Should -Not -Match 'Which cluster is the old cluster'
        @($global:HVAdmins.Reads).Count | Should -Be 0
        "$((Read-ChapterTwoParameters).oldCluster.name)" | Should -Be ''
        Mock Get-ADUser { throw 'The server is not operational' }
        $global:HVLines.Clear()
        $run = Invoke-HVServersRun
        $run.Exit | Should -Be 1
        $down = 'WARN SV-3 NOT CHECKED: the account could not be looked up in Active Directory: The server is not operational\.'
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match $down
        @($global:HVAdmins.Reads).Count | Should -Be 0
    }

    # Given the account of another person, and then one account that gives the rights and does the work; When a line
    # says who gives a right that is missing; Then it promises task 8.7 of step 8 for the account of another person
    # only, and else names an administrator of the servers; So that no line names a task that gives nothing (task 8.7
    # is left out for that account); As measured by the words.
    It 'S-SRVR-12: a missing right is promised to task 8.7 only for the account of another person' {
        Get-ServersGiver | Should -Be 'Step 8 gives it (task 8.7).'
        Get-ServersGiver -What 'what is missing' | Should -Be 'Step 8 gives what is missing (task 8.7).'
        Set-HVGiveFile -By 'both' -Worker 'CORP\admin' -Azure 'admin@corp.example'
        $both = 'An administrator of the servers gives it: for one account that gives the rights and does the work, step 8 gives none here.'
        Get-ServersGiver | Should -Be $both
    }
}

Describe 'Step 7, task 7.6: what its readers return' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given an access list of a cluster with an entry for a built-in group, one for a name that cannot be resolved
    # and one that refuses; When the script that runs on a node reads it; Then each entry has its name, its
    # identifier ('' when it cannot be resolved), what it may do and whether it allows; So that the lines judge
    # what the cluster holds; As measured by the entries.
    It 'S-SRVR-13: the access list of a cluster is read with the identifier of each entry' {
        $admins = (New-Object System.Security.Principal.SecurityIdentifier 'S-1-5-32-544').Translate([System.Security.Principal.NTAccount]).Value
        function Get-ClusterAccess {
            param($ErrorAction)
            [pscustomobject]@{ IdentityReference = $admins; ClusterRights = 'Full'; AccessControlType = 'Allow' }
            [pscustomobject]@{ IdentityReference = 'NOWHERE-X\nobody-there'; ClusterRights = 'Read'; AccessControlType = 'Deny' }
        }
        $read = @(& $script:ClusterAccessScript)
        $read.Count | Should -Be 2
        "$($read[0].Name)|$($read[0].Sid)|$($read[0].Rights)|$($read[0].Type)" | Should -Be "$admins|S-1-5-32-544|Full|Allow"
        "$($read[1].Name)|$($read[1].Sid)|$($read[1].Rights)|$($read[1].Type)" | Should -Be 'NOWHERE-X\nobody-there||Read|Deny'
    }

    # Given the computer that runs the tests; When the script that reads the group Administrators runs on it; Then
    # it names the computer and the group, and returns the members by identifier, the built-in administrator among
    # them; So that the read is proven where it runs, not only its stand-in; As measured by what it returns.
    It 'S-SRVR-14: the group Administrators of a server is read by identifier' {
        # the tests give this computer a made-up name: the read runs under its own
        $made = $env:COMPUTERNAME
        $env:COMPUTERNAME = [System.Environment]::MachineName
        try { $read = & $script:ServerAdminsScript } finally { $env:COMPUTERNAME = $made }
        "$($read.Name)" | Should -Be ([System.Environment]::MachineName)
        "$($read.Group)" | Should -Not -BeNullOrEmpty
        @($read.Sids).Count | Should -BeGreaterThan 0
        @($read.Sids | Where-Object { "$_" -notmatch '\AS-1-\d+(-\d+)+\z' }) | Should -BeNullOrEmpty
        @($read.Sids | Where-Object { "$_" -match '\AS-1-5-21-\d+-\d+-\d+-500\z' }).Count | Should -Be 1
    }

    # Given an account whose groups the directory works out, a built-in group among them, and then the account
    # that runs the wizard with the groups of its session; When its identifiers are asked for; Then they are its
    # own, its groups of the directory, and the two that every account has: no built-in group and no group of the
    # session; So that only what every server knows is matched; As measured by the list and the reads.
    It 'S-SRVR-15: the identifiers of an account are its own and its groups of the directory, no built-in group' {
        $sid = 'S-1-5-21-1-2-3-1104'
        Mock Get-ChapterTwoRunningSid { 'S-1-5-21-1-2-3-9999' }
        Mock Get-ADUser {
            $global:HVAsked = "$Identity|$($Properties -join ',')"
            $sids = @('S-1-5-21-1-2-3-513', 'S-1-5-32-544', 'S-1-5-21-1-2-3-512')
            $groups = $sids | ForEach-Object { New-Object System.Security.Principal.SecurityIdentifier $_ }
            [pscustomobject]@{ tokenGroups = $groups }
        }
        @(Get-ChapterTwoDirectoryGroups -Sid $sid) | Should -Be @('S-1-5-21-1-2-3-513', 'S-1-5-32-544', 'S-1-5-21-1-2-3-512')
        "$global:HVAsked" | Should -Be "$sid|tokenGroups"
        @(Get-ChapterTwoAccountSids -Sid $sid) | Should -Be @($sid, 'S-1-5-21-1-2-3-513', 'S-1-5-21-1-2-3-512', 'S-1-1-0', 'S-1-5-11')
        Mock Get-ChapterTwoRunningSid { 'S-1-5-21-1-2-3-1104' }
        Mock Get-ChapterTwoRunningGroups { @('S-1-1-0', 'S-1-5-32-544', 'S-1-5-4', 'S-1-5-21-1-2-3-513') }
        Mock Get-ADUser { throw 'the directory is not asked for the account of this session' }
        @(Get-ChapterTwoAccountSids -Sid $sid) | Should -Be @($sid, 'S-1-5-21-1-2-3-513', 'S-1-1-0', 'S-1-5-11')
    }
}
