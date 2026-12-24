# Step 17 of chapter 2, task 17.1 for real: whether the new cluster can take a server, the same lines once more for a later task, who has files
# open, when the task is left out, and what it shows beside its lines (S-DOWN-34 to S-DOWN-36, S-DOWN-38, S-DOWN-39). The stand-ins:
# Helpers/Extra.DownCheck.ps1 and Extra.DownCheckMocks.ps1. No test reaches a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    Install-HVDownCheckStubs
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVDownCheck'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 17, task 17.1: what the tasks after it lean on' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVDownCheck
        Install-HVDownCheckMocks
        $script:W = $global:HVDownCheck
    }

    # Given a new cluster that cannot take a server: a port, its registration, its storage, a node that is paused, an image that is not the one, not
    # there or not known, or an update since it was formed; When 17.1 reads whether it can take one; Then the row reads GAPS with T-11 or T-12, and
    # nobody is asked to say it is so; So that no old server is given up before the next one can join; As measured by the line, the row
    # with the one id, and the one question of the run.
    It 'S-DOWN-34: a new cluster that cannot take a server leaves a gap: <Why>' -ForEach @(
        @{ Why = 'one free port for storage'; Id = 'T-11'; Result = 'MISSING'; Do = { $New.Ports[2].Use = @('the team Backup') }
            Want = '\Ait has no storage network, and 1 free port\(s\) with a link: storage takes two\z' }
        @{ Why = 'its ports were not read'; Id = 'T-11'; Result = 'NOT CHECKED'; Do = { $New.Fails.Ports = 'Access is denied.' }
            Want = '\Awhich of its ports are free could not be read \(Access is denied\)\z' }
        @{ Why = 'not connected with Azure'; Id = 'T-11'; Result = 'MISSING'; Do = { $New.Azure.Connection = 'Disconnected' }
            Want = '\AC-4: the system is registered and disconnected' }
        @{ Why = 'a volume is not healthy'; Id = 'T-11'; Result = 'MISSING'; Do = { $New.Storage.Volumes[1].Health = 'Warning' }
            Want = '\AC-5: the volume UserStorage_1 is warning' }
        @{ Why = 'its server is paused'; Id = 'T-11'; Result = 'MISSING'; Do = { $New.Nodes['AZN-01'].State = 'Paused' }; Want = '\AC-2: AZN-01 is paused' }
        @{ Why = 'its storage was not read'; Id = 'T-11'; Result = 'NOT CHECKED'; Do = { $New.Fails.Storage = 'Access is denied.' }; Want = '\AC-5: .+denied' }
        @{ Why = 'another image'; Id = 'T-12'; Result = 'MISSING'; Do = { $script:W.Image.Sha = 'CD' * 32 }
            Want = 'azl-ab\.iso \(SHA-256 CDCDCDCDCDCD\.\.\.\) is not the file that AZN-01 .+: step 14 noted azl-ab\.iso \(SHA-256 ABABABABABAB\.\.\.\)\z' }
        @{ Why = 'the cluster was updated'; Id = 'T-12'; Result = 'NOT CHECKED'; Do = { $New.System.Version = '12.2607.1003.9' }
            Want = '\AAZL-NEW was formed with version 12\.2606\.1003\.205 and runs 12\.2607\.1003\.9 now: no server of it was installed from an image' }
        @{ Why = 'the version at the start is not told'; Id = 'T-12'; Result = 'NOT CHECKED'; Do = { $New.System.Initial = '' }
            Want = 'runs version 12\.2606\.1003\.205, and does not say with which one it was formed' }
        @{ Why = 'no image is named'; Id = 'T-12'; Result = 'MISSING'; Do = { & $Name '' }; Want = '\Athe parameters file names no image file\z' }
        @{ Why = 'the image is gone'; Id = 'T-12'; Result = 'MISSING'; Do = { & $Name 'V:\ISO\gone.iso' }; Want = 'V:\\ISO\\gone\.iso is not there\z' }
        @{ Why = 'the image is small'; Id = 'T-12'; Result = 'MISSING'; Do = { $script:W.Image.Bytes = [long]1GB }; Want = 'is too small for an image' }) {
        $New = $script:W.Clusters['AZL-NEW']
        $Name = { param($path)
            $cluster = (Read-ChapterTwoParameters).cluster
            $cluster.installImage = $path
            Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster })
        }
        . $Do
        $run = Invoke-HVDownCheckRun
        "$($run.Exit) $($run.Row.Result)" | Should -Be '1 GAPS'
        $run.Row.Detail | Should -Be "nothing of yours needs AZL-OLD any more; 11 of 12 lines are OK; $($Result): $Id"
        (Get-HVDownCheckLine $run $Id).Found | Should -Match $Want
        $global:HVPrompts.Count | Should -Be 1
        @(Get-HVChangeCalls) | Should -BeNullOrEmpty
    }

    # Given nobody noted from which file the new cluster was installed, or the note is of a system that ran there before; When 17.1 asks and a person types the
    # name of the server; Then the file is known, with who said so, for this run and this very file; So that a cluster that was made in the
    # portal can go on, and no other file slips in behind the word; As measured by line T-12 after a wrong word, the right one, and a file that changed.
    It 'S-DOWN-34: an image that nobody noted is known by the word of a person, and only that file: <Why>' -ForEach @(
        @{ Why = 'no note'; Do = { Save-ChapterTwoParameters -Sections ([ordered]@{ install = [ordered]@{ image = [ordered]@{} } }) } }
        @{ Why = 'an old note'; Do = { Set-HVFitNotes -Images @{ '1' = 'AB' } -At '2025-03-01 11:40 UTC' } }) {
        . $Do
        $run = Invoke-HVDownCheckRun -Answers '', 'yes'
        $run.Row.Detail | Should -Match '; NOT CHECKED: T-12\z'
        (Get-HVDownCheckLine $run 'T-12').Found | Should -Match 'nobody noted from which file its servers were installed\z'
        $global:HVPrompts[1] | Should -Be '  Type the name of the server (AZN-01) to do it (anything else: not done)'
        $run = Invoke-HVDownCheckRun -Answers '', 'AZN-01'
        $run.Row.Result | Should -Be 'OK'
        (Get-HVDownCheckLine $run 'T-12').Found | Should -Match '\AV:\\ISO\\azl-ab\.iso is the file that AZN-01 was installed from: .+ said so at 20.+Z, and '
        $script:W.Image.Bytes = [long]7516192000
        @(Get-DownCheckLines -Ctx $run.Ctx)[11].Result | Should -Be 'NOT CHECKED'
    }

    # Given a run of 17.1 that ended well, and then a VM that came back, a server that does not answer, and none that does; When a later task asks for
    # the lines; Then it gets T-1 to T-12 as they are at that moment, without a question; So that the release looks at what is there and not at
    # what was there; As measured by the lines, the servers that the run keeps, and the count of questions.
    It 'S-DOWN-35: read again, the lines say what is there at that moment' {
        $run = Invoke-HVDownCheckRun
        $run.Row.Result | Should -Be 'OK'
        $script:W.Servers['AZL-N3'].Vms = @(New-HVDownCheckVm 'APP-VM-01' 1)
        $lines = @(Get-DownCheckLines -Ctx $run.Ctx)
        @($lines | ForEach-Object { $_.Id }) | Should -Be @(1..12 | ForEach-Object { "T-$_" })
        $lines[2].Found | Should -Be 'on AZL-N3: APP-VM-01 (running, and the same VM is on AZN-01 as well)'
        @($run.Down.Nodes | ForEach-Object { $_.VMs }) | Should -Be @(-1, 0, 1)
        @($run.Down.Vms | Where-Object { $_.Name -eq 'APP-VM-01' })[0].Where | Should -Be 'old'
        $script:W.Servers['AZL-N3'].On = $false
        $lines = @(Get-DownCheckLines -Ctx $run.Ctx)
        $lines[1].Result | Should -Be 'NOT CHECKED'
        $lines[1].Found | Should -Match '\AAZL-N3 was not read \(.+WinRM.+\), and no server of AZL-NEW that was read has its service tag ABC1233\z'
        @($run.Down.Nodes | ForEach-Object { $_.Read }) | Should -Be @($false, $true, $false)
        $script:W.Servers['AZL-N2'].On = $false
        $lines = @(Get-DownCheckLines -Ctx $run.Ctx)
        @($lines | Where-Object { $_.Result -ne 'OK' } | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('T-1', 'T-2', 'T-3', 'T-4', 'T-8',
            'T-9', 'T-10' | ForEach-Object { "$_ NOT CHECKED" })
        @($run.Down.Nodes | ForEach-Object { "$($_.Read) $($_.VMs) $($_.InNew)$($_.Explained)" } | Select-Object -Unique) | Should -Be @('False -1 False')
        "$($run.Down.Name) $($run.Down.Kind)" | Should -Be 'AZL-OLD '
        $global:HVPrompts.Count | Should -Be 1
    }

    # Given no run of 17.1 named the old cluster, or a part of the read breaks off; When a later task asks for the lines; Then it gets twelve lines NOT
    # CHECKED with the reason, and nothing is thrown; So that a fault never looks like an empty cluster; As measured by the lines and the servers.
    It 'S-DOWN-35: lines that cannot be read again are NOT CHECKED, all twelve' {
        $lines = @(Get-DownCheckLines -Ctx @{})
        @($lines | ForEach-Object { "$($_.Result): $($_.Found)" } | Select-Object -Unique) | Should -Be @('NOT CHECKED: task 17.1 did not name the old ' +
            'cluster in this run')
        $lines.Count | Should -Be 12
        $run = Invoke-HVDownCheckRun
        Mock Read-DownCheckHere { throw 'The disk is full.' }
        $lines = @(Get-DownCheckLines -Ctx $run.Ctx)
        @($lines | ForEach-Object { "$($_.Result): $($_.Found)" } | Select-Object -Unique) | Should -Be @('NOT CHECKED: it could not be read again: The ' +
            'disk is full')
        @($run.Down.Lines).Count | Should -Be 12
        @($run.Down.Nodes | Where-Object { $_.Read -or $_.Explained }).Count | Should -Be 0
    }

    # Given a person explained a server and gave up a VM in this run; When a later task asks for the lines; Then both still hold, and the VM counts as
    # one on the old cluster as soon as it is seen there; So that a word never outweighs what is read; As measured by the lines, Given and Vms.
    It 'S-DOWN-35: what a person said in this run holds until a read says otherwise' {
        $script:W.Clusters['AZL-OLD'].Nodes['AZL-N1'].Serial = ''
        $script:W.Servers['AZN-01'].Vms = @($script:W.Servers['AZN-01'].Vms | Where-Object { $_.Name -ne 'PAYROLL-01' })
        $run = Invoke-HVDownCheckRun -Answers '', 'AZL-N1', 'PAYROLL-01'
        $run.Row.Detail | Should -Match '1 given up by name; 12 of 12 lines are OK\z'
        @(Get-DownCheckLines -Ctx $run.Ctx | Where-Object { $_.Result -ne 'OK' }) | Should -BeNullOrEmpty
        @($run.Down.Given.Keys) | Should -Be @('PAYROLL-01')
        $script:W.Servers['AZL-N3'].Vms = @(New-HVDownCheckVm 'PAYROLL-01' 4 -State 'Off')
        $lines = @(Get-DownCheckLines -Ctx $run.Ctx)
        $lines[2].Found | Should -Be 'on AZL-N3: PAYROLL-01 (off)'
        $run.Down.Given.Count | Should -Be 0
        $global:HVPrompts.Count | Should -Be 3
    }

    # Given sessions on an old server from the other old one, by every form that Windows writes for its addresses; and then from this server, from the
    # address of the server that is in the new cluster by now, and from a foreign computer with the account of an old server; When 17.1 reads
    # them; Then the first are no reason, and each of the others is named with its address, its account and its files; So that nobody is cut off, and no
    # name passes for an old server; As measured by the row, and by the text of line T-8.
    It 'S-DOWN-36: only what the old servers have open among themselves is no reason to stop' {
        $from = { param($address, $account) @{ ClientComputerName = $address; ClientUserName = $account; NumOpens = 3 } }
        $inside = @('10.10.50.22', '[fe80::22%4]', '::ffff:10.10.50.22', '127.0.0.1', '[::1]' | ForEach-Object { & $from $_ 'CORP\AZL-N2$' })
        $three = $script:W.Servers['AZL-N3']
        $three.Sessions = $inside
        (Invoke-HVDownCheckRun).Row.Result | Should -Be 'OK'
        $three.Sessions = $inside + @((& $from '10.10.50.11' 'CORP\AZL-N1$'), (& $from '[fe80::20%9]' 'CORP\admin'), (& $from '10.10.50.77' 'CORP\AZL-N2$'))
        $file = { param($name) @{ Path = "C:\S\$name.log"; ClientComputerName = '10.10.50.77'; ClientUserName = 'CORP\AZL-N2$' } }
        $three.Files = @('d', 'a', 'c', 'b', 'a' | ForEach-Object { & $file $_ })
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-8' -Result 'MISSING' -Want ('\A10\.10\.50\.11 \(CORP\\AZL-N1\$\) has open on AZL-N3: a ' +
            'session, and no file; 10\.10\.50\.77 \(CORP\\AZL-N2\$\) has open on AZL-N3: 4 file\(s\): C:\\S\\a\.log; C:\\S\\b\.log; C:\\S\\c\.log; ' +
            'and 1 more; this server, fe80::20 \(CORP\\admin\), has open on AZL-N3: a session, and no file\z')
        $three.Sessions = @(); $three.Files = @()
        $three.Fails['Get-SmbOpenFile'] = 'Access is denied.'
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-8' -Result 'NOT CHECKED' -Want ('\Awhat is open on AZL-N3 could not be read ' +
            '\(Access is denied\)\z')
    }

    # Given servers that are released already, a list that cannot be read, a session that cannot ask, or parameters that name no new cluster; When step
    # 17 begins; Then 17.1 is left out with the reason, or fails with it, and opens no session; So that nothing is asked anew that
    # the release rests on, and nothing is built on a guess; As measured by the row, its text and the count of the sessions.
    It 'S-DOWN-38: the task reads nothing when <Why>' -ForEach @(
        @{ Why = 'a server is released already'; Result = 'SKIP'; Do = { Set-HVRelease @{ 'ABC1232' = 'cleared' } }
            Want = 'the servers are released already: OLD-N2 \(cleared\)\. The step goes on with task 17\.7' }
        @{ Why = 'the list of step 17 cannot be read'; Result = 'FAIL'; Do = { Set-Content -LiteralPath (Get-GuardFilePath -Kind 'takedown') -Value '{ no' }
            Want = 'HyperV-Node\.takedown\.json' }
        @{ Why = 'the session cannot ask'; Result = 'SKIP'; Do = { Set-HVCanAsk $false }; Want = '\Athis session cannot ask' }
        @{ Why = 'there are no parameters'; Result = 'FAIL'; Do = { [System.IO.File]::Delete((Get-ChapterTwoParametersPath)) }
            Want = 'the parameters file names no new cluster\. When it is there already, the letter C on the first page reads it' }
        @{ Why = 'the parameters cannot be read'; Result = 'FAIL'; Do = { Set-Content -LiteralPath (Get-ChapterTwoParametersPath) -Value '{ no' }
            Want = 'the parameters file .+ cannot be read .+It names the new cluster, so nothing was read' }) {
        . $Do
        $run = Invoke-HVDownCheckRun
        $run.Row.Result | Should -Be $Result
        $run.Row.Detail | Should -Match $Want
        $script:W.Calls.Count | Should -Be 0
        "$($run.Down.Name)" | Should -Be ''
    }

    # Given a volume of the new cluster that somebody made by hand beside those of the deployment, and a VM that is on this server and on the new cluster; When
    # 17.1 has read everything; Then the volume is named with its VMs and the room for a new one, and the VM with both places, and the row stays
    # OK; So that what can still be mended is mended before the release; As measured by the lines that the person sees.
    It 'S-DOWN-39: a volume that no join protects, and a VM that is there twice, are shown' {
        $new = $script:W.Clusters['AZL-NEW']
        $made = @{ Health = 'Healthy'; Kind = 'Mirror'; Copies = 2; Loss = 0; Spread = 'PhysicalDisk' }
        foreach ($volume in $new.Pool.Volumes) { $volume.Loss = 0; $volume.Spread = 'PhysicalDisk' }
        $new.Pool.Volumes += ($made + @{ Name = 'Data01'; Path = 'C:\ClusterStorage\Data01'; Used = [long]300GB })
        $new.Volumes += 'C:\ClusterStorage\Data01'
        $script:W.Servers['AZN-01'].Vms[1].Disks[0].Path = 'C:\ClusterStorage\Data01\APP-VM-02.vhdx'
        $script:W.Servers['HV-NODE-01'].Vms += (New-HVDownCheckVm 'APP-VM-01' 1 'V:\VMs' -State 'Off')
        (Invoke-HVDownCheckRun).Row.Result | Should -Be 'OK'
        $said = Get-HVDownCheckSaid
        $said | Should -Match ('A server that joins AZL-NEW later does not protect every volume: only those that the deployment made get a copy on it\. ' +
            'These stay as they are\. The pool has 1[.,]95 TB free\.')
        $said | Should -Match 'Data01 is NOT PROTECTED .+\(on it: APP-VM-02; a new volume with 2 copies takes at least 600 GB of the pool\)\.'
        $said | Should -Not -Match '(UserStorage_1|Infrastructure_1) is NOT PROTECTED'
        $said | Should -Match 'APP-VM-01 is on this server \(off\) and on AZN-01 \(running\) at once\. Never start both\.'
        $new.Fails.Pool = 'Access is denied.'
        (Invoke-HVDownCheckRun).Row.Result | Should -Be 'OK'
        Get-HVDownCheckSaid | Should -Match 'The volumes of AZL-NEW could not be read \(Access is denied\)\.'
    }
}
