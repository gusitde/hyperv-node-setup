# Step 13 of chapter 2, tasks 13.1 and 13.2 for real: the server and its hardware (S-SRV-1 to S-SRV-9). Task 13.1
# asks which server of the parameters is prepared and under which name it is reached today, reads it through a remote
# session, and proves by the service tag that the session reached the server that was meant. Task 13.2 reads its
# hardware and judges four lines. Both change no server. The stand-in holds the servers that a session reaches:
# Helpers/Extra.Server.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-SrvRun {
        param([string[]]$Answers, [string[]]$Ids = @('13.1', '13.2'))
        return (Invoke-HVEntryRun -Key 13 -Ids $Ids -Answers $Answers)
    }
    function script:Get-SrvFile { return ([System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json')) | ConvertFrom-Json) }
    function script:Get-SrvText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, tasks 13.1 and 13.2: the server that becomes a node is read, and proven by its service tag' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVServers
        Install-HVServerMocks
    }

    # Given the parameters name two servers, and the first is reached today under another name; When task 13.1 runs and
    # that name is typed; Then the session reads the server, its service tag is the one of the plan, the name of today
    # is kept in the parameters file, and task 13.2 reads its hardware as four OK lines; So that every later task of
    # the step acts on the server that was meant; As measured by the rows, the file, the lines and the reads.
    It 'S-SRV-1: the server is chosen, reached under its name of today and proven by its service tag; its hardware reads OK' {
        Set-HVPlanFile
        $run = Invoke-SrvRun -Answers @('1', 'old-n1')
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'old-n1 (tag ABC1231) is server 1 of the parameters; in no running cluster, no VM'
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '4 of 4 lines are OK; 256 GB, 2 processor(s), 3 of 4 port(s) up'
        (Get-SrvFile).prepare.namesToday.ABC1231 | Should -Be 'old-n1'
        (Get-SrvFile).cluster.name | Should -Be 'AZL-NEW'
        @($global:HVServerReads) | Should -Be @('facts old-n1', 'hardware old-n1')
        $text = ($global:HVConsole -join "`n")
        $text | Should -Match 'Server\s+OLD-N1 today; AZN-01 in the new cluster \(server 1\)'
        $text | Should -Match 'Port NIC1\s+Up, 25 Gbps, Example 25Gb Adapter'
        (Get-SrvText) | Should -Match 'OK H-3 a TPM 2\.0 is there and ready\.'
        @($global:HVWho.Changes).Count | Should -Be 0
    }

    # Given the name that was typed leads to another server than the plan names; When task 13.1 reads its service tag;
    # Then the task fails, says both tags, and nothing of the step goes on; So that no task ever acts on the wrong
    # server; As measured by the row, the exit code, and the hardware read that was not made.
    It 'S-SRV-2: a session that reaches a server with another service tag fails the task; nothing goes on' {
        Set-HVPlanFile
        $run = Invoke-SrvRun -Answers @('1', 'OLD-N2')
        $run.Exit | Should -Be 3
        $run.Rows[0].Result | Should -Be 'FAIL'
        $said = 'the session to OLD-N2 reached a server with the service tag ABC1232; the parameters name the service tag ABC1231 ' +
            'for AZN-01: nothing is prepared'
        $run.Rows[0].Detail | Should -Match ([regex]::Escape($said))
        @($global:HVServerReads | Where-Object { $_ -like 'hardware*' }).Count | Should -Be 0
        (Get-SrvFile).PSObject.Properties.Name | Should -Not -Contain 'prepare'
    }

    # Given the server is a node of a cluster that runs and that this wizard has not paused, or still has VMs; When
    # task 13.1 reads it; Then the step ends there with the reason, and the hardware is not read; So that a server
    # that is in use is never prepared; As measured by the row, the exit code and the reads.
    It 'S-SRV-3: a node of a running cluster that the wizard has not paused, or a server that still has VMs, ends the step' {
        Set-HVPlanFile
        $global:HVServers['OLD-N1'].Facts.Cluster = 'Running'
        $global:HVServers['OLD-N1'].Facts.Node = 'Up'
        $run = Invoke-SrvRun -Answers @('1', 'OLD-N1')
        # The check of the task stopped the step, nobody did: it is "not complete" (1), not "stopped by you" (2).
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'STOP'
        $run.Rows[0].Detail | Should -Be ('OLD-N1 is a node of a cluster that runs, and this wizard has not paused it: it is never prepared. ' +
            'Step 11 pauses and empties it first')
        @($global:HVServerReads | Where-Object { $_ -like 'hardware*' }).Count | Should -Be 0
        $global:HVServers['OLD-N1'].Facts.Cluster = 'Stopped'
        $global:HVServers['OLD-N1'].Facts.VMs = 3
        $vms = Invoke-SrvRun -Answers @('1', '')
        $vms.Rows[0].Result | Should -Be 'STOP'
        $vms.Rows[0].Detail | Should -Be 'OLD-N1 still has 3 VM(s): a server with VMs is never prepared. They are moved or removed first'
    }

    # Given a server that is a node of a running cluster, with a record that says that this wizard paused it there;
    # When task 13.1 reads it while the cluster says that it is paused, and then while the cluster says that it is
    # up again; Then the paused node is read as it is and the step goes on, and the node that is up ends the step;
    # So that the node that step 11 emptied can be prepared without leaving its cluster, which Microsoft does not
    # allow, and no node that carries workloads ever is; As measured by the rows and the table.
    It 'S-SRV-8: the node that this wizard paused is prepared as it is; the same node, up again, is not' {
        Set-HVPlanFile
        $record = @{ Cluster = 'AZL-OLD'; Node = 'OLD-N1'; RecordedAt = '2026-01-10T08:00:00Z'; PausedAt = '2026-01-10T08:05:00Z'; ResumedAt = ''
            InPlacement = $true; Vms = @(); Roles = @() }
        Save-ChapterTwoDrainRecord -Record $record
        $global:HVServers['OLD-N1'].Facts.Cluster = 'Running'
        $global:HVServers['OLD-N1'].Facts.Node = 'Paused'
        $run = Invoke-SrvRun -Answers @('1', 'OLD-N1')
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'OLD-N1 (tag ABC1231) is server 1 of the parameters; the node that this wizard paused in AZL-OLD, no VM'
        ($global:HVConsole -join "`n") | Should -Match '(?m)^Cluster\s+a node of AZL-OLD, paused; this wizard paused it on 2026-01-10T08:05:00Z\s*$'
        # a node that step 11 found paused is never called paused by this wizard
        $record.Found = $true
        Save-ChapterTwoDrainRecord -Record $record
        $global:HVConsole.Clear()
        $found = Invoke-SrvRun -Answers @('1', 'OLD-N1')
        $found.Rows[0].Detail | Should -Be 'OLD-N1 (tag ABC1231) is server 1 of the parameters; the node that step 11 found paused in AZL-OLD, no VM'
        ($global:HVConsole -join "`n") | Should -Match 'a node of AZL-OLD, paused; step 11 found it paused on 2026-01-10T08:05:00Z, not by this wizard'
        $global:HVServers['OLD-N1'].Facts.Node = 'Up'
        $up = Invoke-SrvRun -Answers @('1', '')
        $up.Rows[0].Result | Should -Be 'STOP'
        $up.Rows[0].Detail | Should -Be 'OLD-N1 is a node of AZL-OLD and is up there, not paused: it is never prepared. Step 11 pauses and empties it first'
    }

    # Given a server that cannot be reached, or a name that is no computer name; When task 13.1 runs; Then a name that
    # cannot be used is said and asked again, and a server that does not answer fails the task with one plain
    # sentence; So that the person knows what to set right; As measured by the lines and the row.
    It 'S-SRV-4: a name that is no computer name is asked again; a server that cannot be reached fails with what to do' {
        Set-HVPlanFile
        $run = Invoke-SrvRun -Answers @('2', '10.10.50.12', 'OLD-N2') -Ids '13.1'
        $run.Rows[0].Result | Should -Be 'OK'
        @(Get-HVLineMatch "^WARN '10\.10\.50\.12' cannot be used: a computer name like AZL-N1 or azl-n1\.corp\.example, not an address\.").Count | Should -Be 1
        $gone = Invoke-SrvRun -Answers @('2', 'OLD-N9') -Ids '13.1'
        $gone.Rows[0].Result | Should -Be 'FAIL'
        $gone.Rows[0].Detail | Should -Match 'OLD-N9 could not be read through a remote session \(Connecting to remote server OLD-N9 failed'
        $gone.Rows[0].Detail | Should -Match 'It must answer by that name, and your account must be an administrator of it'
    }

    # Given a second run of the step for the same server, and a plan with one server only; When task 13.1 asks; Then
    # the name of the first run is shown in [ ] and Enter keeps it, and with one server none is chosen: it is told;
    # So that nothing is asked twice; As measured by the prompts and the lines.
    It 'S-SRV-5: the name of today is asked once: a second run shows it in [ ]; with one server in the plan none is chosen' {
        Set-HVPlanFile
        $null = Invoke-SrvRun -Answers @('1', 'OLD-N1') -Ids '13.1'
        $global:HVPrompts.Clear()
        $again = Invoke-SrvRun -Answers @('1', '') -Ids '13.1'
        $again.Rows[0].Result | Should -Be 'OK'
        @($global:HVPrompts | ForEach-Object { "$_".Trim() }) | Should -Contain 'The name of this server today, like AZL-NODE01 [OLD-N1]'
        $second = Invoke-SrvRun -Answers @('2', 'OLD-N2') -Ids '13.1'
        $second.Rows[0].Result | Should -Be 'OK'
        "$((Get-SrvFile).prepare.namesToday.ABC1231)|$((Get-SrvFile).prepare.namesToday.ABC1232)" | Should -Be 'OLD-N1|OLD-N2'
        Reset-HVGive
        Set-HVPlanFile -Servers 1
        $global:HVLines.Clear()
        $one = Invoke-SrvRun -Answers @('OLD-N1') -Ids '13.1'
        $one.Rows[0].Result | Should -Be 'OK'
        @($global:HVLines | Where-Object { $_ -eq 'INFO The parameters name one server: AZN-01, service tag ABC1231.' }).Count | Should -Be 1
    }

    # Given a server without UEFI, with Secure Boot off, a TPM that is not ready, or virtualization off; When task 13.2
    # reads it; Then each such line reads MISSING with what sets it right, the row reads GAPS and the step goes on;
    # a server on which the hypervisor runs counts as virtualization on; So that what is cheap to fix today is found
    # today; As measured by the lines and the row.
    It 'S-SRV-6: no UEFI, Secure Boot off, a TPM that is not ready or virtualization off is MISSING; the row reads GAPS' {
        Set-HVPlanFile
        $h = $global:HVServers['OLD-N1'].Hardware
        $h.SecureBoot = 'off'; $h.TpmReady = $false; $h.Hypervisor = $false
        $run = Invoke-SrvRun -Answers @('1', 'OLD-N1')
        $run.Exit | Should -Be 1
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '1 of 4 lines are OK; MISSING: H-2, H-3, H-4; 256 GB, 2 processor(s), 3 of 4 port(s) up'
        $text = Get-SrvText
        $text | Should -Match 'FAIL H-2 MISSING: Secure Boot is not on\. Turn Secure Boot on in the BIOS of the server\.'
        $text | Should -Match 'FAIL H-3 MISSING: the TPM reads present: True, ready: False, version: 2\.0\. Turn the TPM 2\.0 on in the BIOS of the server\.'
        $text | Should -Match 'FAIL H-4 MISSING: virtualization is off in the firmware\.'
        $h.SecureBoot = 'no UEFI'; $h.VirtualizationInFirmware = $true
        $global:HVLines.Clear()
        $bios = Invoke-SrvRun -Answers @('1', '')
        $bios.Rows[1].Detail | Should -Be '1 of 4 lines are OK; MISSING: H-1, H-2, H-3; 256 GB, 2 processor(s), 3 of 4 port(s) up'
        (Get-SrvText) | Should -Match 'FAIL H-1 MISSING: the firmware is not UEFI\. Set the boot mode to UEFI in the BIOS of the server\.'
    }

    # Given the parameters name no server yet, a session that cannot ask, or task 13.1 that did not run; When a task of
    # the step comes up; Then it is left out with the reason; and task 13.1 is said to write one file; So that nobody
    # takes a task that did not read for one that did; As measured by the rows and the list of the tasks.
    It 'S-SRV-7: without the servers of the plan, without a person, or without task 13.1 a task is left out; task 13.1 is said to write one file' {
        Set-HVGiveFile
        $none = Invoke-SrvRun -Answers @()
        $none.Rows[0].Result | Should -Be 'SKIP'
        $none.Rows[0].Detail | Should -Be 'task 9.2 has not named the servers of the new cluster yet: one of them is what this step prepares'
        $none.Rows[1].Detail | Should -Be 'task 13.1 has not named the server in this run: it says which server is read here'
        Set-HVPlanFile
        Set-HVCanAsk $false
        $mute = Invoke-SrvRun -Answers @() -Ids '13.1'
        $mute.Rows[0].Detail | Should -Be 'this session cannot ask: the questions of this task are asked at the console of the server'
        $global:HVLines.Clear()
        $null = Invoke-ChapterTwoEntry -Key 13
        $writes = 'INFO 13.1 Server (real in this version): it writes one file, and changes nothing else'
        @($global:HVLines | Where-Object { $_ -eq $writes }).Count | Should -Be 1
        @($global:HVServerReads).Count | Should -Be 0
    }
}

Describe 'Step 13: the read of a server counts its VMs in any language of Windows' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given a server whose Hyper-V lists its own entry and one VM, with captions in another language; When the read of
    # task 13.1 runs (here on this computer, with stand-ins for what it reads; it only reads); Then it counts one VM, by
    # the name of the entry that is a GUID; So that a Windows in another language does not hide its VMs; As measured
    # by what the read returns.
    It 'S-SRV-9: the read counts the VMs of a server by the GUID in their names, not by a caption' {
        Mock Invoke-ChapterTwoOnServer { & $Script @Arguments }
        Mock Get-Service { $null }
        $one = @{ Name = 'OLD-N1'; Domain = 'example.test'; Manufacturer = 'Dell Inc.'; Model = 'PowerEdge'; Caption = 'Windows Server' }
        Mock Get-CimInstance { [pscustomobject]($one + @{ Version = '10.0.17763'; SerialNumber = 'ABC1231' }) }
        Mock Get-CimInstance -ParameterFilter { "$ClassName" -eq 'Msvm_ComputerSystem' } {
            [pscustomobject]@{ Name = 'OLD-N1'; Caption = 'Hostcomputersystem' }
            [pscustomobject]@{ Name = '1B4E28BA-2FA1-11D2-883F-0016D3CCA427'; Caption = 'Virtueller Computer' }
        }
        $facts = Get-ChapterTwoServerFacts -Server 'OLD-N1'
        "$($facts.Name)|$($facts.Tag)|$($facts.VMs)|$($facts.Cluster)" | Should -Be 'OLD-N1|ABC1231|1|none'
    }
}
