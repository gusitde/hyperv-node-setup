# Write-NextSteps: what phase 1 says comes next. The NEXT section has three lines that point to the VM, to the preparation for the move
# on the first page and to the phases 2 to 4, and the line that names phase 5 for the move. No command line switch is named.
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: what comes next' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
    }

    It 'three lines: start the VM, prepare it on the first page, then phases 2 to 4; no switch is named' {
        Write-NextSteps ([pscustomobject]@{ VMName = 'VM01'; Source = 'questions' })
        (Get-HVLineMatch '^INFO 1\. Start the VM and install its operating system:  Start-VM VM01; vmconnect\.exe localhost VM01$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO 2\. Then choose "Prepare the test VM for a move" on the first page: the ISO leaves the VM\.$').Count | Should -Be 1
        $three = '^INFO 3\. Phase 2 links this host with the Azure Local cluster, phase 3 scans both sides, '
        (Get-HVLineMatch ($three + 'phase 4 writes the sizing report\.$')).Count | Should -Be 1
        (Get-HVLineMatch '^INFO Phase 5 moves VMs between the cluster and this server; its number is typed on the first page\.$').Count | Should -Be 1
        (Get-HVConsoleMatch 'not done by this wizard').Count | Should -Be 0
        (Get-HVConsoleMatch '-Apply|-PrepareMove|-Report|-SpeedTest|-ClusterName').Count | Should -Be 0
    }
    It 'the lines are under the NEXT section' {
        Write-NextSteps (New-HVCfg -Extra @{ VMName = 'VM01' })
        Should -Invoke Write-Section -Times 1 -ParameterFilter { $Title -eq 'NEXT' }
    }
    It 'the lines are the same when the settings came from a file: no -ConfigFile is added' {
        Write-NextSteps ([pscustomobject]@{ VMName = 'VM01'; Source = 'file C:\cfg\n.json' })
        (Get-HVLineMatch '^INFO [23]\. ').Count | Should -Be 2
        (Get-HVConsoleMatch 'ConfigFile').Count | Should -Be 0
    }
    It 'the VM to start is the one that the settings name' {
        Write-NextSteps (New-HVCfg -Extra @{ VMName = 'VM-TEST' })
        (Get-HVLineMatch '^INFO 1\. Start the VM and install its operating system:  Start-VM VM-TEST; vmconnect\.exe localhost VM-TEST$').Count |
            Should -Be 1
    }
}
