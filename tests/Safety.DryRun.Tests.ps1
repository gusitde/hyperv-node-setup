# Safety: a session that cannot ask (the dry run) changes nothing and asks nothing, and the boot, system and
# C: disks are never chosen. It prints the line "MEASURE dry runs" with the counts. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $global:HVMeasure = @{ S1dry = 0; S1tried = 0; S1refused = 0 }

    # The world and the settings of one boot-disk case. Returns what the run is given on the command line.
    function global:Set-HVBootCaseWorld {
        param([string]$Case, [string]$IsoPath)
        $W = $global:HVWorld
        $bound = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $IsoPath }
        switch ($Case) {
            'only big RAW disk is the boot disk' { $W.Disks = @((New-HVDisk -Number 0 -Boot $true -System $true -Style 'RAW')) }
            'only big RAW disk is the system disk' { $W.Disks = @((New-HVDisk -Number 0 -System $true -Style 'RAW')) }
            'only big RAW disk holds C:' { $W.Disks = @((New-HVDisk -Number 5 -Style 'RAW')); $W.LetterDisk = @{ C = 5 } }
            'DiskNumber points at the boot disk (dry run)' { $bound.DiskNumber = 0 }
            'DiskNumber points at the boot disk (session that can ask, yes to all)' { $bound.DiskNumber = 0 }
            'DiskNumber points at the disk that holds C: (dry run)' { $W.LetterDisk = @{ C = 1 }; $bound.DiskNumber = 1 }
            'DiskNumber points at the page-file disk (dry run)' { $W.PageFile = 'D:\pagefile.sys'; $W.LetterDisk = @{ C = 0; D = 1 }; $bound.DiskNumber = 1 }
            'data volume letter V: lives on the boot disk' { Add-HVEndState -W $W; $W.LetterDisk['V'] = 0; $W.BootLetters = @('V') }
        }
        return $bound
    }

    # One boot-disk case: builds the world, runs phase 1, returns @{ Exit; Changes; Asked; Failed }.
    # A case with "can ask" runs phase 1 itself with settings that are all given (no question), the others a dry run.
    function global:Invoke-HVBootCase {
        param([string]$Case, [string]$IsoPath)
        Reset-HV -Kind 'running'
        $bound = Set-HVBootCaseWorld -Case $Case -IsoPath $IsoPath
        if ($Case -match 'can ask') {
            Set-HVDefaultAnswer 'yes'
            $code = Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra $bound))
        }
        else { Set-HVCanAsk $false; $code = Get-HVExit (Invoke-HyperVNode -Bound $bound) }
        $failed = @(Get-HVLineMatch '^FAIL ').Count
        return @{ Exit = $code; Changes = @(Get-HVChangeCalls).Count; Asked = (Get-HVCallCount 'Read-Answer'); Failed = $failed }
    }
}

AfterAll {
    foreach ($f in 'Set-HVBootCaseWorld', 'Invoke-HVBootCase') { Remove-Item "function:global:$f" -ErrorAction SilentlyContinue }
    Restore-HVEnvironment
}

