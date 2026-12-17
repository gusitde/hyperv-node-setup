# The Storage and firewall cmdlets are called with -ErrorAction Stop, so that a refusal ends the task (exit 3) and
# not the step's later tasks. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage and firewall: a refused cmdlet stops its task' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'Initialize-Disk, New-Partition, Enable-NetFirewallRule and New-NetFirewallRule are called with -ErrorAction Stop (source check)' {
        $text = Get-HVSourceText
        $init = [regex]::Match($text, '(?s)function Initialize-DataDisk \{.*?\r?\n\}\r?\n').Value
        $init | Should -Match 'Initialize-Disk -Number \$n -PartitionStyle GPT -ErrorAction Stop'
        $init | Should -Match 'New-Partition -DiskNumber \$n -UseMaximumSize -DriveLetter \$Cfg\.DriveLetter -ErrorAction Stop'
        $fw = [regex]::Match($text, '(?s)function Add-FirewallRules \{.*?\r?\n\}\r?\n').Value
        $fw | Should -Match 'Enable-NetFirewallRule -Name \$rule\.Name -ErrorAction Stop'
        $fw | Should -Match '-Action Allow -Profile Domain, Private -ErrorAction Stop'
    }
    It 'a failing Initialize-Disk stops task 1.2: exit 3, no firewall task' {
        Mock Initialize-Disk { Add-HVCall 'Initialize-Disk'; throw 'cannot initialise' }
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 3
        Get-HVCallCount 'New-NetFirewallRule' | Should -Be 0
        (Get-HVLineMatch '^FAIL Task 1\.2 Storage failed: .*cannot initialise').Count | Should -Be 1
    }
    It 'a failing New-NetFirewallRule stops task 1.3: exit 3, no host settings' {
        Mock New-NetFirewallRule { Add-HVCall 'New-NetFirewallRule'; throw 'rule refused' }
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 3
        (Get-HVLineMatch '^FAIL Task 1\.3 Firewall failed: .*rule refused').Count | Should -Be 1
        Get-HVCallCount 'Set-VMHost' | Should -Be 0
    }
}
