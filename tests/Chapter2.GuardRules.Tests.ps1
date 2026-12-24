# The rules of the guard (AzureLocalCluster/Guard) one by one: when the new cluster counts as formed (S-GRD-1), the two lists
# that steps 18 and 17 write (S-GRD-2, S-GRD-3), the nodes of an old cluster (S-GRD-4), what a release needs (S-GRD-5), a server
# with a cluster that nobody knows (S-GRD-6), and the states of a join (S-GRD-9). Whole runs of steps 13 and 14 are in
# Chapter2.Guard.Tests.ps1, and the note of task 15.5 (S-GRD-10) is in Chapter2.FormAfter.Tests.ps1. The stand-in is
# Helpers/Extra.Guard.ps1: no test asks a real directory or reaches a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What the guard says of server $Number of the plan: why it is refused, or 'taken'.
    function script:Get-GuardWord {
        param([int]$Number = 2)
        $guard = Get-ServerGuard -Tag "ABC123$Number" -Name "AZN-0$Number"
        if ($guard.Stop) { return $guard.Stop }
        return 'taken'
    }
    function script:Get-GuardFormed { return "$(Get-GuardFormedWhy -Place (Get-FormPlace))" }
    function script:Set-GuardText { param([string]$Kind, [string]$Text) [System.IO.File]::WriteAllText((Get-GuardFilePath -Kind $Kind), $Text) }
    # The record of step 11 for a node of the old cluster: held paused, or given back.
    function script:Set-GuardPause {
        param([string]$Node = 'OLD-N1', [string]$Cluster = 'AZL-OLD', [string]$ResumedAt = '')
        Save-ChapterTwoDrainRecord -Record @{ Cluster = $Cluster; Node = $Node; RecordedAt = '2026-12-20T09:00:00Z'; PausedAt = '2026-12-20T09:05:00Z'
            ResumedAt = $ResumedAt; InPlacement = $false; Vms = @(); Roles = @(); Found = $false }
    }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The rules of the guard, one by one' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 2
        Install-HVServerMocks
        Install-HVGuardWorld
    }

    # Given what the notes, Azure and the directory say of the new cluster, one after another; When the guard asks whether it is formed;
    # Then a note of task 15.5 or a move of step 16 decides alone; without one Azure decides when this window is signed in and Azure
    # shows a deployment, and one that failed, or a plan that was only validated, is no formed cluster; else the directory decides;
    # and when none of them can say it, the cluster counts as formed; So that a cluster that carries VMs is never taken for one
    # that is not there, and a window without a sign-in to Azure can still prepare the first server; As measured by the reasons.
    It 'S-GRD-1: the new cluster counts as formed by a note, by Azure or by the directory, and when nobody can say it' {
        Get-GuardFormed | Should -Be 'the directory holds an account of that name'
        $global:HVGuard.There = $false
        Get-GuardFormed | Should -Be ''
        $global:HVGuard.Directory = 'The server is not operational.'
        Get-GuardFormed | Should -Be 'neither Azure nor the directory says that it is not (The server is not operational)'
        Mock Get-GuardAccounts { @{ Name = 'AZN-01$'; Group = '515' } }
        Get-GuardFormed | Should -Be 'neither Azure nor the directory says that it is not (the directory of corp.example shows not even its domain controllers)'
        Install-HVGuardWorld
        $global:HVGuard.Directory = ''
        foreach ($case in @(@('Deploy', 'Provisioning', $true), @('Deploy', 'Succeeded', $true), @('Deploy', 'Failed', $false),
                @('Deploy', 'Canceled', $false), @('Validate', 'Succeeded', $false))) {
            $global:HVGuard.Azure = @{ Mode = $case[0]; State = $case[1] }
            $global:HVGuard.There = -not $case[2]
            $want = $(if ($case[2]) { "Azure says of its deployment: $($case[1])" } else { '' })
            Get-GuardFormed | Should -Be $want -Because "Azure says $($case[0]) $($case[1])"
        }
        $global:HVGuard.Silent = 'Azure gave no answer'
        Get-GuardFormed | Should -Be 'the directory holds an account of that name'
        $global:HVGuard.There = $false
        Get-GuardFormed | Should -Be ''
        Mock Test-ChapterTwoAzureWindow { throw 'the tools of task 7.1 are not there' }
        Get-GuardFormed | Should -Be ''
        $other = [ordered]@{ cluster = 'AZL-OTHER'; at = '2026-12-22 21:00 UTC' }
        Save-ChapterTwoParameters -Sections ([ordered]@{ formed = $other })
        Get-GuardFormed | Should -Be ''
        $path = Get-AcrossRecordPath
        [System.IO.File]::WriteAllText($path, '{ "moves": [ { "id": "11111111-1111-1111-1111-111111111111", "name": "APP01", "toCluster": "AZL-NEW" } ] }')
        Get-GuardFormed | Should -Be 'step 16 began to move VMs to it'
        [System.IO.File]::WriteAllText($path, 'no record of this wizard')
        Get-GuardFormed | Should -Match 'cannot be read as the record of this step'
        Save-FormFormed -Place @{ Cluster = 'AZL-NEW' }
        Get-GuardFormed | Should -Match '\Atask 15\.5 read it as formed, \d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
    }

    # Given a list of step 17, or a record of step 18, that is no text of this wizard, that another server wrote, or that names a
    # state which no version of this wizard writes; When the guard asks it; Then every server is refused with that reason, and the
    # file stays as it was; So that a file that nobody can read is never taken for one that names nobody; As measured by the words and
    # the text of the file.
    It 'S-GRD-2: a list of step 17 or a record of step 18 that cannot be read refuses every server, and is not written over' {
        foreach ($kind in 'takedown', 'join') {
            Set-GuardText -Kind $kind -Text 'not a text of this wizard'
            Get-GuardWord | Should -Match "\Anobody knows whether AZN-02 \(service tag ABC1232\) is still needed: the .*\.$kind\.json cannot be read"
            [System.IO.File]::ReadAllText((Get-GuardFilePath -Kind $kind)) | Should -Be 'not a text of this wizard'
            Set-GuardText -Kind $kind -Text '{ "_computer": "OTHER-HOST", "released": {}, "joins": {} }'
            Get-GuardWord | Should -Match 'is still needed: the .* was written by another server \(OTHER-HOST\)'
            [System.IO.File]::Delete((Get-GuardFilePath -Kind $kind))
        }
        Set-HVRelease -States @{ ABC1232 = 'erased' }
        Get-GuardWord | Should -Match "is still needed: the list of step 17 says 'erased' of OLD-N2, and this wizard never writes that\z"
    }

    # Given releases in the list of step 17; When a task notes what happened to a server; Then the state goes forward alone, with its
    # time; a later note of an earlier state changes nothing; a server without a release gets none; and when the file cannot be written,
    # the task goes on with a warning that names what is not noted; So that a release works once and is never made by a task of
    # step 14; As measured by the list after each note and the warning.
    It 'S-GRD-3: a release goes forward only, is never made by a task of step 14, and a note that is lost is said' {
        Set-HVRelease -States @{ ABC1232 = 'released' }
        $ctx = @{ Idrac = @{ Plan = @{ serviceTag = 'ABC1232'; name = 'AZN-02' } } }
        foreach ($step in @(@('install begun', 'install begun'), @('released', 'install begun'), @('cleared', 'cleared'), @('install begun', 'cleared'))) {
            Save-GuardState -Ctx $ctx -State $step[0]
            (Get-GuardRelease -Tag 'ABC1232').State | Should -Be $step[1]
        }
        $entry = (Read-GuardFile -Kind 'takedown')['released'].ABC1232
        $when = '\d{4}-\d\d-\d\dT[\d:]+Z'
        "$(ConvertTo-DrainTime $entry.installbegun)|$(ConvertTo-DrainTime $entry.cleared)" | Should -Match "\A$when\|$when\z"
        $ctx.Idrac.Plan = @{ serviceTag = 'ABC1239'; name = 'AZN-09' }
        Save-GuardState -Ctx $ctx -State 'cleared'
        @((Read-GuardFile -Kind 'takedown')['released'].PSObject.Properties.Name) | Should -Be @('ABC1232')
        @((Read-GuardFile -Kind 'takedown')['nodes']).Count | Should -Be 3
        Set-GuardText -Kind 'takedown' -Text 'not a text of this wizard'
        Save-GuardState -Ctx $ctx -State 'cleared'
        $said = "WARN The list of step 17 could not be told 'cleared' of AZN-09: steps 13, 14 and 17 go on taking it for an old server"
        ($global:HVLines -join ' ') | Should -Match $said
    }

    # Given a server without a release, and an old cluster that names no service tag for a node, that cannot be read, that step 11
    # gave its node back to, or whose record was set aside; When the guard asks; Then a server that is a node of it is refused, and so is
    # one that could be a node; a server whose name of today is another one, and a new server, are taken; and the words say what to do
    # when that cluster is gone for good; So that a node of a cluster with VMs is refused also when it is switched off, and a new server
    # is no dead end; As measured by the words.
    It 'S-GRD-4: a node of an old cluster is known by its service tag, by its noted name, or is taken for one that could be' {
        $global:HVGuard.There = $false
        Get-GuardWord -Number 1 | Should -Be 'taken'
        Get-GuardWord -Number 9 | Should -Be 'taken'
        $global:HVGuard.Nodes['OLD-N3'].Tag = ''
        $could = 'may be the node OLD-N3 of the old cluster AZL-OLD, which does not name the service tag of that node\. This version releases no'
        foreach ($n in 3, 9) { Get-GuardWord -Number $n | Should -Match $could }
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '3' = 'old-n3.corp.example' } } })
        Get-GuardWord -Number 3 | Should -Match 'is the node OLD-N3 of the old cluster AZL-OLD, and has no release'
        Get-GuardWord -Number 9 | Should -Be 'taken'
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '3' = 'other.corp.example' } } })
        Get-GuardWord -Number 3 | Should -Be 'taken'
        $global:HVGuard.Nodes['OLD-N3'].Tag = 'ABC1233'
        foreach ($node in 'OLD-N1', 'OLD-N2', 'OLD-N3') { $global:HVGuard.Nodes[$node].On = $false }
        $lost = 'may be a node of the old cluster AZL-OLD, which could not be read now \(none of its nodes answers\)\. This version releases no server'
        Get-GuardWord -Number 2 | Should -Match "$lost.*Once it is gone for good, move its record aside"
        $global:HVGuard.Nodes['OLD-N3'].On = $true
        Set-GuardPause -ResumedAt '2026-12-20T11:00:00Z'
        Get-GuardWord -Number 1 | Should -Match 'is the node OLD-N1 of the old cluster AZL-OLD, and has no release'
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        Get-GuardWord -Number 2 | Should -Be 'taken'
        Set-GuardPause -Cluster 'AZL-OLD/OLD-N1'
        Get-GuardWord -Number 2 | Should -Match 'is the node OLD-N2 of the old cluster AZL-OLD, and has no release'
        Get-GuardWord -Number 1 | Should -Be 'taken'
        # once the new cluster is formed, and this server is not in it, the pause of step 11 is not enough any more
        $global:HVGuard.There = $true
        $global:HVGuard.Nodes.Remove('AZN-01')
        $global:HVGuard.Nodes['AZN-02'] = @{ Cluster = 'AZL-NEW'; Tag = 'ABC1232'; On = $true }
        Get-GuardWord -Number 1 | Should -Match 'is the node OLD-N1 of the old cluster AZL-OLD, and has no release'
        # the list of step 17 names the old cluster and its nodes also when no record of step 11 does, and none of them answers
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        foreach ($node in 'OLD-N1', 'OLD-N2', 'OLD-N3') { $global:HVGuard.Nodes[$node].On = $false }
        Set-HVRelease -States @{ ABC1232 = 'released' }
        Get-GuardWord -Number 3 | Should -Match 'is the node OLD-N3 of the old cluster AZL-OLD, and has no release'
    }

    # Given a server that step 17 released, and another old node that cannot be read, that another server answers for, or that is a
    # node of the new cluster by now; then the released server itself with a VM again, and one whose install has begun; When the guard
    # asks; Then the first two and the VM refuse it; the node of the new cluster holds nobody back; a read without a VM renews the time of the
    # release, and a time that has not come yet is no proof; and a server whose install has begun is taken without a read; So
    # that a release that is days old erases nothing that somebody put there since; As measured by the words and the time in the list.
    It 'S-GRD-5: a release holds only while every other old server, and the server itself, is read without a VM' {
        Set-HVRelease -States @{ ABC1232 = 'released'; ABC1233 = 'released' } -Hours 30
        $global:HVServers.Remove('OLD-N3')
        Get-GuardWord | Should -Match 'but the old node OLD-N3 could not be read now \(Connecting to remote server OLD-N3 failed.*\), and it is not cleared'
        $global:HVServers['OLD-N3'] = New-HVServer -Number 9
        Get-GuardWord | Should -Match 'the old node OLD-N3 could not be read now: its name reaches the server with the service tag ABC1239\. No old server'
        $global:HVGuard.Nodes['AZN-03'] = @{ Cluster = 'AZL-NEW'; Tag = 'ABC1233'; On = $true }
        $global:HVServers['OLD-N2'].Facts.VMs = 2
        Get-GuardWord | Should -Be 'AZN-02 (service tag ABC1232) has 2 VM(s) now. They are moved or removed first'
        ([DateTime]::UtcNow - [DateTime]::Parse((Get-GuardRelease -Tag 'ABC1232').ReadAt).ToUniversalTime()).TotalHours | Should -BeGreaterThan 29
        $global:HVServers['OLD-N2'].Facts.VMs = 0
        Get-GuardWord | Should -Be 'taken'
        ([DateTime]::UtcNow - [DateTime]::Parse((Get-GuardRelease -Tag 'ABC1232').ReadAt).ToUniversalTime()).TotalMinutes | Should -BeLessThan 5
        $global:HVServers.Remove('OLD-N2')
        Get-GuardWord | Should -Be 'taken'
        Set-HVRelease -States @{ ABC1232 = 'released' } -Hours (-3)
        Get-GuardWord | Should -Match 'last read without a VM too long ago \(\S+ \S+ UTC, a time that has not come yet: a clock is wrong\)'
        Set-HVRelease -States @{ ABC1232 = 'install begun' } -Hours 90
        Get-GuardWord | Should -Be 'taken'
        (Get-ServerGuard -Tag 'ABC1232' -Name 'AZN-02').Released | Should -BeTrue
        Set-HVRelease -States @{ ABC1232 = 'cleared' } -Hours 90
        (Get-ServerGuard -Tag 'ABC1232' -Name 'AZN-02').Released | Should -BeFalse
    }

    # Given a server that carries the database of a cluster while its cluster service does not run, and no list or record of the
    # wizard names that cluster; and the same mark on the node that step 11 holds paused; When task 13.1 reads it; Then the first ends the
    # step with what to do, and the second is prepared; So that a node whose service has stopped is never taken for a server of no
    # cluster; As measured by the rows.
    It 'S-GRD-6: a server with the database of a cluster, whose cluster service does not run, is prepared only when step 11 paused it' {
        $global:HVGuard.There = $false
        foreach ($n in 1, 2) { $global:HVServers["OLD-N$n"].Facts.Cluster = 'Stopped'; $global:HVServers["OLD-N$n"].Facts.Database = $true }
        foreach ($n in 1, 2) { $global:HVGuard.Nodes["OLD-N$n"].On = $false }
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        $row = @((Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers '2', 'OLD-N2').Rows)[0]
        $row.Result | Should -Be 'STOP'
        $row.Detail | Should -Match '\AOLD-N2 is a node of a cluster, and its cluster service does not run: nobody can say .* \(Start-Service ClusSvc\)'
        Set-HVNewPaused
        $global:HVAnswers.Clear()
        @((Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers '1', 'OLD-N1').Rows)[0].Result | Should -Be 'OK'
    }

    # Given a record of step 18 that says of a server that its join was only shown, that it was begun, or that it is done; When the
    # guard asks; Then the first is taken, for nobody typed the command, and the two others are refused, each with its words; So that a
    # window that was closed too early is no dead end, and a server that joined is never taken; As measured by the words.
    It 'S-GRD-9: a join that was only shown holds nobody back; one that was begun or is done does' {
        $global:HVGuard.There = $false
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        Set-HVJoinNote -Tag 'ABC1232' -State 'shown'
        Get-GuardWord | Should -Be 'taken'
        Set-HVJoinNote -Tag 'ABC1232' -State 'started'
        Get-GuardWord | Should -Match '\Athe join of AZN-02 \(service tag ABC1232\) to the cluster AZL-NEW was begun and has not ended \(the record'
        Get-GuardWord -Number 3 | Should -Be 'taken'
        Set-HVJoinNote -Tag 'ABC1232' -State 'done'
        Get-GuardWord | Should -Match '\AAZN-02 \(service tag ABC1232\) has joined the cluster AZL-NEW \(the record of step 18\)'
    }
}
