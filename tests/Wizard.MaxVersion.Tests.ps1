# The highest VM configuration version that this host makes (Get-MaxConfigVersion): where Hyper-V runs, what the host lists; where it
# does not run yet, what the Windows build allows (a server cannot list the versions before the role is there). The version question
# asks again when the answer is above that.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The Windows build that this host reports (Win32_OperatingSystem).
    function Set-HVBuild {
        param([string]$Number)
        $global:HVBuildNumber = $Number
        Mock Get-CimInstance { [pscustomobject]@{ BuildNumber = $global:HVBuildNumber; Caption = 'Windows Server' } } `
            -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
    }
}
AfterAll {
    Remove-Item 'function:Set-HVBuild' -ErrorAction SilentlyContinue
    Remove-Variable HVBuildNumber -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Get-MaxConfigVersion where Hyper-V does not run yet: the Windows build decides' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        $script:Build = { param([string]$Number) Set-HVBuild -Number $Number }
    }

    It 'build <Build> gives <Max>' -ForEach @(
        @{ Build = '14393'; Max = '8.0' }, @{ Build = '17763'; Max = '9.0' }, @{ Build = '20348'; Max = '10.0' }
        @{ Build = '25398'; Max = '10.0' }, @{ Build = '26100'; Max = '12.0' }, @{ Build = '27000'; Max = '12.0' }
    ) {
        & $script:Build $Build
        Get-MaxConfigVersion -Running $false | Should -Be ([version]$Max)
    }
    It 'where Hyper-V runs, the versions that the host lists decide, whatever the build is' {
        & $script:Build '26100'
        Reset-HV
        Install-HVMocks
        $global:HVWorld.Versions = @('8.0', '9.0', '10.0')
        Get-MaxConfigVersion -Running $true | Should -Be ([version]'10.0')
    }
}

Describe 'The version question where Hyper-V does not run yet' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Ask = {
            param([string]$Build, [string[]]$Answers)
            Set-HVBuild -Number $Build
            $script:AskCfg = New-HVQuestionsCfg
            Set-HVAnswers $Answers
            return (Request-WizardVersion -Cfg $script:AskCfg -Running $false)
        }
    }

    It 'build 20348: an answer of 12.0 is refused with the highest version and asked again; 10.0 is taken' {
        (& $script:Ask '20348' @('12.0', '10.0')) | Should -Be 0
        (Get-HVLineMatch '^WARN This host makes VMs up to version 10\.0, not 12\.0\.$').Count | Should -Be 1
        $script:AskCfg.TargetVersion | Should -Be '10.0'
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'build 26100: an answer of 12.0 is accepted at once, with no warning' {
        (& $script:Ask '26100' @('12.0')) | Should -Be 0
        (Get-HVLineMatch '^WARN This host makes VMs up to').Count | Should -Be 0
        $script:AskCfg.TargetVersion | Should -Be '12.0'
        Get-HVCallCount 'Read-Answer' | Should -Be 1
    }
    It 'build 17763: 10.0 is above the highest version 9.0 and is asked again; 9.0 is taken' {
        (& $script:Ask '17763' @('10.0', '9.0')) | Should -Be 0
        (Get-HVLineMatch '^WARN This host makes VMs up to version 9\.0, not 10\.0\.$').Count | Should -Be 1
        $script:AskCfg.TargetVersion | Should -Be '9.0'
    }
    It 'three answers above the highest version end the question with 1' {
        (& $script:Ask '20348' @('12.0', '11.0', '12.0')) | Should -Be 1
        (Get-HVLineMatch '^WARN This host makes VMs up to version 10\.0').Count | Should -Be 3
    }
}
