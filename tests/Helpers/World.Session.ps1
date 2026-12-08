# The session of a test: Reset-HV starts it clean; the answers, the keys and the files of one run. ASCII only.

# One folder for what a run writes (answers, notes of the phases, port map, scan, report): next to the
# answers file. Reset-HV deletes the folder of the test before and makes a new one.
function global:Get-HVFolder { return (Split-Path -Parent $global:HVAnswersPath) }

function global:Remove-HVFolder {
    if ($global:HVTempFolder -and (Test-Path -LiteralPath $global:HVTempFolder)) { [System.IO.Directory]::Delete($global:HVTempFolder, $true) }
    $global:HVTempFolder = ''
}

# New files for this test: the answers, the notes of the phases and the port map, all in one new temp folder.
function global:New-HVFolder {
    Remove-HVFolder
    $global:HVTempFolder = Join-Path ([System.IO.Path]::GetTempPath()) ('hvtest-' + [guid]::NewGuid().ToString('N'))
    $null = [System.IO.Directory]::CreateDirectory($global:HVTempFolder)
    $global:HVAnswersPath = Join-Path $global:HVTempFolder 'HyperV-Node.answers.json'
    $global:HVPhaseStatePath = Join-Path $global:HVTempFolder 'HyperV-Node.phases.json'
    $global:HVMapPath = Join-Path $global:HVTempFolder 'HyperV-Node.portmap.json'
}

# The log, the answers and the switches of a test. Defaults: nobody has typed anything, a session
# that can ask, a host named HV-NODE-01, the counter of empty answers at 0.
function global:Reset-HV {
    param([string]$Kind = 'running')
    $global:HVAdCalls = @()
    $global:HVCalls = New-Object System.Collections.ArrayList
    $global:HVConsole = New-Object System.Collections.ArrayList
    $global:HVLines = New-Object System.Collections.ArrayList
    $global:HVPrompts = New-Object System.Collections.ArrayList
    $global:HVAnswers = New-Object System.Collections.Queue
    $global:HVKeys = New-Object System.Collections.Queue
    $global:HVDefaultAnswer = ''
    $global:HVCanAsk = $true
    $global:HVWorld = New-HVWorld -Kind $Kind
    New-HVFolder
    $global:HVRemote = $false; $global:HVCanReadKey = $false; $global:HVDesktop = $false
    $env:COMPUTERNAME = 'HV-NODE-01'
    Set-HVEmptyAnswers 0
}

function global:Set-HVKeys {
    param([string[]]$List)
    foreach ($k in $List) {
        if ($k -eq 'Enter') { $global:HVKeys.Enqueue([pscustomobject]@{ Key = 'Enter'; KeyChar = [char]13 }) }
        elseif ($k -eq 'Esc') { $global:HVKeys.Enqueue([pscustomobject]@{ Key = 'Escape'; KeyChar = [char]27 }) }
        else { $global:HVKeys.Enqueue([pscustomobject]@{ Key = ('D' + $k); KeyChar = [char]$k }) }
    }
}

# The typed answers, in the order the questions come. When the queue is empty the default answer is
# given (Enter by default; Set-HVDefaultAnswer 'yes' says yes to every question that is left).
function global:Set-HVAnswers { param([string[]]$List) foreach ($a in $List) { $global:HVAnswers.Enqueue($a) } }
function global:Set-HVDefaultAnswer { param([string]$Answer) $global:HVDefaultAnswer = $Answer }

# A session that cannot ask (the dry run), or one that can again.
function global:Set-HVCanAsk { param([bool]$Value) $global:HVCanAsk = $Value }

function global:Get-HVExit { param($Out) return [int]@($Out)[-1] }
