# Phase 3 (the scan), part 4: step 3.4 Transfer test. It writes two test files, so it is a step of its own, marked
# [WRITES TEST FILES] and asked ("Measure the transfer rate?", default no). It is left out with its reason when no scanned node
# answers on TCP 445 or the session cannot ask. A test that does not work fails that step only: the scan is saved all the same.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Remove-Variable HVBrokenReason -Scope Global -ErrorAction SilentlyContinue; Restore-HVEnvironment }

Describe 'Phase 3: the transfer test' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        $script:Scan = { Clear-HVRun; return (Get-HVExit (Invoke-PhaseScan -Cfg $script:Cfg)) }
        $script:Saved = { return (Get-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') -Raw | ConvertFrom-Json) }
        $script:Question = 'Measure the transfer rate\?'
    }

    Context 'the answer y' {
        It 'exactly one transfer test, against the first scanned node that answers on TCP 445, with the link speed of the path' {
            $global:HVWorld.Ports['azl-n1.corp.example:445'] = $false
            Set-HVAnswers @('y')
            & $script:Scan | Should -Be 0
            Should -Invoke Measure-TransferPath -Times 1 -Exactly -ParameterFilter {
                $NodeName -eq 'AZL-N2' -and $NodeFqdn -eq 'azl-n2.corp.example' -and $LinkGbps -eq 25 -and $Cfg.DriveLetter -eq 'V'
            }
            $global:HVAnswers.Count | Should -Be 0; Get-HVCallCount 'Read-Answer' | Should -Be 1
        }
        It 'the head says it writes test files, what is written and where, why, and the command' {
            Set-HVAnswers @('y')
            $null = & $script:Scan
            (Get-HVConsoleMatch '^  STEP 4/5  3\.4  Transfer test  \[WRITES TEST FILES\]$').Count | Should -Be 1
            (Get-HVConsoleMatch $script:Question).Count | Should -Be 1
            (Get-HVConsoleMatch 'What: writes a 1 GB test file to V: on this host and one to the temp folder of AZL-N1 \(ADMIN\$\\Temp\),$').Count |
                Should -Be 1
            (Get-HVConsoleMatch '^            reads it back from the node and deletes both\. Nothing else on the node is touched\.$').Count | Should -Be 1
            (Get-HVConsoleMatch 'Why: +the move time in the report then rests on a measured rate, not on an assumption\.$').Count | Should -Be 1
            $cmd = 'Command: HVNode-speedtest-<8 characters>\.tmp written and read with \[System\.IO\.FileStream\], then Remove-Item$'
            (Get-HVConsoleMatch $cmd).Count | Should -Be 1
        }
        It 'the check line and the saved scan carry the measured rates, and the row is OK' {
            Set-HVAnswers @('yes')
            $null = & $script:Scan
            $line = "^OK checked: measured with AZL-N1: 880 MB/s from the node, 905 MB/s to it; this host's data volume takes 311 MB/s$"
            (Get-HVLineMatch $line).Count | Should -Be 1 -Because '310.5 is rounded up, on every PowerShell'
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +OK +\d\d:\d\d').Count | Should -Be 1
            $p = (& $script:Saved).path
            $p.measured | Should -BeTrue; $p.node | Should -Be 'AZL-N1'; $p.diskWriteMBps | Should -Be 310.5
            $p.uploadMBps | Should -Be 905.2; $p.downloadMBps | Should -Be 880.4; $p.linkGbps | Should -Be 25
            (Get-HVLineMatch '^WARN The transfer rate was not measured').Count | Should -Be 0
        }
        It 'a node that could not be scanned is not used for the test, even when it answers on TCP 445' {
            $global:HVWorld.VmRowsFail = @('azl-n1.corp.example')
            Set-HVAnswers @('y')
            $null = & $script:Scan
            Should -Invoke Measure-TransferPath -Times 1 -Exactly -ParameterFilter { $NodeName -eq 'AZL-N2' }
        }
    }

    Context 'a test that does not work' {
        BeforeEach { Install-HVBrokenTransfer -Reason 'the test file could not be written'; Set-HVAnswers @('y') }

        It 'row FAIL, the FAIL line says the phase goes on without it, exit 0, and 3.5 still runs' {
            & $script:Scan | Should -Be 0
            $line = '^FAIL Step 3\.4 Transfer test failed: the test file could not be written\. The phase goes on without it\.$'
            (Get-HVLineMatch $line).Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +FAIL +\d\d:\d\d').Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.5 +Save +OK +\d\d:\d\d').Count | Should -Be 1
            (Get-HVLineMatch '^OK Phase 3 is complete\. Nothing was changed on this host or on the cluster\.$').Count | Should -Be 1
            (Get-HVLineMatch '^WARN Phase 3 is not complete').Count | Should -Be 0
        }
        It 'the reason and the sentence "The phase goes on without it." are two sentences, whatever the reason ends with' {
            # The reason of the real test (Complete-TransferResult) ends with a closing bracket and no full stop.
            Install-HVBrokenTransfer -Reason 'the test file could not be written (ADMIN$ is closed)'
            $null = & $script:Scan
            (Get-HVLineMatch '\(ADMIN\$ is closed\)\. The phase goes on without it\.$').Count | Should -Be 1
        }
        It 'the scan is saved with the error, not measured' {
            $null = & $script:Scan
            $p = (& $script:Saved).path
            $p.measured | Should -BeFalse; $p.error | Should -Be 'the test file could not be written'
            Test-Path (Join-Path (Get-HVFolder) 'HyperV-Node.vms.csv') | Should -BeTrue
        }
        It 'the WARN that the rate was not measured comes after the results table' {
            $null = & $script:Scan
            $warn = '^  WARN  The transfer rate was not measured: the move time in the report rests on the link speed, not on a measured rate\.$'
            (Get-HVConsoleMatch $warn).Count | Should -Be 1
            $console = @($global:HVConsole)
            $table = $console.IndexOf(@($console | Where-Object { $_ -match '^  3\.5 +Save +OK' })[0])
            $console.IndexOf(@($console | Where-Object { $_ -match $warn })[0]) | Should -BeGreaterThan $table
        }
    }

    Context 'the answer n, or nobody to ask' {
        It 'n: no test, row SKIP, the line says by your answer, 3.5 runs, exit 0' {
            Set-HVAnswers @('n')
            & $script:Scan | Should -Be 0
            Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
            (Get-HVLineMatch '^INFO 3\.4 Transfer test: not done, by your answer\. Nothing was changed by this step\.$').Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +SKIP').Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.5 +Save +OK +\d\d:\d\d').Count | Should -Be 1
            (Get-HVLineMatch '^OK Phase 3 is complete').Count | Should -Be 1
        }
        It 'n: the saved scan says the rate was not measured' {
            Set-HVAnswers @('n')
            $null = & $script:Scan
            $p = (& $script:Saved).path
            $p.measured | Should -BeFalse; $p.node | Should -BeExactly ''; $p.error | Should -BeExactly ''
        }
        It 'the default answer (Enter) is no' {
            & $script:Scan | Should -Be 0
            Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +SKIP').Count | Should -Be 1
        }
        It 'a session that cannot ask: left out with its reason, nothing asked, nothing changed, row SKIP, exit 0' {
            Set-HVCanAsk $false
            & $script:Scan | Should -Be 0
            $line = '^INFO 3\.4 Transfer test: not done, this session cannot ask, and the test writes files only after a yes\. ' +
                'Nothing was changed by this step\.$'
            (Get-HVLineMatch $line).Count | Should -Be 1
            Get-HVCallCount 'Read-Answer' | Should -Be 0; Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +SKIP').Count | Should -Be 1
            (& $script:Saved).path.measured | Should -BeFalse
        }
        It 'no node answers on TCP 445: left out with its reason, no question, row SKIP, the next step runs' {
            foreach ($n in 'azl-n1', 'azl-n2', 'azl-n3') { $global:HVWorld.Ports["$n.corp.example:445"] = $false }
            Set-HVAnswers @('y')
            & $script:Scan | Should -Be 0
            $line = '^INFO 3\.4 Transfer test: not done, no scanned node answers on TCP 445 from this host\. Nothing was changed by this step\.$'
            (Get-HVLineMatch $line).Count | Should -Be 1
            Get-HVCallCount 'Read-Answer' | Should -Be 0; Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
            $global:HVAnswers.Count | Should -Be 1 -Because 'the y was never asked for'
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +SKIP').Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.5 +Save +OK').Count | Should -Be 1
        }
    }

    Context 'a test that cannot run is left out before the question' {
        It 'less than 2048 MB free on the data volume: no question, row SKIP with the reason, the scan is saved, exit 0' {
            $global:HVWorld.Volumes['V'].SizeRemaining = [int64]1GB
            Set-HVAnswers @('y')
            & $script:Scan | Should -Be 0
            $line = '^INFO 3\.4 Transfer test: not done, the data volume V: has less than 2048 MB free\. Nothing was changed by this step\.$'
            (Get-HVLineMatch $line).Count | Should -Be 1
            Get-HVCallCount 'Read-Answer' | Should -Be 0; Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +SKIP').Count | Should -Be 1
            (& $script:Saved).path.measured | Should -BeFalse
        }
        It 'less than 10 GB free on the system drive of the node: no question, the reason names the node drive' {
            $global:HVWorld.NodeFree = [int64]5GB
            & $script:Scan | Should -Be 0
            $line = '^INFO 3\.4 Transfer test: not done, the system drive of the node has less than 10 GB free: the test does not write there\.'
            (Get-HVLineMatch $line).Count | Should -Be 1
            Get-HVCallCount 'Read-Answer' | Should -Be 0
        }
        It 'a data volume that is not on the Windows drive is not blocked: the question is asked' {
            & $script:Scan | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 1
            (Get-HVLineMatch 'not done, the data volume').Count | Should -Be 0
        }
    }

    Context 'a test file that may still be there' {
        BeforeEach {
            $global:HVWorld.Transfer = [ordered]@{ measured = $true; node = 'AZL-N1'; sizeMB = 1024; diskWriteMBps = 310.5; uploadMBps = 905.2
                downloadMBps = 880.4; error = ''; direct = $true; capped = $false; left = @('V:\HVNode-speedtest-aaaa1111.tmp') }
            Set-HVAnswers @('y')
            $script:Still = 'A file of the transfer test is still there: V:\\HVNode-speedtest-aaaa1111\.tmp\. Delete it by hand\. Nothing else was changed\.$'
        }

        It 'a complete phase says so in the OK line, in place of "Nothing was changed", exit 0' {
            & $script:Scan | Should -Be 0
            (Get-HVLineMatch "^OK Phase 3 is complete\. $script:Still").Count | Should -Be 1
            (Get-HVLineMatch 'Nothing was changed on this host or on the cluster').Count | Should -Be 0
        }
        It 'a phase that is not complete says so in the WARN line, exit 1' {
            $global:HVWorld.VmRowsFail = @('azl-n2.corp.example')
            & $script:Scan | Should -Be 1
            (Get-HVLineMatch "^WARN Phase 3 is not complete: .* What was read is saved\. $script:Still").Count | Should -Be 1
            (Get-HVLineMatch 'Nothing was changed on this host or on the cluster').Count | Should -Be 0
        }
        It 'left is no part of the saved scan: the path has no key left' {
            $null = & $script:Scan
            @((& $script:Saved).path.PSObject.Properties.Name) | Should -Not -Contain 'left'
            (& $script:Saved).path.measured | Should -BeTrue
        }
        It 'a failed test that left no file: the WARN about the rate, and the plain closing line' {
            Install-HVBrokenTransfer -Reason 'the test file could not be written.'
            & $script:Scan | Should -Be 0
            (Get-HVLineMatch '^WARN The transfer rate was not measured').Count | Should -Be 1
            (Get-HVLineMatch '^OK Phase 3 is complete\. Nothing was changed on this host or on the cluster\.$').Count | Should -Be 1
        }
        It 'two files are listed with a semicolon' {
            $global:HVWorld.Transfer.left = @('V:\a.tmp', '\\azl-n1.corp.example\ADMIN$\Temp\b.tmp')
            $null = & $script:Scan
            (Get-HVLineMatch 'still there: V:\\a\.tmp; .*b\.tmp\. Delete it by hand').Count | Should -Be 1
        }
    }

    Context 'the two closing lines are never printed together' {
        It 'a cluster that is only partly read: the not-complete WARN alone, exit 1' {
            $global:HVWorld.VmRowsFail = @('azl-n2.corp.example')
            & $script:Scan | Should -Be 1
            (Get-HVLineMatch '^WARN Phase 3 is not complete').Count | Should -Be 1
            (Get-HVLineMatch '^OK Phase 3 is complete').Count | Should -Be 0
        }
        It 'a whole cluster: the OK line alone, exit 0' {
            & $script:Scan | Should -Be 0
            (Get-HVLineMatch '^OK Phase 3 is complete').Count | Should -Be 1
            (Get-HVLineMatch '^WARN Phase 3 is not complete').Count | Should -Be 0
        }
    }
}
