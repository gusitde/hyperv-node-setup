# Prepare the test VM for a move, step M.2 "Boot from the disk": it is needed only when the VM is off and its first boot device is not its
# disk already. It is offered when the first boot device is the DVD drive, and when the boot order cannot be read.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Prepare the test VM: when step M.2 is offered' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
        $script:Row = { param($Id) @(Get-HVConsoleMatch "^  $([regex]::Escape($Id)) +\S.* +(OK|DONE|SKIP|STOP|FAIL|LEFT) ")[0] }
    }

    It 'the first boot device is the DVD drive: M.2 is offered, asked and done' {
        $global:HVWorld.BootFirst = $global:HVWorld.Dvds[0]
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        (Get-HVConsoleMatch '^  STEP \d/\d  M\.2  Boot from the disk').Count | Should -Be 1
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 1
        (& $script:Row 'M.2') | Should -Match ' OK '
    }
    It 'the first boot device is the disk already: M.2 is not offered, not asked, and the row says DONE' {
        $global:HVWorld.BootFirst = $global:HVWorld.HardDisks[0]
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        (Get-HVConsoleMatch '^  STEP \d/\d  M\.2 ').Count | Should -Be 0
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 0
        (& $script:Row 'M.2') | Should -Match ' DONE '
        (Get-HVConsoleMatch '^  STEP \d/\d  M\.3  Verify').Count | Should -Be 1
    }
    It 'the first boot device is the disk and an ISO is in the drive: only M.1 is asked' {
        $global:HVWorld.BootFirst = $global:HVWorld.HardDisks[0]
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\WS2022.iso'; ControllerNumber = 0; ControllerLocation = 1 })
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 0
    }
    It 'an empty boot order is unknown: M.2 is offered all the same' {
        Mock Get-VMFirmware { Add-HVCall 'Get-VMFirmware'; [pscustomobject]@{ BootOrder = @() } }
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        (Get-HVConsoleMatch '^  STEP \d/\d  M\.2  Boot from the disk').Count | Should -Be 1
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 1
        (Get-HVLineMatch '^OK checked: the boot order was set; it could not be read back here').Count | Should -Be 1
    }
    It 'the Windows Boot Manager entry (type File, path \HD(...)) is the disk: M.2 is not asked, row DONE, no Set-VMFirmware' {
        $global:HVWorld.BootEntry = [pscustomobject]@{ BootType = 'File'; Description = 'Windows Boot Manager'
            FirmwarePath = '\HD(1,GPT,0A1B2C3D)\EFI\Microsoft\Boot\bootmgfw.efi'; Device = $null }
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        (Get-HVConsoleMatch '^  STEP \d/\d  M\.2 ').Count | Should -Be 0
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 0
        (& $script:Row 'M.2') | Should -Match ' DONE '
    }
    It 'a File entry whose path does not start with \HD( is unknown: M.2 is offered' {
        $global:HVWorld.BootEntry = [pscustomobject]@{ BootType = 'File'; Description = 'Other'; FirmwarePath = '\PciRoot(0x0)\x.efi'; Device = $null }
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        (Get-HVConsoleMatch '^  STEP \d/\d  M\.2  Boot from the disk').Count | Should -Be 1
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 1
    }
    It 'setting the boot device clears a whole entry: the world then shows the device' {
        $global:HVWorld.BootEntry = [pscustomobject]@{ BootType = 'File'; Description = 'Other'; FirmwarePath = '\x'; Device = $null }
        Set-VMFirmware -VMName 'VM01' -FirstBootDevice $global:HVWorld.HardDisks[0]
        $global:HVWorld.BootEntry | Should -BeNullOrEmpty
        (Get-VMFirmware -VMName 'VM01').BootOrder[0].Device.Path | Should -Be $global:HVWorld.HardDisks[0].Path
    }
    It 'a VM that is running keeps its boot order whatever the first device is' {
        $global:HVWorld.BootFirst = $global:HVWorld.Dvds[0]
        $global:HVWorld.VM.State = 'Running'
        $null = Invoke-PrepareMove -Cfg $script:Cfg
        (Get-HVConsoleMatch '^  STEP \d/\d  M\.2 ').Count | Should -Be 0
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 0
    }
}
