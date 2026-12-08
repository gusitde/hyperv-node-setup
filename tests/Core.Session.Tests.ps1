# Core/Session.ps1 and Test-CanAsk (UI/Prompts.ps1): a PowerShell started with -NonInteractive in the console window cannot be
# asked; an editor that starts its own console that way can (the name of the host decides).

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Taken before any mock, as Console.Asking.Tests.ps1 does it.
    $script:RealCanAsk = (Get-Command -Name Test-CanAsk -CommandType Function).ScriptBlock
    $script:RealStarted = (Get-Command -Name Test-StartedNonInteractive -CommandType Function).ScriptBlock
    $script:Session = Join-Path $global:HVRoot 'HyperVNode/Core/Session.ps1'
}
AfterAll { Restore-HVEnvironment }

Describe 'Test-NonInteractiveArgument: the command line of PowerShell' {
    It 'the arguments <Text> say NonInteractive: <Says>' -ForEach @(
        @{ Text = '-NonInteractive'; Args1 = @('-NonInteractive'); Says = $true }
        @{ Text = '-noni'; Args1 = @('-noni'); Says = $true }
        @{ Text = '/NonInteractive'; Args1 = @('/NonInteractive'); Says = $true }
        @{ Text = '-NonI'; Args1 = @('-NonI'); Says = $true }
        @{ Text = '-NONINTERACTIVE'; Args1 = @('-NONINTERACTIVE'); Says = $true }
        @{ Text = '/noni'; Args1 = @('/noni'); Says = $true }
        @{ Text = '-NoProfile -NonInteractive -File x.ps1'; Args1 = @('-NoProfile', '-NonInteractive', '-File', 'x.ps1'); Says = $true }
        @{ Text = 'pwsh -noni (the program first)'; Args1 = @('C:\Program Files\PowerShell\7\pwsh.exe', '-noni'); Says = $true }
        @{ Text = '-NoProfile'; Args1 = @('-NoProfile'); Says = $false }
        @{ Text = '-NoLogo'; Args1 = @('-NoLogo'); Says = $false }
        @{ Text = '-NoExit'; Args1 = @('-NoExit'); Says = $false }
        @{ Text = '-File'; Args1 = @('-File'); Says = $false }
        @{ Text = 'x-noni'; Args1 = @('x-noni'); Says = $false }
        @{ Text = 'noni (no dash)'; Args1 = @('noni'); Says = $false }
        @{ Text = '-n (too short)'; Args1 = @('-n'); Says = $false }
        @{ Text = '-non (too short)'; Args1 = @('-non'); Says = $false }
        @{ Text = 'a file named noni.ps1'; Args1 = @('-File', 'noni.ps1'); Says = $false }
        @{ Text = 'a space before the dash'; Args1 = @(' -noni'); Says = $false }
        @{ Text = 'an empty text'; Args1 = @(''); Says = $false }
        @{ Text = 'nothing'; Args1 = @(); Says = $false }
    ) {
        Test-NonInteractiveArgument -Arguments $Args1 | Should -Be $Says
    }
    It 'no argument at all (null) is false' {
        Test-NonInteractiveArgument -Arguments $null | Should -BeFalse
    }
}

Describe 'Test-StartedNonInteractive: read from the command line of the process' {
    It 'a PowerShell started with -NonInteractive says true, one started without says false' {
        $pwsh = (Get-Process -Id $PID).Path
        $code = ". '$script:Session'; Test-StartedNonInteractive"
        @(& $pwsh -NoProfile -NonInteractive -Command $code)[-1] | Should -Be 'True'
        @(& $pwsh -NoProfile -Command $code)[-1] | Should -Be 'False'
    }
    It 'a command line that cannot be read is not NonInteractive' {
        Mock Test-NonInteractiveArgument { throw 'unreadable' }
        (& $script:RealStarted) | Should -BeFalse
    }
    It 'host <HostName>, -NonInteractive given: <Given>; says <Says>' -ForEach @(
        @{ HostName = 'ConsoleHost'; Given = $true; Says = $true }
        @{ HostName = 'ConsoleHost'; Given = $false; Says = $false }
        @{ HostName = 'Visual Studio Code Host'; Given = $true; Says = $false }
        @{ HostName = 'Windows PowerShell ISE Host'; Given = $true; Says = $false }
        @{ HostName = 'ServerRemoteHost'; Given = $true; Says = $false }
        @{ HostName = 'consolehost'; Given = $true; Says = $true }
        @{ HostName = ''; Given = $true; Says = $false }
    ) {
        $global:SecGiven = $Given
        $global:SecHostName = $HostName
        Mock Get-PowerShellHostName { $global:SecHostName }
        Mock Test-NonInteractiveArgument { $global:SecGiven }
        (& $script:RealStarted) | Should -Be $Says
    }
    It 'an editor that started its console with -NonInteractive does not read the command line at all' {
        Mock Get-PowerShellHostName { 'Visual Studio Code Host' }
        Mock Test-NonInteractiveArgument { $true }
        (& $script:RealStarted) | Should -BeFalse
        Should -Invoke Test-NonInteractiveArgument -Times 0 -Exactly
    }
    It 'Get-PowerShellHostName says the name of this host' {
        Get-PowerShellHostName | Should -Be "$($Host.Name)"
    }
}

Describe 'Test-CanAsk: nobody to ask when PowerShell was started with -NonInteractive' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'started with -NonInteractive: false, whatever else is true' {
        Mock Test-StartedNonInteractive { $true }
        Set-HVEmptyAnswers 0
        (& $script:RealCanAsk) | Should -BeFalse
    }
    It 'not started with -NonInteractive: it follows the session (interactive and fewer than 40 empty answers)' {
        Mock Test-StartedNonInteractive { $false }
        Set-HVEmptyAnswers 0
        (& $script:RealCanAsk) | Should -Be ([Environment]::UserInteractive)
        Set-HVEmptyAnswers 40
        (& $script:RealCanAsk) | Should -BeFalse
    }
    It 'in an editor whose console was started with -NonInteractive: the session can ask' {
        Mock Get-PowerShellHostName { 'Visual Studio Code Host' }
        Mock Test-NonInteractiveArgument { $true }
        Mock Test-StartedNonInteractive { & $script:RealStarted }
        Set-HVEmptyAnswers 0
        (& $script:RealCanAsk) | Should -Be ([Environment]::UserInteractive)
    }
    It 'a scheduled run with -NonInteractive and no phase runs phase 1 as a dry run: nobody is asked' {
        Mock Test-StartedNonInteractive { $true }
        Mock Test-CanAsk { & $script:RealCanAsk }
        $null = Invoke-HyperVNode -Bound @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1') }
        (Get-HVLineMatch '^INFO This session cannot ask: the first page is left out').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
