# Step 17 of chapter 2, task 17.2: the script that walks one volume of an old server (S-DOWN-40 to -42, and the comparison of S-DOWN-46). It runs
# here on folders that the test makes for itself, in the full mode of PowerShell and in the restricted one, which application control forces
# on a server of Azure Local. Get-ChildItem is the real command: no stand-in is installed. No test reaches a server. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Base = Join-Path $TestDrive 'walk'
    $script:Links = @()
    # A file of that many bytes, written and made on that day (UTC). The folders above it are made too. A path can be longer than 260 characters.
    function script:Save-TestFile {
        param([string]$Path, [int]$Bytes, [string]$Day = '2026-10-01')
        $full = "\\?\$script:Base\$Path"
        $null = [System.IO.Directory]::CreateDirectory($full.Substring(0, $full.LastIndexOf('\')))
        [System.IO.File]::WriteAllBytes($full, (New-Object byte[] $Bytes))
        $when = [DateTime]::SpecifyKind([DateTime]::ParseExact($Day, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture), 'Utc')
        [System.IO.File]::SetCreationTimeUtc($full, $when)
        [System.IO.File]::SetLastWriteTimeUtc($full, $when)
    }
    # A link from one folder of the test to another. $Attributes: what the link itself is marked with.
    function script:Save-TestLink {
        param([string]$Path, [string]$To, [string]$Attributes = '')
        $null = [System.IO.Directory]::CreateDirectory("$script:Base\$To")
        $null = cmd /c mklink /J "$script:Base\$Path" "$script:Base\$To"
        $script:Links += "$script:Base\$Path"
        if ($Attributes) { [System.IO.File]::SetAttributes("$script:Base\$Path", $Attributes) }
    }
    # Closes a folder of the test to the account of the test, or opens it again.
    function script:Lock-TestFolder {
        param([string]$Path, [switch]$Open)
        $me = "*$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
        if ($Open) { $null = icacls "$script:Base\$Path" /remove:d $me } else { $null = icacls "$script:Base\$Path" /deny "${me}:(RD)" }
    }
    # Takes the folders of the test away. Pester's own clean-up of its folder can follow neither a link nor a long path in Windows PowerShell: the
    # links go first, then the rest.
    function script:Clear-TestFolders {
        foreach ($link in @($script:Links | Where-Object { [System.IO.Directory]::Exists($_) })) { [System.IO.Directory]::Delete($link) }
        if ([System.IO.Directory]::Exists($script:Base)) { [System.IO.Directory]::Delete("\\?\$script:Base", $true) }
    }
    # What the walk is asked for a folder of the test, as the product asks it for a volume.
    function script:Get-TestAsk {
        param([string]$Folder, [hashtable]$With = @{})
        $place = Get-DownFilePlace -With @{ Root = "\\?\$script:Base\$Folder\" }
        $ask = @{ Minutes = 5; Big = $script:DownFileBig; New = $script:DownFileNew; Quiet = $script:DownFileQuiet; Heavy = [long]4000; Deep = @('Users')
            Known = @(); Since = ''; Busy = @() }
        foreach ($key in 'Root', 'Leave', 'Enter', 'Own', 'OwnFiles', 'Whole', 'Picks', 'Huge', 'Loose') { $ask[$key] = $place[$key] }
        foreach ($key in $With.Keys) { $ask[$key] = $With[$key] }
        return $ask
    }
    # The answer of the walk in a PowerShell of its own, in that language mode. An error in it is an error of the test.
    function script:Get-TestWalk {
        param([string]$Mode, $Ask)
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        $state.LanguageMode = $Mode
        $space = [runspacefactory]::CreateRunspace($state)
        $space.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $space
        try {
            $out = @($shell.AddScript("$script:DownFileWalk").AddArgument($Ask).Invoke())
            if ($shell.Streams.Error.Count -gt 0) { throw "$($shell.Streams.Error[0])" }
            $out.Count | Should -Be 1
            return $out[0]
        }
        finally { $shell.Dispose(); $space.Dispose() }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 17, task 17.2: the walk of one volume' {
    AfterAll { Clear-TestFolders }

    # Given a volume with 38 files that nobody explains, two that a record names, and two of Windows; When it is walked, in the full and in the
    # restricted mode of PowerShell; Then the sums hold every file once, the two that a record names are given back apart, and the list holds the
    # eight biggest and the five newest; So that a person sees what matters, and knows how much he was not shown; As measured by the numbers
    # against the files that the test made.
    It 'S-DOWN-40: the sums hold every file once, and the list holds the biggest and the newest (<Mode>)' -ForEach @(
        @{ Mode = 'FullLanguage' }, @{ Mode = 'ConstrainedLanguage' }) {
        $root = "forty-$Mode"
        foreach ($n in 1..30) { Save-TestFile "$root\Data\Deep\f$($n.ToString('00')).dat" ($n * 100) "2026-01-$($n.ToString('00'))" }
        foreach ($n in 1..6) { Save-TestFile "$root\Data\new$n.txt" 10 "2026-11-0$n" }
        Save-TestFile "$root\Notes [1].txt" 50
        Save-TestFile "$root\Logs\today.log" 400 '2026-12-20'
        Save-TestFile "$root\pagefile.sys" 700
        Save-TestFile "$root\Data\desktop.ini" 100
        Save-TestFile "$root\Old\one.vhdx" 3000 '2026-12-01'
        Save-TestFile "$root\Old\two.vhdx" 2000 '2026-12-02'
        $seen = Get-TestWalk -Mode $Mode -Ask (Get-TestAsk -Folder $root -With @{ Known = @('old\ONE.vhdx', 'Old\two.vhdx', 'Old\gone.vhdx') })
        "$($seen.Files) $($seen.Bytes)" | Should -Be '38 47010'
        "$($seen.Own.Files) $($seen.Own.Bytes)" | Should -Be '2 800'
        @($seen.Found | ForEach-Object { "$($_.Path) $($_.Bytes) $($_.Written)" }) | Should -Be @('Old\one.vhdx 3000 2026-12-01T00:00:00Z',
            'Old\two.vhdx 2000 2026-12-02T00:00:00Z')
        @($seen.List | ForEach-Object { $_.Path }) | Should -Be (@(30..23 | ForEach-Object { "Data\Deep\f$_.dat" }) + @('Logs\today.log') +
            @(6..3 | ForEach-Object { "Data\new$_.txt" }))
        @($seen.Folders | ForEach-Object { "$($_.Name)|$($_.Files)|$($_.Bytes)|$($_.Newest)" }) | Should -Be @('Data|36|46560|2026-11-06T00:00:00Z',
            'Logs|1|400|2026-12-20T00:00:00Z', '|1|50|2026-10-01T00:00:00Z')
        "$($seen.Held.Files) $($seen.Held.Bytes)" | Should -Be '39 51610' -Because 'a log is not compared with a yes, and what a record names is'
        "$($seen.Cut) $($seen.ClosedCount) $($seen.LinkCount) $($seen.ShutCount)" | Should -Be 'False 0 0 0'
        $seen.At | Should -Match '\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z'
    }

    # A volume with no more files than both lists hold names every one of them, the biggest first, and one that is empty says 0.
    It 'S-DOWN-40: a volume with few files names them all' {
        foreach ($n in 1..13) { Save-TestFile "few\f$n.txt" $n }
        $seen = Get-TestWalk -Mode 'FullLanguage' -Ask (Get-TestAsk -Folder 'few')
        @($seen.List | ForEach-Object { $_.Path }) | Should -Be @(13..1 | ForEach-Object { "f$_.txt" })
        $null = [System.IO.Directory]::CreateDirectory("$script:Base\none\empty")
        $seen = Get-TestWalk -Mode 'FullLanguage' -Ask (Get-TestAsk -Folder 'none')
        "$($seen.Files) $($seen.List.Count) $($seen.Folders.Count)" | Should -Be '0 0 0'
    }

    # Given a volume with a link to another folder, a closed folder, a path of more than 260 characters, and a name that ends in a blank; When it
    # is walked; Then the link is named and not followed, a link that Windows makes for old programs is not named, the closed folder is named with
    # the reason, and the files behind the long path and the odd name are counted; and a volume whose own folder is a link, as that of a shared
    # volume is, is read; So that nothing is called read that was not, and no file is counted twice; As measured by the answer of the walk.
    It 'S-DOWN-41: a link is not followed, a closed folder is named, a long path is read (<Mode>)' -ForEach @(
        @{ Mode = 'FullLanguage' }, @{ Mode = 'ConstrainedLanguage' }) {
        $root = "odd-$Mode"
        Save-TestFile "$root\here.txt" 10
        Save-TestFile "$root-far\behind.txt" 10
        Save-TestLink "$root\link" "$root-far"
        Save-TestLink "$root\Application Data" "$root-far" 'Hidden, System'
        Save-TestFile "$root\$((1..10 | ForEach-Object { 'a' * 28 }) -join '\')\deep.txt" 20
        Save-TestFile "$root\ends in a blank \x.txt" 30
        Save-TestFile "$root\Secret\s.txt" 40
        Lock-TestFolder "$root\Secret"
        try { $seen = Get-TestWalk -Mode $Mode -Ask (Get-TestAsk -Folder $root) } finally { Lock-TestFolder "$root\Secret" -Open }
        "$($seen.Files) $($seen.Bytes)" | Should -Be '3 60'
        "$($seen.LinkCount) $($seen.Links -join ',')" | Should -Be '1 link'
        "$($seen.ClosedCount) $($seen.Closed.Path)" | Should -Be '1 Secret'
        $seen.Closed.Why | Should -BeLike '*Secret*denied*'
        "$($seen.Cut) $($seen.ShutCount)" | Should -Be 'False 0'
        $seen = Get-TestWalk -Mode $Mode -Ask (Get-TestAsk -Folder "$root\link")
        "$($seen.Files) $($seen.List.Path)" | Should -Be '1 behind.txt'
    }

    # A volume that cannot be opened at all ends the walk with that error: it must never pass for an empty one.
    It 'S-DOWN-41: a volume that is not there, or is closed, is an error and no empty volume' {
        { Get-TestWalk -Mode 'FullLanguage' -Ask (Get-TestAsk -Folder 'nowhere') } | Should -Throw '*nowhere*'
        Save-TestFile 'shut\x.txt' 10
        Lock-TestFolder 'shut'
        try { { Get-TestWalk -Mode 'FullLanguage' -Ask (Get-TestAsk -Folder 'shut') } | Should -Throw '*denied*' } finally { Lock-TestFolder 'shut' -Open }
    }

    # A folder that goes away while the walk runs is no closed folder; one that is there and answers so is one.
    It 'S-DOWN-41: a folder that went away meanwhile is none, one that is still there and cannot be found is closed' {
        $item = { param($name, $folder) [pscustomobject]@{ Name = $name; PSIsContainer = $folder; Attributes = 16; Length = 5
                LastWriteTimeUtc = [DateTime]'2026-10-01'; CreationTimeUtc = [DateTime]'2026-10-01' } }
        $script:Tops = 0
        function Get-ChildItem {
            [CmdletBinding()] param([string]$LiteralPath, [switch]$Force)
            if ($LiteralPath -notlike '*\top\') { Write-Error -Category ObjectNotFound -Message "no $LiteralPath"; return }
            $script:Tops++
            & $item 'a.txt' $false; & $item 'stays' $true
            if ($script:Tops -eq 1) { & $item 'went' $true }
        }
        $seen = & $script:DownFileWalk (Get-TestAsk -Folder 'top')
        "$($seen.Files) $($seen.ClosedCount) $($seen.Closed.Path)" | Should -Be '1 1 stays'
    }

    # The limit of the time: a walk that is over says so, also in the middle of one folder with very many files, and no folder is read after it.
    It 'S-DOWN-41: a walk whose time is over says so and gives the sums until then' {
        Save-TestFile 'late\x.txt' 10
        $seen = Get-TestWalk -Mode 'FullLanguage' -Ask (Get-TestAsk -Folder 'late' -With @{ Minutes = -1 })
        "$($seen.Cut) $($seen.Files) $($seen.ClosedCount)" | Should -Be 'True 0 0'
        $script:Asked = 0
        function Get-ChildItem {
            [CmdletBinding()] param([string]$LiteralPath, [switch]$Force)
            $script:Asked++
            [pscustomobject]@{ Name = 'sub'; PSIsContainer = $true; Attributes = 16 }
            Start-Sleep -Milliseconds 700
            foreach ($n in 1..6000) {
                [pscustomobject]@{ Name = "f$n"; PSIsContainer = $false; Attributes = 32; Length = 1; LastWriteTimeUtc = [DateTime]'2026-10-01'
                    CreationTimeUtc = [DateTime]'2026-10-01' }
            }
        }
        $seen = & $script:DownFileWalk (Get-TestAsk -Folder 'many' -With @{ Minutes = 0.01 })
        "$($seen.Cut) $($seen.Files) $script:Asked $($seen.ClosedCount)" | Should -Be 'True 5000 1 0'
    }
}

Describe 'Step 17, task 17.2: the walk of the drive that Windows starts from' {
    AfterAll { Clear-TestFolders }
    BeforeAll {
        # The drive of a node, in a folder of the test: what belongs to Windows and to programs, and five files that somebody put there.
        function script:Save-TestDrive {
            param([string]$Root)
            Save-TestFile "$Root\Windows\System32\big.dll" 9000
            Save-TestFile "$Root\Program Files\App\app.dll" 1000
            Save-TestFile "$Root\Program Files\App\huge.db" 6000
            Save-TestFile "$Root\ProgramData\Microsoft\Windows\Virtual Hard Disks\LEFT-VM.vhdx" 2000 '2026-11-11'
            Save-TestFile "$Root\System Volume Information\tracking.log" 100
            Save-TestFile "$Root\Users\worker\Documents\plan.docx" 500
            Save-TestFile "$Root\Users\worker\ntuser.dat" 300
            Save-TestFile "$Root\Users\worker\AppData\Local\cache.bin" 200
            Save-TestFile "$Root\bootmgr" 40
            Save-TestFile "$Root-store\Volume1\VMs\running.vhdx" 7000
            Save-TestFile "$Root-store\Volume1.000\lost.vhdx" 800
            Save-TestLink "$Root\ClusterStorage" "$Root-store"
            Save-TestFile "$Root\Tools\setup.exe" 60
            Save-TestFile "$Root\Work\today.txt" 5
            [System.IO.File]::SetLastWriteTimeUtc("$script:Base\$Root\Work\today.txt", [DateTime]::UtcNow)
        }
        # What the walk is asked for such a drive: what the product makes of a server with one shared volume.
        function script:Get-DriveAsk {
            param([string]$Root, [string]$Kind = '22H2', [hashtable]$With = @{})
            $map = @{ Kind = $Kind; Cluster = @{ Shared = @(@{ Paths = @(@{ Path = 'C:\ClusterStorage\Volume1' }) }) } }
            $more = (Get-DownFileDrive -Map $map -Node @{ Seen = @{ Windows = 'C:\Windows' } }) + @{ Huge = [long]5000 }
            foreach ($key in $With.Keys) { $more[$key] = $With[$key] }
            return (Get-TestAsk -Folder $Root -With $more)
        }
    }

    # Given the drive that Windows starts from, with the Windows folder, folders of programs with a virtual disk and a very big file in them, a
    # closed folder of Windows, a shared volume, and files of a person; When it is walked; Then the Windows folder and the shared volume are not
    # entered, the folders of programs are one sum, the virtual disk counts as a file of a person, the very big file is listed with its mark, and
    # the closed folder is named apart; So that a file of a person is not lost among those of Windows; As measured by the answer of the walk.
    It 'S-DOWN-42: what belongs to Windows and to programs is one sum, and a virtual disk in it is listed all the same (<Mode>)' -ForEach @(
        @{ Mode = 'FullLanguage' }, @{ Mode = 'ConstrainedLanguage' }) {
        $root = "drive-$Mode"
        Save-TestDrive -Root $root
        Lock-TestFolder "$root\System Volume Information"
        try { $seen = Get-TestWalk -Mode $Mode -Ask (Get-DriveAsk -Root $root) } finally { Lock-TestFolder "$root\System Volume Information" -Open }
        @($seen.List | ForEach-Object { "$($_.Path)|$($_.Own)" }) | Should -Be @(
            'ProgramData\Microsoft\Windows\Virtual Hard Disks\LEFT-VM.vhdx|False', 'ClusterStorage\Volume1.000\lost.vhdx|False',
            'Users\worker\Documents\plan.docx|False', 'Tools\setup.exe|False', 'Work\today.txt|False', 'Program Files\App\huge.db|True')
        "$($seen.Files) $($seen.Bytes)" | Should -Be '5 3365'
        "$($seen.Own.Files) $($seen.Own.Bytes) $($seen.Own.Names -join ', ')" | Should -Be ('5 7540 Program Files, ProgramData, System Volume Information, ' +
            'Users\worker\AppData')
        @($seen.Folders | ForEach-Object { $_.Name }) | Should -Be @('ProgramData', 'ClusterStorage', 'Users\worker', 'Tools', 'Work')
        "$($seen.ShutCount) $($seen.Shut -join ',') $($seen.ClosedCount) $($seen.LinkCount)" | Should -Be '1 System Volume Information 0 0'
        "$($seen.Busy -join ',') $($seen.Held.Files) $($seen.Held.Bytes)" | Should -Be 'Work 4 3360' -Because 'something wrote to that folder in the day before'
    }

    # Given a drive with eighty very big files of programs and three small ones of a person; When it is walked; Then the three stand in the list, first,
    # and after them the eight biggest of the programs; So that no program pushes out what somebody may miss; As measured by the list.
    It 'S-DOWN-42: the big files of programs push no file of a person out of the list' {
        foreach ($n in 1..80) { Save-TestFile "push\ProgramData\Store\db$($n.ToString('00')).bin" (5000 + $n) }
        foreach ($n in 1..3) { Save-TestFile "push\Notes\n$n.txt" $n }
        $seen = Get-TestWalk -Mode 'FullLanguage' -Ask (Get-DriveAsk -Root 'push')
        @($seen.List | ForEach-Object { "$($_.Path)|$($_.Own)" }) | Should -Be (@('Notes\n3.txt|False', 'Notes\n2.txt|False', 'Notes\n1.txt|False') +
            @(80..73 | ForEach-Object { "ProgramData\Store\db$_.bin|True" }))
        "$($seen.Files) $($seen.Own.Files)" | Should -Be '3 80'
    }

    # The folders that the system of Azure Local makes on that drive count as its own there, and as those of a person on an older cluster.
    It 'S-DOWN-42: the folders of the system of Azure Local belong to it only where that system runs' {
        Save-TestFile 'azure\CloudDeployment\part.nupkg' 100
        $seen = & $script:DownFileWalk (Get-DriveAsk -Root 'azure' -Kind 'azure')
        "$($seen.Files) $($seen.Own.Files) $($seen.Own.Names)" | Should -Be '0 1 CloudDeployment'
        $seen = & $script:DownFileWalk (Get-DriveAsk -Root 'azure')
        "$($seen.Files) $($seen.Own.Files) $($seen.List.Path)" | Should -Be '1 0 CloudDeployment\part.nupkg'
    }

    # Given a yes whose read began at a time that is noted, with one folder that something wrote to all the time; When the drive is walked again
    # with a file that came since, one that was written since, a log that grew, and in the loud folder a small file and a virtual disk; Then
    # the first two and the virtual disk are told by name, the log and the small file are not; So that a yes never covers a file that nobody saw;
    # As measured by the answer of the walk.
    It 'S-DOWN-46: what came or was written since the yes is told by name, but no log, and in a loud folder only what is big' {
        Save-TestFile 'since\Data\old.txt' 10
        Save-TestFile 'since\Data\changed.txt' 10 '2026-12-21'
        Save-TestFile 'since\Data\copied.txt' 10
        [System.IO.File]::SetCreationTimeUtc("$script:Base\since\Data\copied.txt", [DateTime]'2026-12-21')
        Save-TestFile 'since\Data\grown.log' 10 '2026-12-21'
        Save-TestFile 'since\Loud\small.txt' 10 '2026-12-21'
        Save-TestFile 'since\Loud\new.vhdx' 10 '2026-12-21'
        Save-TestFile 'since\Loud\big.bin' 5000 '2026-12-21'
        $ask = Get-DriveAsk -Root 'since' -With @{ Since = '2026-12-20T10:00:00Z'; Busy = @('Loud'); Known = @('Data\old.txt') }
        $then = (& $script:DownFileWalk $ask).Then
        "$($then.Files) $($then.Bytes) $($then.Newer) $($then.Names -join ', ')" | Should -Be ('3 30 4 Data\changed.txt, Data\copied.txt, ' +
            'Loud\big.bin')
        $ask.Busy = @()
        $then = (& $script:DownFileWalk $ask).Then
        "$($then.Files) $($then.Newer)" | Should -Be '6 5'
        $was = $then.Stamp
        [System.IO.File]::SetLastWriteTimeUtc("$script:Base\since\Data\old.txt", [DateTime]'2026-10-02')
        $then = (& $script:DownFileWalk $ask).Then
        "$($then.Files) $($then.Newer) $($then.Stamp -eq $was)" | Should -Be '6 5 False' -Because 'one file was exchanged for another of the same size'
    }
}
