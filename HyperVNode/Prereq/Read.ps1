# The rows of what the wizard needs (Prereq/Catalog.ps1), read on this server. It only reads, each read in
# its own try/catch; a read that fails gives "not known", never "present". The state of a row is one of:
#   present                                  it is there, and its commands load in this PowerShell window
#   missing                                  it is not on this server
#   installed but a restart is pending       Windows installed it, and it works after the next restart
#   installed but its commands do not load   Windows says it is there, and its commands are not found
#   not known                                it could not be read (the row says why)
# A row: Name, Kind (PowerShell, module, feature, program), Need, State, Version, Do, Phases, When, By.

# The install states of the features (Catalog), read with one Get-WindowsFeature in a run: @{ <name> = <state> },
# or @{ Why = <why> } when they could not be read. A step that installs a feature forgets them (Reset-PrereqFeatures).
$script:PrereqFeatureStates = $null
function Read-PrereqFeatures {
    if ($null -ne $script:PrereqFeatureStates) { return $script:PrereqFeatureStates }
    $states = @{}
    try {
        $names = @($script:PrereqFeatures | ForEach-Object { $_.Name })
        foreach ($f in @(Get-WindowsFeature -Name $names -ErrorAction Stop)) { $states["$($f.Name)"] = "$($f.InstallState)" }
    }
    catch { $states = @{ Why = "Get-WindowsFeature: $($_.Exception.GetType().Name)" } }
    $script:PrereqFeatureStates = $states
    return $states
}

function Reset-PrereqFeatures { $script:PrereqFeatureStates = $null }

# A row with the fields of its entry in the catalog.
function New-PrereqRow {
    param($Spec, [string]$Kind)
    return [pscustomobject]@{ Name = "$($Spec.Name)"; Kind = $Kind; Need = "$($Spec.Need)"; State = 'not known'; Version = ''; Do = ''
        Phases = @($Spec.Phases); When = "$($Spec.When)"; By = "$($Spec.By)"; IfMissing = "$($Spec.IfMissing)" }
}

# The newest version of a module that PowerShell lists on this server: its text, or '' when none is listed.
function Get-PrereqListedModule {
    param([string]$Name)
    try { return "$(@(Get-Module -ListAvailable -Name $Name -ErrorAction Stop | Sort-Object Version -Descending)[0].Version)" }
    catch { return '' }
}

# Why the commands of a module do not load: the type of the error of its import, or of the command not found.
function Get-PrereqLoadWhy {
    param([string]$Module, [string]$Probe)
    try { Import-Module -Name $Module -ErrorAction Stop }
    catch { return "Import-Module ${Module}: $($_.Exception.GetType().Name)" }
    try { $command = Get-Command -Name $Probe -ErrorAction Stop } catch { return "Get-Command ${Probe}: $($_.Exception.GetType().Name)" }
    if (-not $command) { return "Get-Command ${Probe}: nothing found" }
    return ''
}

# One module: present when its probe command is found (that loads the module). Otherwise the feature behind it
# and the list of modules say whether it is missing, waits for a restart, or is there and does not load.
function Get-PrereqModuleRow {
    param($Spec, [hashtable]$Features)
    $row = New-PrereqRow -Spec $Spec -Kind 'module'
    $command = $null
    try { $command = Get-Command -Name $Spec.Probe -ErrorAction Stop } catch { $command = $null }
    if ($command) { $row.State = 'present'; $row.Version = "$($command.Version)"; return $row }
    $row.Version = Get-PrereqListedModule -Name $Spec.Name
    $feature = ''
    if ($Spec.Feature) { $feature = "$($Features[$Spec.Feature])" }
    $row.State = 'missing'
    if ($feature -eq 'InstallPending') { $row.State = 'installed but a restart is pending' }
    elseif ($feature -eq 'Installed' -or $row.Version) { $row.State = 'installed but its commands do not load' }
    $why = ''
    if ($row.State -eq 'installed but its commands do not load') { $why = Get-PrereqLoadWhy -Module $Spec.Name -Probe $Spec.Probe }
    $row.Do = Get-PrereqDo -Row $row -Why $why -Feature "$($Spec.Feature)"
    return $row
}

# One feature, from the states read once in the run. Whether the role Hyper-V runs already is the business of
# step 1.4 (HostRole/Role.ps1): here a feature is what Windows says of it.
function Get-PrereqFeatureRow {
    param($Spec, [hashtable]$Features)
    $row = New-PrereqRow -Spec $Spec -Kind 'feature'
    if ($Features.ContainsKey('Why')) { $row.Do = "$($Features.Why)."; return $row }
    $state = "$($Features[$Spec.Name])"
    if (-not $state) { $row.Do = 'Get-WindowsFeature did not name it.'; return $row }
    $row.State = 'missing'
    if ($state -eq 'Installed') { $row.State = 'present' }
    if ($state -eq 'InstallPending') { $row.State = 'installed but a restart is pending' }
    $row.Do = Get-PrereqDo -Row $row -Feature $Spec.Name
    return $row
}

# Whether a program of Windows is in its folder (System32, or the Windows folder for $Folder 'Windows'):
# @{ There; Version }. Throws when it cannot be read.
function Read-PrereqProgram {
    param([string]$Name, [string]$Folder = '')
    $dir = [Environment]::SystemDirectory
    if ($Folder -eq 'Windows') { $dir = [Environment]::GetFolderPath('Windows') }
    $path = [System.IO.Path]::Combine($dir, $Name)
    if (-not [System.IO.File]::Exists($path)) { return @{ There = $false; Version = '' } }
    return @{ There = $true; Version = "$([System.Diagnostics.FileVersionInfo]::GetVersionInfo($path).ProductVersion)" }
}

function Get-PrereqProgramRow {
    param($Spec)
    $row = New-PrereqRow -Spec $Spec -Kind 'program'
    try { $read = Read-PrereqProgram -Name $Spec.Name -Folder "$($Spec.Folder)" }
    catch { $row.Do = "It could not be looked for ($($_.Exception.GetType().Name))."; return $row }
    $row.State = 'missing'
    if ($read.There) { $row.State = 'present'; $row.Version = $read.Version }
    $row.Do = Get-PrereqDo -Row $row
    return $row
}

# PowerShell itself: Windows PowerShell 5.1 (the edition Desktop). Without it the wizard does not start at all
# (Start/Preflight.ps1), so no phase has to stop for it.
function Get-PrereqShellRow {
    $spec = @{ Name = 'Windows PowerShell 5.1'; Need = 'the whole wizard (its start stops without it)'; Phases = @() }
    $row = New-PrereqRow -Spec $spec -Kind 'PowerShell'
    $edition = Get-PowerShellEdition
    $row.Version = "$($PSVersionTable.PSVersion), edition $edition"
    $row.State = 'missing'
    if ($edition -ne 'Core') { $row.State = 'present' }
    $row.Do = Get-PrereqDo -Row $row
    return $row
}

# Every row, in the order of the table: PowerShell, the modules, the features, the programs.
function Get-PrereqRows {
    $features = Read-PrereqFeatures
    $rows = @(Get-PrereqShellRow)
    $rows += @($script:PrereqModules | ForEach-Object { Get-PrereqModuleRow -Spec $_ -Features $features })
    $rows += @($script:PrereqFeatures | ForEach-Object { Get-PrereqFeatureRow -Spec $_ -Features $features })
    $rows += @($script:PrereqPrograms | ForEach-Object { Get-PrereqProgramRow -Spec $_ })
    return $rows
}
