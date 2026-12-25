# Who may change the folder of the wizard, and the files and folders that a task uses. What lies in
# the folder of the wizard is trusted at the next run (the saved settings name the cluster of step
# 2) and is run by an administrator (the record of step 2 is the source of its undo). A folder made
# under C:\ lets every user of the server add files to it: the start says so, and nothing that changes
# something starts from such a folder: step 1, step 2, step 5, the RAID page, "Prepare the test VM for a
# move" and the steps of chapter 2 that change something (Flow/Entry.ps1 of AzureLocalCluster).

# True for an account that may write there without a word: the system, the administrators, the
# owner entry of Windows, the installer of Windows, the domain's administrator groups, the built-in
# Administrator (its number ends in -500), and the account that runs the wizard.
function Test-TrustedWriter {
    param([string]$Sid, [string]$Self)
    $known = @('S-1-5-18', 'S-1-5-32-544', 'S-1-3-0', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
    if ($known -contains $Sid -or ($Self -and $Sid -eq $Self)) { return $true }
    return ($Sid -match '\AS-1-5-21-[\d-]+-(500|512|519)\z')
}

# The name of an account for a message: DOMAIN\name, or its number when Windows cannot name it.
function Get-AccountNameOfSid {
    param($Sid)
    try { return "$($Sid.Translate([System.Security.Principal.NTAccount]).Value)" }
    catch { return "$($Sid.Value)" }
}

# The number (SID) of the account that runs the wizard, or '' when it cannot be read.
function Get-SelfSid {
    try { return "$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)" }
    catch { return '' }
}

# True when a permission entry lets its account add or change files: it allows, and it holds one of
# create files, create folders, delete children, delete, change permissions, take ownership, or the
# general "all" or "write".
function Test-WriteRule {
    param($Rule)
    $writes = 0x2 -bor 0x4 -bor 0x40 -bor 0x10000 -bor 0x40000 -bor 0x80000 -bor 0x10000000 -bor 0x40000000
    return ("$($Rule.AccessControlType)" -eq 'Allow' -and (([int64][int]$Rule.FileSystemRights) -band $writes) -ne 0)
}

# The owner that a list of permissions names: @{ Sid; Name }, or $null when it names none.
function Get-AclOwner {
    param($Acl)
    $sid = $Acl.GetOwner([System.Security.Principal.SecurityIdentifier])
    if (-not $sid) { return $null }
    return [pscustomobject]@{ Sid = "$($sid.Value)"; Name = (Get-AccountNameOfSid -Sid $sid) }
}

# Whether a file or folder is there, for a read of its permissions: a path that is not there is
# expected (a folder that a task makes later), and Get-Acl on it would only write an error into the
# run's log. A path that Test-Path cannot judge counts as there: Get-Acl then decides, as before.
function Test-PathThere {
    param([string]$Path)
    try { return [bool](Test-Path -LiteralPath $Path) } catch { return $true }
}

# The owner of a file or folder: @{ Sid; Name }. $null when it is not there, and when its
# permissions cannot be read. A path that is not there is not read at all (Test-PathThere).
function Get-ItemOwner {
    param([string]$Path)
    if (-not (Test-PathThere -Path $Path)) { return $null }
    try { return (Get-AclOwner -Acl (Get-Acl -LiteralPath $Path -ErrorAction Stop)) }
    catch { return $null }
}

# What makes one file or folder open to others: its owner is not a trusted account, or an entry
# lets an account that is not trusted add or change files. One text per finding, with the verb last
# ("CORP\bob owns", "BUILTIN\Users may write to"): the caller adds what it is about. Empty when all
# is trusted, and when the permissions cannot be read.
function Get-ItemTrustFindings {
    param([string]$Path, [string]$Self = (Get-SelfSid))
    if (-not (Test-PathThere -Path $Path)) { return @() }
    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        $owner = Get-AclOwner -Acl $acl
        $rules = @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
    }
    catch { return @() }
    $found = @()
    if ($owner -and -not (Test-TrustedWriter -Sid $owner.Sid -Self $Self)) { $found += "$($owner.Name) owns" }
    $open = @($rules | Where-Object { (Test-WriteRule $_) -and -not (Test-TrustedWriter -Sid "$($_.IdentityReference.Value)" -Self $Self) })
    return @($found + @($open | ForEach-Object { "$(Get-AccountNameOfSid -Sid $_.IdentityReference) may write to" } | Sort-Object -Unique))
}

# The files and folders in a folder, hidden ones too, at any depth: their full paths. A folder that
# leads elsewhere (a junction, a link) is listed but not entered. At most 5000.
function Get-FolderEntries {
    param([string]$Path)
    $found = New-Object System.Collections.ArrayList
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue($Path)
    while ($queue.Count -gt 0 -and $found.Count -lt 5000) {
        foreach ($item in @(Get-ChildItem -LiteralPath $queue.Dequeue() -Force -ErrorAction SilentlyContinue)) {
            $null = $found.Add("$($item.FullName)")
            $leads = (([int]$item.Attributes) -band [int][System.IO.FileAttributes]::ReparsePoint) -ne 0
            if ($item.PSIsContainer -and -not $leads) { $queue.Enqueue("$($item.FullName)") }
        }
    }
    return @($found)
}