Describe 'Safety: the dry run and the disks that are never chosen' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Given = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = (New-HVIso -Dir $TestDrive) }
        Set-HVCanAsk $false
    }
    AfterAll {
        $m = $global:HVMeasure
        $line = "MEASURE dry runs: changing calls in dry runs = $($m['S1dry']) (target 0); "
        [Console]::WriteLine($line + "boot/C: cases refused $($m['S1refused']) of $($m['S1tried'])")
    }

    Context 'a session that cannot ask shows the dry run, changes nothing and asks nothing' {
        It 'dry run on <Kind> host: exit 0, zero changing calls, zero questions' -ForEach @(
            @{ Kind = 'blank' }
            @{ Kind = 'running' }
            @{ Kind = 'ended' }
        ) {
            Reset-HV -Kind $Kind
            Set-HVCanAsk $false
            $out = @(Invoke-HyperVNode -Bound $script:Given)
            $out.Count | Should -Be 1
            $out[0] | Should -BeOfType [int]
            $out[0] | Should -Be 0
            $changes = @(Get-HVChangeCalls)
            $global:HVMeasure['S1dry'] += $changes.Count
            $changes.Count | Should -Be 0 -Because ($changes -join ', ')
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            foreach ($c in $global:HVChangingCmdlets) { Get-HVCallCount $c | Should -Be 0 -Because $c }
        }
        It 'dry run on a blank host without the switch, ports and ISO: exit 1, they are listed as missing, nothing is asked' {
            Reset-HV -Kind 'blank'
            Set-HVCanAsk $false
            $out = @(Invoke-HyperVNode -Bound @{})
            $out[0] | Should -Be 1 -Because 'a dry run that lacks settings says so with exit 1'
            (Get-HVLineMatch '^ASK 1\.6 Switch: its name').Count | Should -Be 1
            (Get-HVLineMatch '^ASK 1\.7 ISO').Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'dry run on a blank host with a saved-answers file present still asks nothing and changes nothing' {
            Reset-HV -Kind 'blank'
            Set-HVCanAsk $false
            Set-Content -LiteralPath $global:HVAnswersPath -Value '{ "SwitchName": "X" }'
            $out = @(Invoke-HyperVNode -Bound @{})
            $out[0] | Should -Be 1 -Because 'the ports and the ISO are still missing'
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'dry run with a RAW 7 TB RAID disk, role Available: the plan names disk 1, not disk 0' {
            Reset-HV -Kind 'blank'
            Set-HVCanAsk $false
            $null = @(Invoke-HyperVNode -Bound $script:Given)
            (Get-HVLineMatch '^TODO 1\.2 Storage: ERASE disk 1 ').Count | Should -Be 1
        }
        It 'dry run with -DiskNumber 1 on a blank host is also a plan only' {
            Reset-HV -Kind 'blank'
            Set-HVCanAsk $false
            $out = @(Invoke-HyperVNode -Bound ($script:Given + @{ DiskNumber = 1 }))
            $out[0] | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
        }
        It 'CheckReady changes nothing and asks nothing' {
            Reset-HV -Kind 'ended'
            $null = @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true })
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'Prepare the test VM in a session that cannot ask: the first step is not confirmed, exit 1, nothing changed' {
            Reset-HV -Kind 'ended'
            Set-HVCanAsk $false
            $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\x.iso'; ControllerNumber = 0; ControllerLocation = 1 })
            $code = Get-HVExit (Invoke-PrepareMove -Cfg (New-HVCfg))
            $code | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            (Get-HVLineMatch '^INFO M\.1 ISO out of the VM: not done, nobody can answer\. Nothing was changed by this step\.$').Count | Should -Be 1
            (Get-HVConsoleMatch '^  M\.1 +ISO out of the VM +STOP').Count | Should -Be 1
            (Get-HVLineMatch 'by your answer').Count | Should -Be 0
        }
    }

    Context 'with a cluster name a dry run changes nothing in Active Directory, on the cluster, or on disk' {
        It 'dry run of <Name> with ClusterName: exit 0, zero changing calls, no question, no scan, no report file' -ForEach @(
            @{ Name = 'phase 1'; Extra = @{} }
            @{ Name = 'phase 2'; Extra = @{ Phase = 2 } }
        ) {
            Reset-HV -Kind 'ended'
            Set-HVCanAsk $false
            Add-HVCluster -W $global:HVWorld
            $out = @(Invoke-HyperVNode -Bound ($script:Given + @{ ClusterName = 'AZL-OLD' } + $Extra))
            $out[0] | Should -Be 0
            $changes = @(Get-HVChangeCalls)
            $global:HVMeasure['S1dry'] += $changes.Count
            $changes.Count | Should -Be 0 -Because ($changes -join ', ')
            foreach ($n in 'Add-DirectoryDelegation', 'Invoke-TicketPurge', 'Measure-TransferPath') { Get-HVCallCount $n | Should -Be 0 -Because $n }
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            @($global:HVAdCalls).Count | Should -Be 0
            foreach ($f in 'HyperV-Node.report.html', 'HyperV-Node.vms.csv', 'HyperV-Node.scan.json') {
                Test-Path -LiteralPath (Join-Path (Get-HVFolder) $f) | Should -BeFalse -Because $f
            }
        }
    }

    Context 'the boot, system and C: disks are never chosen' {
        It 'case "<Case>" is refused: exit 1, a FAIL line, no change, no question' -ForEach @(
            @{ Case = 'only big RAW disk is the boot disk' }
            @{ Case = 'only big RAW disk is the system disk' }
            @{ Case = 'only big RAW disk holds C:' }
            @{ Case = 'DiskNumber points at the boot disk (dry run)' }
            @{ Case = 'DiskNumber points at the boot disk (session that can ask, yes to all)' }
            @{ Case = 'DiskNumber points at the disk that holds C: (dry run)' }
            @{ Case = 'DiskNumber points at the page-file disk (dry run)' }
            @{ Case = 'data volume letter V: lives on the boot disk' }
        ) {
            $global:HVMeasure['S1tried']++
            $r = Invoke-HVBootCase -Case $Case -IsoPath (New-HVIso -Dir $TestDrive)
            $r.Exit | Should -Be 1
            $r.Failed | Should -BeGreaterThan 0
            $r.Changes | Should -Be 0
            $r.Asked | Should -Be 0
            $global:HVMeasure['S1refused']++
        }
    }
}
