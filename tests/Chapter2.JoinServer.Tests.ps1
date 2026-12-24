# Step 18 of chapter 2, task 18.2 for real: the server that joins is compared with the cluster (S-ADD-10, S-ADD-11, S-ADD-24, S-ADD-25).
# Every run is task 18.1 and then task 18.2, as the step runs them. Each line by itself, and the reads that fail, are in
# Chapter2.JoinLines.Tests.ps1. The stand-in: Helpers/Extra.JoinServer.ps1. No test reaches a real server, a real directory or Azure.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Tasks 18.1 and 18.2 in one run: the first cluster of the list, then the first server that is no node of it yet.
    function script:Invoke-JoinRun {
        param([string[]]$Answers = @('1', '1'), [string[]]$Ids = @('18.1', '18.2'))
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVFit.Asked) { $list.Clear() }
        return (Invoke-HVEntryRun -Key 18 -Ids $Ids -Answers $Answers)
    }
    function script:Get-JoinRow2 { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '18.2' })[0] }
    function script:Get-JoinSaid { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-JoinConsole { return ($global:HVConsole -join "`n") }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVFit'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 18, task 18.2: the server that joins is compared with the cluster' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVFit
        Install-HVFitMocks
    }

    # Given a server that is an old node without a release, has one data drive less, a storage port with an address, a port of another speed, an
    # old computer account with its name, and less memory and fewer cores; and then the same server with an entry of step 17 that says
    # cleared; When task 18.2 compares it with the cluster; Then the five faults are MISSING with the values of the node and of the
    # server, its size is a warning alone, and with the entry its line reads free; So that no change is made for a join that must not
    # happen; As measured by exactly five lines that are MISSING, what to do for a server of an old cluster and for an old account in a version
    # whose tasks 17.6 and 17.8 are a dry run (neither line names such a task as the one that does it), one warning, the exit
    # code 1, and the list and the record of steps 18 and 17, which are as before.
    It 'S-ADD-10: a server with five faults has five lines that are MISSING, each with both values, and its memory is only told' {
        [System.IO.File]::Delete((Get-GuardFilePath -Kind 'takedown'))
        $seen = $global:HVFit.Seen
        $seen.Drives = @($seen.Drives | Select-Object -Skip 1)
        $seen.Ports[1].Speed = [long]1000000000
        $seen.Ports[3].Addresses = @('10.71.1.7')
        $seen.MemoryGB = 256
        $seen.Cores = 32
        $global:HVFit.Account = $true
        $run = Invoke-JoinRun
        $run.Exit | Should -Be 1
        (Get-JoinRow2 $run).Result | Should -Be 'GAPS'
        (Get-JoinRow2 $run).Detail | Should -Be '5 of 10 lines are OK; MISSING: N-2, N-3, N-4, N-5, N-10'
        @($global:HVLines | Where-Object { $_ -match '^FAIL N-\d+ MISSING: ' }).Count | Should -Be 5
        @($global:HVLines | Where-Object { $_ -match '^WARN (?!checked: 5 of 10)' }).Count | Should -Be 1
        $text = Get-JoinSaid
        $text | Should -Match ('FAIL N-2 MISSING: AZN-02 \(service tag ABC1232\) is the node OLD-N2 of the old cluster AZL-OLD, and has no release\. ' +
            'This version releases no server of an old cluster that still stands')
        $text | Should -Match 'FAIL N-3 MISSING: it has 5 x HDD 1118 GB; 2 x SSD 373 GB, and AZN-01 gives the pool 6 x HDD 1118 GB; 2 x SSD 373 GB\.'
        $text | Should -Match 'FAIL N-4 MISSING: its port Port2 runs at 1 Gbit/s, that of AZN-01 at 10 Gbit/s\.'
        $text | Should -Match 'FAIL N-5 MISSING: its storage port Port4 holds the address 10\.71\.1\.7\.'
        $text | Should -Match ('FAIL N-10 MISSING: Active Directory has a computer account AZN-02 already, and a server joins with a new one\. A person ' +
            'who knows it removes it from the directory, once nobody needs it any more\.')
        $text | Should -Match 'WARN AZN-02 has 256 GB of memory, AZN-01 has 512 GB; and 32 processor cores, AZN-01 has 64\. The join is possible\.'
        [System.IO.File]::Exists((Get-GuardFilePath -Kind 'takedown')) | Should -BeFalse
        [System.IO.File]::Exists((Get-GuardFilePath -Kind 'join')) | Should -BeFalse
        Set-HVRelease @{ 'ABC1232' = 'cleared' }
        $free = Invoke-JoinRun
        (Get-JoinRow2 $free).Detail | Should -Be '6 of 10 lines are OK; MISSING: N-3, N-4, N-5, N-10'
        (Get-JoinSaid) | Should -Match 'OK N-2 it is in no cluster and in no domain, no old cluster has it, and its service tag ABC1232 is none of the nodes'''
    }

    # Given a server that fits; When task 18.2 compares it; Then the ten lines read OK, both sides stand next to each other in one
    # table, the node was read by its name and the server by its address, and what was read is kept for the tasks after it; So that
    # the person sees what was compared, and no later task works from a text that was typed; As measured by the lines, the table, the
    # reads, the kept server, the password that was asked once and shown nowhere, and the length of every line.
    It 'S-ADD-10: a server that fits reads OK in ten lines, and both sides stand next to each other' {
        $run = Invoke-JoinRun
        $run.Exit | Should -Be 0
        (Get-JoinRow2 $run).Detail | Should -Be '10 of 10 lines are OK'
        @($global:HVFit.Asked) | Should -Be @('Seen to AZN-01.corp.example', 'Node to 10.10.50.12')
        $text = Get-JoinSaid
        $text | Should -Match 'OK N-1 both run version 12\.2606\.1003\.205, build 26100\.34034: it was chosen when AZN-02 was registered\.'
        $text | Should -Match 'OK N-3 it has 6 x HDD 1118 GB; 2 x SSD 373 GB, as AZN-01 gives the pool; all of them are healthy and empty\.'
        $text | Should -Match 'OK N-4 Port1 10 Gbit/s, Port2 10 Gbit/s, Port3 25 Gbit/s, Port4 25 Gbit/s, as on AZN-01\.'
        $text | Should -Match 'OK N-5 Port3, Port4: up, with no address, no VLAN and no default route\.'
        $text | Should -Match 'OK N-6 10\.10\.50\.12 is on Port1, outside of the range of the services \(10\.10\.50\.60 to 10\.10\.50\.65\)\.'
        $text | Should -Match 'OK N-7 DNS 10\.10\.50\.2, 10\.10\.50\.3; time from 10\.10\.50\.2, as on AZN-01\.'
        $text | Should -Match 'OK N-8 AZN-02 reaches AZN-01 on 445 and 5985, and AZN-01 reaches it on 5985\.'
        $text | Should -Match 'OK N-9 it is connected, in the resource group rg-azl-old, eastus, as the nodes\.'
        $text | Should -Match 'OK N-10 it knows no computer AZN-02\.'
        $console = Get-JoinConsole
        $console | Should -Match '(?m)^Name\s+AZN-01\s+AZN-02, service tag ABC1232\s*$'
        $console | Should -Match '(?m)^Version\s+12\.2606\.1003\.205\s+12\.2606\.1003\.205\s*$'
        $console | Should -Match '(?m)^Drives SSD 373 GB\s+2\s+2\s*$'
        $console | Should -Match '(?m)^Port Port3\s+25 Gbit/s\s+25 Gbit/s\s*$'
        $console | Should -Match '(?m)^Port Port5\s+no link\s+no link\s*$'
        $console | Should -Match '(?m)^Time server 1\s+DC01\.corp\.example\s+10\.10\.50\.2\s*$'
        $console | Should -Match '(?m)^Memory, GB\s+512\s+512\s*$'
        $console | Should -Match '(?m)^Package of the maker\s+2\.1\.0\.0\s+not compared\s*$'
        $global:HVNew.Asked | Should -Be 1
        ($global:HVLines + $global:HVConsole + $global:HVPrompts -join "`n") | Should -Not -Match 'Pass-word-of-the-test-1|https?://'
        @($global:HVLines | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
        @($console -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given three new servers whose chosen version nobody has noted: one with another build of Windows, one with the build of the cluster from an
    # image that is not known to be the same, and one with the same build and the same image, on a cluster that still runs the version it
    # was formed with; and then the third on a cluster that was updated since; When task 18.2 compares each; Then the first reads
    # MISSING, the second NOT CHECKED, the third OK, and the fourth NOT CHECKED; So that no server joins with a system of another
    # version; As measured by the line, which holds both builds and both image notes, and by the output, which names no web address.
    It 'S-ADD-11: without a noted version, the build and the image of both sides decide, and only on a cluster that was not updated' {
        $both = 'AZN-02 was installed from azl-ab\.iso \(8 GB, SHA-256 ABABABABABAB\.\.\.\), AZN-01 from azl-ab\.iso \(8 GB, SHA-256 ABABABABABAB\.\.\.\)'
        Set-HVFitNotes -Images @{ '1' = 'AB'; '2' = 'AB' }
        $same = Invoke-JoinRun
        (Get-JoinRow2 $same).Detail | Should -Be '10 of 10 lines are OK'
        (Get-JoinSaid) | Should -Match "OK N-1 both run build 26100\.34034; ${both}: one file; the cluster still runs version 12\.2606\.1003\.205\."
        $global:HVFit.Seen.Build = '26100.32230'
        $older = Invoke-JoinRun
        (Get-JoinRow2 $older).Detail | Should -Be '9 of 10 lines are OK; MISSING: N-1'
        $text = Get-JoinSaid
        $text | Should -Match "FAIL N-1 MISSING: AZN-02 runs build 26100\.32230, the cluster build 26100\.34034; $both\. Install the server again"
        $text | Should -Not -Match 'https?://'
        $global:HVFit.Seen.Build = '26100.34034'
        Set-HVFitNotes -Images @{ '1' = 'AB'; '2' = 'CD' }
        $other = Invoke-JoinRun
        (Get-JoinRow2 $other).Detail | Should -Be '9 of 10 lines are OK; NOT CHECKED: N-1'
        $text = Get-JoinSaid
        $text | Should -Match 'WARN N-1 NOT CHECKED: both run build 26100\.34034; AZN-02 was installed from azl-cd\.iso \(8 GB, SHA-256 CDCDCDCDCDCD\.'
        $text | Should -Match 'nobody knows that both were installed from one image\. Install the server again \(step 14\), from an image of the version'
        Set-HVFitNotes -Images @{ '1' = 'AB'; '2' = 'AB' }
        $global:HVJoin.System.Initial = '12.2604.1003.10'
        $updated = Invoke-JoinRun
        (Get-JoinRow2 $updated).Detail | Should -Be '9 of 10 lines are OK; NOT CHECKED: N-1'
        (Get-JoinSaid) | Should -Match 'the cluster was formed with version 12\.2604\.1003\.10 and runs 12\.2606\.1003\.205 now\. Install'
        (Get-JoinConsole) | Should -Match '(?m)^System\s.+, version 12\.2606\.1003\.205; it was formed with version 12\.2604\.1003\.10\s*$'
    }

    # Given a server whose version was noted when it was registered, or whose own system names one; When the image, the note or the cluster says
    # something else; Then the version that was chosen decides before the image does, a version that is not that of the
    # cluster is MISSING, and a note of an older system counts for nothing; So that the line is right after Microsoft's command
    # has raised the system, which the image cannot know; As measured by the line N-1 in each case.
    It 'S-ADD-25: the version that was chosen at the registration decides: <Why>' -ForEach @(
        @{ Why = 'another image, the same version'; Images = @{ '1' = 'AB'; '2' = 'CD' }; Chosen = '12.2606.1003.205'; Want = '^OK N-1 both run version' }
        @{ Why = 'no image is known, the same version'; Images = @{}; Chosen = '12.2606.1003.205'; Want = '^OK N-1 both run version' }
        @{ Why = 'the cluster was updated since, to that version'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = '12.2606.1003.205'
            Initial = '12.2604.1003.10'; Want = '^OK N-1 both run version' }
        @{ Why = 'the same image, another version'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = '12.2607.1002.3'
            Want = '^FAIL N-1 MISSING: version 12\.2607\.1002\.3 was chosen when it was registered \(task 14\.9\), and the cluster runs 12\.2606' }
        @{ Why = 'its own system names another version'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = ''; Own = '12.2607.1002'
            Want = '^FAIL N-1 MISSING: AZN-02 says of itself that it is of version 12\.2607\.1002, and the cluster runs 12\.2606' }
        @{ Why = 'its own system names nothing'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = ''; Own = ''; Want = '^OK N-1 both run build' }
        @{ Why = 'its own version only begins with the same digits'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = ''; Own = '12.2606.10'
            Want = '^FAIL N-1 MISSING: AZN-02 says of itself that it is of version 12\.2606\.10,' }
        @{ Why = 'the notes are older than its system'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = '12.2606.1003.205'; Installed = '2026-12-19 12:00'
            Want = '^WARN N-1 NOT CHECKED: both run build 26100\.34034; AZN-02 was installed from an image that nobody has noted, ' }
        @{ Why = 'its system is older than the note of its image'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = ''; Installed = '2026-12-14 12:00'
            Want = '^WARN N-1 NOT CHECKED: both run build 26100\.34034; AZN-02 was installed from an image that nobody has noted, ' }
        @{ Why = 'it was registered three days after its install'; Images = @{}; Chosen = '12.2606.1003.205'; Installed = '2026-12-14 12:00'
            Want = '^OK N-1 both run version' }
        @{ Why = 'the image of a node that was not read'; Images = @{ '2' = 'AB'; '3' = 'AB' }; Chosen = ''; Third = $true
            Want = '^OK N-1 both run build 26100\.34034; .+, AZN-03 from azl-ab\.iso .+: one file; the cluster still runs' }
        @{ Why = 'a cluster that does not say its first version'; Images = @{ '1' = 'AB'; '2' = 'AB' }; Chosen = ''; Initial = ''
            Want = '^WARN N-1 NOT CHECKED: .+; the cluster does not say with which version it was formed\.' }) {
        $versions = @{}
        if ($Chosen) { $versions['2'] = $Chosen }
        Set-HVFitNotes -Images $Images -Versions $versions
        if ($Third) { $global:HVJoin.Base.Nodes += @{ Name = 'AZN-03'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1233' } }
        if ($null -ne $Initial) { $global:HVJoin.System.Initial = $Initial }
        if ($null -ne $Own) { $global:HVFit.Seen.Version = $Own }
        if ($Installed) { $global:HVFit.Seen.Installed = $Installed }
        $null = Invoke-JoinRun
        @($global:HVLines | Where-Object { $_ -match '^\w+ N-1 ' }).Count | Should -Be 1
        ((Get-JoinSaid) -replace '.*? (?=(OK|FAIL|WARN) N-1 )', '') | Should -Match $Want
    }
}
