# The detail log of a run (HyperVNode/Log): stand-ins for the Windows reads it makes, and helpers to open a detail log in the
# folder of a test and to read it back. ASCII only.

# Stand-ins with the parameter names the product uses, so that no test reads the event logs or the services of the machine
# it runs on (unless it mocks them), on Windows as anywhere else.
function global:Get-WinEvent {
    [CmdletBinding()]
    param([string[]]$ListLog, [hashtable[]]$FilterHashtable, [long]$MaxEvents, [string[]]$LogName)
}
function global:Get-Service { [CmdletBinding()] param([string[]]$Name) }

# Opens a detail log in the folder of the test, as the start of a run does after its transcript. Returns the path of the detail log.
function global:Open-HVDetailLog {
    param([string]$Stamp = '20260131-101500')
    Open-DetailLog -LogPath (& $global:RealJoinPath -Path (Get-HVFolder) -ChildPath "HyperV-Node_$Stamp.log")
    return (Get-DetailLogPath)
}

# The lines of a detail log as they are on the disk (none when there is no file).
function global:Get-HVDetailLines {
    param([string]$Path)
    if (-not [System.IO.File]::Exists($Path)) { return @() }
    return @([System.IO.File]::ReadAllLines($Path))
}

# The entries of a kind: the text after the head "<time> | +<since> | KIND   | ".
function global:Get-HVDetailKind {
    param([string]$Path, [string]$Kind)
    $head = '^\S+ \| \+\S+ \| ' + [regex]::Escape($Kind.PadRight(6)) + ' \| '
    return @(Get-HVDetailLines -Path $Path | Where-Object { $_ -match $head } | ForEach-Object { $_ -replace $head, '' })
}

# The entries of a detail log in their order, each as "<KIND> <text>" (the first line of its text).
function global:Get-HVDetailEntries {
    param([string]$Path)
    $head = '^\S+ \| \+\S+ \| '
    $lines = @(Get-HVDetailLines -Path $Path | Where-Object { $_ -match $head })
    return @($lines | ForEach-Object { $part = $_ -split ' \| ', 4; "$($part[2].Trim()) $($part[3])" })
}

# A stand-in for one Windows event as Get-WinEvent returns it.
function global:New-HVEvent {
    param([string]$Provider = 'Service Control Manager', [int]$Id = 7031, [int]$Level = 2, [string]$LevelName = 'Error',
        [string]$Message = 'The service stopped.', [DateTime]$Time = [DateTime]::Now)
    return [pscustomobject]@{ TimeCreated = $Time; ProviderName = $Provider; Id = $Id; Level = $Level; LevelDisplayName = $LevelName
        MachineName = 'HV-NODE-01.corp.example'; Message = $Message }
}
