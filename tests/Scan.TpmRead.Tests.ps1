# A virtual TPM that could not be read (Scan/VMFacts.ps1, Scan/VMFit.ps1, Move/Blockers.ps1, Move/ReasonSteps.ps1; S-TPMREAD-1). The key of a
# virtual TPM stays at its old server: a VM with one does not start from a copy. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A virtual TPM that could not be read' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Row = { param($Vm) $global:HVWorld.HostVMs = @($Vm); return @(Get-VMRows -Side 'host' -Label 'HV-NODE-01')[0] }
        $script:Notes = {
            param($Vm)
            $caps = @{ known = $true; cpuVendor = 'GenuineIntel'; cpuId = 'Intel64 Family 6 Model 143'; logical = 32; memoryGB = 256 }
            @(Get-VMNotes -Vm $Vm -HostCap $caps -HostSwitches @('ExtSwitch') -Node $caps | Where-Object { $_.Flag -eq 'tpm' } | ForEach-Object { $_.Text })
        }
    }

    # Given Hyper-V refuses to say whether APP-TPM01 has a virtual TPM; When the scan reads the VM; Then its row holds the reason in its last
    # column, the fit notes it, the move holds it against the VM, and the person reads what to do; and Given a VM whose TPM was read as off, and
    # one of generation 1, which cannot have one; Then nothing is said; So that no VM is shut down and copied to a place where it could not
    # start, because a question without an answer was taken for a no; As measured by the row, the note, the reasons and the advice.
    It 'S-TPMREAD-1: a TPM that nobody could read counts against the move, and one that was read as off does not' {
        Mock Get-VMSecurity { throw 'Access is denied.' }
        $row = & $script:Row (New-HVClusterVm -Name 'APP-TPM01' -Dir 'V:\x')
        "$($row.tpm)|$($row.tpmWhy)|$(@($row.PSObject.Properties.Name)[-1])" | Should -Be 'False|Access is denied|tpmWhy'
        & $script:Notes $row | Should -Be @('whether it has a virtual TPM could not be read')
        $why = @(Get-MoveDeviceBlockers -Row $row)
        $why | Should -Be @('whether it has a virtual TPM could not be read (Access is denied)')
        Get-MoveReasonSteps -Why $why | Should -Match '\Alook at the VM in Hyper-V Manager on its own server'
        $old = & $script:Row (New-HVClusterVm -Name 'APP-GEN1' -Generation 1 -Dir 'V:\x')
        "$($old.tpmWhy)" | Should -Be '' -Because 'a VM of generation 1 has no virtual TPM, and Hyper-V is not asked'

        Mock Get-VMSecurity { [pscustomobject]@{ TpmEnabled = $false } }
        $off = & $script:Row (New-HVClusterVm -Name 'APP-TPM01' -Dir 'V:\x')
        "$($off.tpm)|$($off.tpmWhy)" | Should -Be 'False|'
        @(& $script:Notes $off).Count + @(Get-MoveDeviceBlockers -Row $off).Count | Should -Be 0
    }
}
