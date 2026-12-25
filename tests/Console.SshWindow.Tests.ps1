# A window that came over SSH: Windows calls such a session "not interactive", because the SSH server is a service. A person can sit at it all the
# same: the server names the terminal of the session in SSH_TTY. The REAL functions are used here, only their two reads of .NET are stand-ins.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Taken before any mock, as Core.Session.Tests.ps1 does it.
    $script:RealCanAsk = (Get-Command -Name Test-CanAsk -CommandType Function).ScriptBlock
    $script:RealDialog = (Get-Command -Name Test-DesktopDialog -CommandType Function).ScriptBlock
    $script:RealDesktop = (Get-Command -Name Test-DesktopSession -CommandType Function).ScriptBlock
    $script:Before = $env:SSH_TTY
}
AfterAll { $env:SSH_TTY = $script:Before; Restore-HVEnvironment }

Describe 'A window that came over SSH' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Test-CanAsk { & $script:RealCanAsk }
        Mock Test-StartedNonInteractive { $false }
        Mock Test-DesktopSession { $false }
        Mock Test-InputRedirected { $false }
        $env:SSH_TTY = 'windows-pty'
        Set-HVEmptyAnswers 0
    }
    AfterEach { $env:SSH_TTY = $script:Before }

    # Given a server without a signed-in person, and a window that came over SSH with a terminal of its own; When the wizard is started in it;
    # Then its first page is shown and asks, and no window of Windows is tried; So that a server without a desktop can be set up from another
    # computer; As measured by the question of the first page, the missing line "cannot ask", and the answer about windows.
    It 'S-SSHASK-1: a window over SSH with a terminal is asked as at the console, and no window of Windows is opened in it' {
        Set-HVAnswers @('X')
        $null = Invoke-HyperVNode -Bound @{}
        (Get-HVLineMatch 'This session cannot ask').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -BeGreaterThan 0
        (& $script:RealCanAsk) | Should -BeTrue
        Mock Test-Path { $true }
        (& $script:RealDialog) | Should -BeFalse -Because 'a window that opens on a desktop that nobody sees would never be closed'
    }

    # Given a session below a service in which nobody sits: a scheduled task, a command that ssh runs without a terminal, a terminal whose answers
    # come from a file, PowerShell that was started with -NonInteractive, or forty questions without an answer; When the wizard would ask; Then it
    # asks nothing; So that such a run ends by itself and changes nothing; As measured by the answer of each of the five.
    It 'S-SSHASK-2: without a terminal, with a file as the keyboard, with -NonInteractive or after forty empty answers nobody is asked' {
        "$script:RealDesktop" | Should -Match '\[Environment\]::UserInteractive' -Because 'whether the session has a desktop is what .NET says of it'
        $env:SSH_TTY = $null
        (& $script:RealCanAsk) | Should -BeFalse -Because 'a scheduled task, and a command of ssh without a terminal, have no SSH_TTY'
        $env:SSH_TTY = 'windows-pty'
        Mock Test-InputRedirected { $true }
        (& $script:RealCanAsk) | Should -BeFalse -Because 'the answers come from a file'
        Mock Test-InputRedirected { $false }
        Mock Test-StartedNonInteractive { $true }
        (& $script:RealCanAsk) | Should -BeFalse -Because 'PowerShell was started with -NonInteractive'
        Mock Test-StartedNonInteractive { $false }
        (& $script:RealCanAsk) | Should -BeTrue
        Set-HVEmptyAnswers 40
        (& $script:RealCanAsk) | Should -BeFalse -Because 'nobody answered forty times'
    }
}
