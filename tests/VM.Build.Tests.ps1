# The test VM: a VM that fails half way is taken away again (Undo-NodeVM), and the step says what is left.
# A session that can ask says yes to every question. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'VM build rollback (Undo-NodeVM)' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
        $script:Fail = '^FAIL Step 1\.8 Test VM failed: building the VM failed'
    }

    It 'the settings fail: the VM and its VHD are removed, exit 3, the message says everything was removed' {
        Mock Set-VMFirmware { Add-HVCall 'Set-VMFirmware'; throw 'firmware refused' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        Should -Invoke Remove-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'VM01' -and $Force }
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { "$LiteralPath" -like '*VM01.vhdx' }
        $global:HVWorld.VM | Should -BeNullOrEmpty
        (Get-HVLineMatch ($script:Fail + ' \(firmware refused\)\. The half-made VM and its disk were removed')).Count | Should -Be 1
    }
    It 'New-VM itself fails after it made the VM: the VM is removed too' {
        Mock New-VM {
            Add-HVCall 'New-VM'
            $global:HVWorld.VM = [pscustomobject]@{ Name = 'VM01'; Version = '10.0'; State = 'Off' }
            $global:HVWorld.VhdExists = $true
            throw 'new-vm broke'
        }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        Get-HVCallCount 'Remove-VM' | Should -Be 1
        Get-HVCallCount 'Remove-Item' | Should -Be 1
        (Get-HVLineMatch ($script:Fail + ' \(new-vm broke\)')).Count | Should -Be 1
    }
    It 'New-VM fails before anything exists: nothing is removed' {
        Mock New-VM { Add-HVCall 'New-VM'; throw 'no memory' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        Get-HVCallCount 'Remove-VM' | Should -Be 0
        Get-HVCallCount 'Remove-Item' | Should -Be 0
    }
    It 'a VHD that cannot be removed: 5 tries with sleeps of 2 s, and the message names what is left' {
        Mock Set-VMFirmware { Add-HVCall 'Set-VMFirmware'; throw 'firmware refused' }
        $global:HVWorld.VhdStuck = $true
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        Get-HVCallCount 'Remove-Item' | Should -Be 5
        Get-HVCallCount 'Start-Sleep:2' | Should -Be 5
        (Get-HVLineMatch 'Still there, remove by hand.*VM01\.vhdx').Count | Should -Be 1
    }
    It 'a VM that cannot be removed is named as left' {
        Mock Set-VMFirmware { Add-HVCall 'Set-VMFirmware'; throw 'firmware refused' }
        Mock Remove-VM { Add-HVCall 'Remove-VM' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        (Get-HVLineMatch 'Still there.*the VM VM01').Count | Should -Be 1
    }
}