# A path inside a folder as it is shown: relative to the folder.
function Get-RelativePathText {
    param([string]$Root, [string]$Path)
    $root = $Root.TrimEnd('\', '/')
    if (-not $Path.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) { return $Path }
    return $Path.Substring($root.Length).TrimStart('\', '/')
}

# What lets others than administrators change the folder of the wizard, looked at in the folder and
# in everything in it (files and folders, hidden ones too): one text per finding, who, what he may
# do or that he owns it, and which file or folder. At most eight, then one text that says how many
# more. Empty when nothing is found, and when the permissions cannot be read: this check never
# stops a run by its own failure.
function Get-OpenFolderWriters {
    param([string]$Path)
    try {
        $self = Get-SelfSid
        $found = @(Get-ItemTrustFindings -Path $Path -Self $self | ForEach-Object { "$_ the folder itself" })
        foreach ($entry in @(Get-FolderEntries -Path $Path)) {
            $shown = Get-RelativePathText -Root $Path -Path $entry
            $found += @(Get-ItemTrustFindings -Path $entry -Self $self | ForEach-Object { "$_ $shown" })
        }
    }
    catch { return @() }
    if ($found.Count -le 8) { return $found }
    return (@($found[0..7]) + @("and $($found.Count - 8) more"))
}

# Throws when a folder that a task puts files into is there already and its owner is not a trusted
# account: the owner can change the permissions of the folder, and with them every file in it.
# Entries that let users make folders of their own inside are normal on a data volume: only the
# owner counts here. A folder that is not there, or whose owner cannot be read, passes.
function Assert-FolderOwner {
    param([string]$Path)
    $owner = Get-ItemOwner -Path $Path
    if (-not $owner -or (Test-TrustedWriter -Sid "$($owner.Sid)" -Self (Get-SelfSid))) { return }
    throw ("The folder $Path is there already and its owner is $($owner.Name), not the administrators group, the system or the " +
        'account that runs the wizard: nothing is put into it. Remove the folder, or have an administrator take it over, then ' +
        'choose step 1 again.')
}

# The type of the drive that a path lies on, as Windows names it (Fixed, Network, Removable, CDRom,
# Ram, NoRootDirectory, Unknown), or '' when it cannot be read.
function Get-PathDriveType {
    param([string]$Path)
    try { return "$((New-Object System.IO.DriveInfo ([System.IO.Path]::GetPathRoot($Path))).DriveType)" }
    catch { return '' }
}

# Why the folder of the wizard is not on this server's own disk, as the end of a sentence that
# starts with the folder; '' when it is on a fixed drive of this server. On a file share (a path
# that starts with two backslashes, or a drive that leads to one) the permissions are those of
# the file server, and its administrators are not this server's. A drive whose type cannot be
# read counts as not fixed.
function Get-FolderPlaceProblem {
    param([string]$Path)
    if ($Path -match '\A[\\/]{2}') { return 'is on a file share' }
    $type = Get-PathDriveType -Path $Path
    if ($type -eq 'Fixed') { return '' }
    if (-not $type) { return 'is on a drive whose type could not be read' }
    return "is on a drive of the type $type, not on a fixed drive of this server"
}

# Says so and returns $true when the folder of the wizard is not on this server's own disk, or when
# accounts other than the administrators group, the system and the account that runs the wizard can
# change it: what changes a server then does not start (Write-OpenFolderWarning names it). What is saved
# in that folder steers the next run (the saved settings name the cluster of step 2), and a domain
# administrator runs what is saved there (the commands file, the record for the undo): so nothing
# is changed from a folder that somebody else can write in. $What names what was to start.
function Stop-AtOpenFolder {
    param([string]$What)
    $folder = Get-ScriptFolder
    if (-not $folder) { return $false }
    $advice = 'Copy the folder from the zip again to C:\Program Files\HyperV-Node-Setup and start the wizard there; take a saved ' +
        'file along only after you have read it. Nothing was changed.'
    $place = Get-FolderPlaceProblem -Path $folder
    if ($place) {
        Write-Line 'FAIL' ("$What is not started: the folder of the wizard ($folder) $place, and the wizard changes a server only " +
            "when it is started from a folder on the server's own disk. $advice")
        return $true
    }
    if (@(Get-OpenFolderWriters -Path $folder).Count -eq 0) { return $false }
    Write-Line 'FAIL' ("$What is not started: accounts other than the administrators group, the system and the account that runs " +
        "the wizard can change the folder of the wizard ($folder), and what is saved there steers the next run. $advice")
    return $true
}

# Says so when the folder of the wizard is not on this server's own disk, and when accounts other
# than the administrators group, the system and the account that runs the wizard can change it: who,
# and what. The run goes on, and step 3, step 4 and the steps and entries that only read can be chosen. No
# command that closes the folder is given: closing it afterwards does not make a file trustworthy
# that somebody put there before.
function Write-OpenFolderWarning {
    $folder = Get-ScriptFolder
    if (-not $folder) { return }
    $then = 'step 1, step 2, step 5, the RAID page, "Prepare the test VM for a move" and the steps of chapter 2 that change something ' +
        '(7, 8, 11, 13 to 16, 18) do not start from it. Copy the folder from the zip again to ' +
        'C:\Program Files\HyperV-Node-Setup and start the wizard there. Take a saved file along only after you have read it.'
    $place = Get-FolderPlaceProblem -Path $folder
    if ($place) {
        Write-Line 'WARN' ("The folder of the wizard ($folder) $place. The wizard changes a server only when it is started from a " +
            "folder on the server's own disk, so $then")
    }
    $found = @(Get-OpenFolderWriters -Path $folder)
    if ($found.Count -eq 0) { return }
    Write-Line 'WARN' ('Accounts other than the administrators group, the system and the account that runs the wizard can change ' +
        "the folder of the wizard ($folder): $($found -join '; '). What is saved in this folder steers the next run, so $then")
}
