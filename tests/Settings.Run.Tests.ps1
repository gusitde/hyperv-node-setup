# Settings, way 2 in a whole run: Invoke-HyperVNode -Phase 1 -ConfigFile, and the refusals before anything is done.
# A session that can ask says yes to every question. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Writes a settings file into the temp folder of the test and returns its path.
    function global:New-HVSettingsFile {
        param([string]$Name, $Values)
        $p = Join-Path $TestDrive $Name
        ($Values | ConvertTo-Json) | Set-Content $p
        return $p
    }
}
AfterAll {
    Remove-Item 'function:global:New-HVSettingsFile' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Settings: a run with -ConfigFile' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'SwitchName missing on a running host where the switch is absent: exit 1, Missing setting, no question, nothing changed' {
        $iso = New-HVIso -Dir $TestDrive
        $p = New-HVSettingsFile 'ms.json' @{ NetAdapterName = @('Port1'); IsoPath = $iso }
        $out = @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $p })
        $out[0] | Should -Be 1
        (Get-HVLineMatch '^FAIL Missing setting\(s\): SwitchName\.').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'IsoPath and NetAdapterName missing: both are named' {
        $p = New-HVSettingsFile 'ms2.json' @{ SwitchName = 'ExtSwitch' }
        $out = @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $p })
        $out[0] | Should -Be 1
        (Get-HVLineMatch '^FAIL Missing setting\(s\): NetAdapterName, IsoPath\.').Count | Should -Be 1
    }
    It 'a complete file: no setting is asked, only the go question and the steps, and the VM is built' {
        Set-HVDefaultAnswer 'yes'
        $iso = New-HVIso -Dir $TestDrive
        $values = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $iso; VMName = 'FileVM' }
        $p = New-HVSettingsFile 'full.json' $values
        $out = @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $p })
        $out[-1] | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -notmatch '^  > \[[yY]/[nN]\]$|Type yes' }).Count | Should -Be 0
        Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'FileVM' }
    }
    It 'a complete file in a session that cannot ask: exit 0 after the dry run, nothing asked, nothing changed' {
        Set-HVCanAsk $false
        $iso = New-HVIso -Dir $TestDrive
        $p = New-HVSettingsFile 'dry.json' @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $iso }
        @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $p })[-1] | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'a blank host with a complete file: installs the role and exits 10' {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $iso = New-HVIso -Dir $TestDrive
        $p = New-HVSettingsFile 'blank.json' @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $iso }
        $out = @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $p })
        $out[-1] | Should -Be 10
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
    }
    It 'a blank host with a file that lacks SwitchName, NetAdapterName and IsoPath: exit 1 before Hyper-V is installed' {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        $p = Join-Path $TestDrive 'empty.json'
        '{ }' | Set-Content $p
        $out = @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $p })
        $out[0] | Should -Be 1
        (Get-HVLineMatch '^FAIL Missing setting\(s\): SwitchName, NetAdapterName, IsoPath\.').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a settings file is never written over by the wizard: it is not a saved answers file' {
        Set-HVDefaultAnswer 'yes'
        $iso = New-HVIso -Dir $TestDrive
        $p = New-HVSettingsFile 'keep.json' @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $iso }
        $before = Get-Content -LiteralPath $p -Raw
        $null = Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $p }
        Get-Content -LiteralPath $p -Raw | Should -BeExactly $before
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
    }
}

Describe 'Settings: what a run refuses before it does anything' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'not an administrator: exit 1 before anything' {
        Mock Test-IsAdmin { $false }
        @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL Run PowerShell as Administrator').Count | Should -Be 1
    }
    It 'a client Windows (ProductType 1) is refused' {
        $global:HVWorld.ProductType = 1
        @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
        (Get-HVLineMatch '^FAIL This is not Windows Server').Count | Should -Be 1
    }
    It 'virtualization off in the BIOS is refused while Hyper-V is not yet running' {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        $script:Cim = {
            switch ($ClassName) {
                'Win32_OperatingSystem' { [pscustomobject]@{ Caption = 'WS'; BuildNumber = '20348'; ProductType = 3 } }
                'Win32_Processor' { [pscustomobject]@{ VirtualizationFirmwareEnabled = $false; SecondLevelAddressTranslationExtensions = $true } }
            }
        }
        Mock Get-CimInstance $script:Cim
        @(Invoke-HyperVNode -Bound @{})[0] | Should -Be 1
        (Get-HVLineMatch '^FAIL Virtualization is off in the BIOS').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
