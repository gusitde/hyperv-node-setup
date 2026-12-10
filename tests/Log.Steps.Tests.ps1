# The steps and their errors in the detail log (HyperVNode/Flow/Run.ps1, Log/Errors.ps1): every step that runs has a STEP begin
# and a STEP end with its result and its seconds; a step that throws gets the full error as ERROR lines, and the console keeps
# its FAIL sentence and gets one line that names the detail log. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # A command that fails as a Windows command does: an error record with its own error id, category and target, and an
    # exception that carries the one that caused it.
    function global:Mount-HVTestDisk {
        [CmdletBinding()]
        param([string]$Path)
        $inner = New-Object System.IO.FileNotFoundException ('the file {0} is not there' -f $Path)
        $outer = New-Object System.InvalidOperationException ('the disk could not be attached', $inner)
        $record = New-Object System.Management.Automation.ErrorRecord ($outer, 'DiskNotAttached', 'ResourceUnavailable', $Path)
        $PSCmdlet.ThrowTerminatingError($record)
    }
}
AfterAll {
    Close-DetailLog
    Remove-Item -Path function:global:Mount-HVTestDisk -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The detail log: steps and errors' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
    }
    AfterEach { Close-DetailLog }

    It 'S-LOG-4: a step that is OK, one that fails and one that is skipped: each has its STEP begin and its STEP end with the result and the seconds' {
        # Given: a detail log is open, and a phase has three steps: one that works, one that fails (the phase goes on), one left out
        $path = Open-HVDetailLog
        $steps = @(
            (New-FlowStep -Id '9.1' -Name 'Read the switch' -Action { })
            (New-FlowStep -Id '9.2' -Name 'Rename the port' -OnFail 'continue' -Action { throw 'the port is in use' })
            (New-FlowStep -Id '9.3' -Name 'Make the switch' -Ready { 'the switch is there already' } -Action { }))
        # When: the steps run and end
        $run = Invoke-FlowSteps -Title 'Probe' -Steps $steps -Ctx @{ Exit = $null }
        # Then: two STEP lines per step, in order, with the result and the seconds
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'FAIL', 'SKIP')
        $step = @(Get-HVDetailKind -Path $path -Kind 'STEP')
        $step.Count | Should -Be 6
        $step[0] | Should -BeExactly 'begin 9.1 Read the switch'
        $step[1] | Should -Match '^end   9\.1 Read the switch: OK in \d+\.\d s$'
        $step[2] | Should -BeExactly 'begin 9.2 Rename the port'
        $step[3] | Should -Match '^end   9\.2 Rename the port: FAIL in \d+\.\d s \(the port is in use\)$'
        $step[4] | Should -BeExactly 'begin 9.3 Make the switch'
        $step[5] | Should -Match '^end   9\.3 Make the switch: SKIP in \d+\.\d s \(the switch is there already\)$'
    }

    It 'S-LOG-5: a step throws an error with an inner one: ERROR holds every part of it; the console keeps its FAIL line and names the file' {
        # Given: a detail log is open, and the action of a step calls a command that fails with an inner exception
        $path = Open-HVDetailLog
        $step = New-FlowStep -Id '9.4' -Name 'Attach the disk' -Action { Mount-HVTestDisk -Path 'D:\VMs\VM01.vhdx' }
        # When: the step runs and its FAIL line is written
        $run = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx @{ Exit = $null }
        # Then: the console has the FAIL sentence as before, and one line that names the detail log
        $run.Exit | Should -Be 3
        @(Get-HVLineMatch '^FAIL ') | Should -Be @('FAIL Step 9.4 Attach the disk failed: the disk could not be attached')
        @(Get-HVLineMatch '^INFO The full error is in ') | Should -Be @("INFO The full error is in $path")
        # Then: the ERROR entry holds every element of the error
        $text = [System.IO.File]::ReadAllText($path)
        $text | Should -Match '\| ERROR  \| Step 9\.4 Attach the disk failed: the disk could not be attached\r?\n'
        $text | Should -Match '    exception 1: System\.InvalidOperationException: the disk could not be attached\r?\n'
        $text | Should -Match '    exception 2: System\.IO\.FileNotFoundException: the file D:\\VMs\\VM01\.vhdx is not there\r?\n'
        $text | Should -Match '    error id: DiskNotAttached,Mount-HVTestDisk\r?\n'
        $text | Should -Match '    category: ResourceUnavailable: \(D:\\VMs\\VM01\.vhdx:String\) \[Mount-HVTestDisk\], InvalidOperationException\r?\n'
        $text | Should -Match '    target: D:\\VMs\\VM01\.vhdx\r?\n'
        $text | Should -Match '    command: Mount-HVTestDisk\r?\n'
        $text | Should -Match '    at: \S.*Log\.Steps\.Tests\.ps1:\d+\r?\n'
        $text | Should -Match "    line: .*Mount-HVTestDisk -Path 'D:\\VMs\\VM01\.vhdx'"
        $text | Should -Match '    script stack trace:\r?\n      at \S'
        $text | Should -Match '      at Invoke-FlowStepWork, .*Run\.ps1: line \d+'
    }

    It 'S-LOG-10 (proposed by the helper): a program ends with an exit code: the ERROR lines carry every code in decimal and in hex' {
        # Given: a detail log is open, and the action of a step fails as a program does that ends with an exit code
        $path = Open-HVDetailLog
        $step = New-FlowStep -Id '9.6' -Name 'Write the boot files' -Action {
            $inner = New-Object System.ComponentModel.Win32Exception (193, 'the program is not a valid application')
            throw (New-Object System.InvalidOperationException ('the boot program ended with exit code -1058471934', $inner))
        }
        # When: the step runs and its FAIL line is written
        $null = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx @{ Exit = $null }
        # Then: one line of the ERROR entry holds both codes, each in decimal and in hex
        @(Get-HVDetailLines -Path $path | Where-Object { $_ -match '^    codes: ' }) | Should -Be @('    codes: -1058471934 (0xC0E90002), 193 (0x000000C1)')
        @(Get-HVLineMatch '^FAIL ') | Should -Be @('FAIL Step 9.6 Write the boot files failed: the boot program ended with exit code -1058471934')
    }
}
