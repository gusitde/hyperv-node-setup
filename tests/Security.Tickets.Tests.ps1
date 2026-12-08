# Security (C8 of 2.0.1): Invoke-TicketPurge runs klist.exe by its full path under $env:SystemRoot\System32, not the program of that name
# that the search path finds first. The real function runs against stand-in programs (shell scripts named klist.exe) in temp folders: the one in
# the System32 of the stand-in root must run, a decoy on the path and one in the current folder must not. Not run on Windows. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:New-SecProgram {
        param([string]$Folder, [string]$Marker, [int]$Code = 0)
        $null = [System.IO.Directory]::CreateDirectory($Folder)
        $path = Join-Path $Folder 'klist.exe'
        [System.IO.File]::WriteAllText($path, "#!/bin/sh`necho `"`$*`" > '$Marker'`nexit $Code`n")
        & chmod +x $path
        return $path
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Invoke-TicketPurge calls klist.exe by its full path' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Invoke-TicketPurge'
        $script:Root = Join-Path ([System.IO.Path]::GetTempPath()) ('hvklist-' + [guid]::NewGuid().ToString('N'))
        $script:Own = Join-Path $script:Root 'Windows/System32/own.txt'
        $script:Decoy = Join-Path $script:Root 'decoy.txt'
        $script:SavedRoot = $env:SystemRoot; $script:SavedPath = $env:PATH; $script:Here = (Get-Location).Path
        $env:SystemRoot = Join-Path $script:Root 'Windows'
        $null = New-SecProgram -Folder (Join-Path $script:Root 'Windows/System32') -Marker $script:Own
        $null = New-SecProgram -Folder (Join-Path $script:Root 'onpath') -Marker $script:Decoy
        $null = New-SecProgram -Folder (Join-Path $script:Root 'here') -Marker $script:Decoy
        $env:PATH = (Join-Path $script:Root 'onpath') + [System.IO.Path]::PathSeparator + $env:PATH
        Set-Location -LiteralPath (Join-Path $script:Root 'here')
    }
    AfterEach {
        Set-Location -LiteralPath $script:Here
        $env:SystemRoot = $script:SavedRoot; $env:PATH = $script:SavedPath
        if ([System.IO.Directory]::Exists($script:Root)) { [System.IO.Directory]::Delete($script:Root, $true) }
    }
    AfterAll { Remove-Item 'function:global:Invoke-TicketPurgeReal' -ErrorAction SilentlyContinue }

    It 'runs the program of System32 with the arguments of the purge, and not the decoys on the path or in the current folder' {
        if ($IsWindows) { Set-ItResult -Skipped -Because 'the stand-in programs are shell scripts'; return }
        Invoke-TicketPurgeReal | Should -BeTrue
        Test-Path -LiteralPath $script:Own | Should -BeTrue
        (Get-Content -LiteralPath $script:Own -Raw).Trim() | Should -Be '-li 0x3e7 purge'
        Test-Path -LiteralPath $script:Decoy | Should -BeFalse -Because 'a program of that name elsewhere must not run'
    }
    It 'gives false when the program of System32 fails, and still runs no decoy' {
        if ($IsWindows) { Set-ItResult -Skipped -Because 'the stand-in programs are shell scripts'; return }
        $null = New-SecProgram -Folder (Join-Path $script:Root 'Windows/System32') -Marker $script:Own -Code 1
        Invoke-TicketPurgeReal | Should -BeFalse
        Test-Path -LiteralPath $script:Decoy | Should -BeFalse
    }
    It 'gives false, and runs no decoy, when System32 holds no klist.exe' {
        if ($IsWindows) { Set-ItResult -Skipped -Because 'the stand-in programs are shell scripts'; return }
        Remove-Item -LiteralPath (Join-Path $script:Root 'Windows/System32/klist.exe')
        Invoke-TicketPurgeReal | Should -BeFalse
        Test-Path -LiteralPath $script:Decoy | Should -BeFalse
    }
}
