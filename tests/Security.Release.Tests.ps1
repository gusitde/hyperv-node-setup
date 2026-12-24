# Security: tools/build_release.py and the lists of parts of the two modules (HyperVNode, and AzureLocalCluster for chapter 2).
# On a COPY of the project in a temp folder: --list works with current lists and stops with its message when a part was added
# without --parts (and no zip is made); --parts repairs it; the zip holds chapter 2. python3 -B is run from the test. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $script:Python = (Get-Command -Name python3 -ErrorAction SilentlyContinue)
    # The names that the build script itself holds (its FILES at the top of the zip, its MODULES): a name is in one place.
    function script:Get-SecBuildNames {
        param([string]$Of)
        $code = "import sys; sys.path.insert(0, sys.argv[1]); import build_release as b; print('\n'.join(b.$Of))"
        return @(& $script:Python.Source -B -c $code (Join-Path $global:HVSecProject 'tools') | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    }
    $script:Files = @()
    $script:Modules = @()
    if ($script:Python) {
        $script:Files = @(Get-SecBuildNames -Of 'FILES')
        $script:Modules = @(Get-SecBuildNames -Of 'MODULES')
    }
    function script:New-SecProjectCopy {
        $root = Join-Path ([System.IO.Path]::GetTempPath()) ('hvrel-' + [guid]::NewGuid().ToString('N'))
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $root 'tools'))
        foreach ($f in $script:Files) { Copy-Item -LiteralPath (Join-Path $global:HVSecProject $f) -Destination $root }
        foreach ($m in $script:Modules) { Copy-SecFolder -From (Join-Path $global:HVSecProject $m) -To (Join-Path $root $m) }
        Copy-Item -LiteralPath (Join-Path $global:HVSecProject 'tools/build_release.py') -Destination (Join-Path $root 'tools')
        return $root
    }
    function script:Invoke-SecBuild {
        param([string]$Root, [string[]]$Arguments)
        $out = @(& $script:Python.Source -B (Join-Path $Root 'tools/build_release.py') @Arguments 2>&1 | ForEach-Object { "$_" })
        return @{ Lines = $out; Code = $LASTEXITCODE; Text = ($out -join "`n") }
    }
    # The files of a zip, by their names, each as one text in which every byte is one character.
    function script:Get-SecZipTexts {
        param([string]$Path)
        $all = @{}
        $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
        try {
            foreach ($entry in @($archive.Entries)) {
                $reader = New-Object System.IO.StreamReader($entry.Open(), [System.Text.Encoding]::GetEncoding(28591))
                try { $all[$entry.FullName] = $reader.ReadToEnd() } finally { $reader.Dispose() }
            }
        }
        finally { $archive.Dispose() }
        return $all
    }
    function script:Add-SecPart {
        param([string]$Root, [string]$Relative = 'HyperVNode/Core/Added.ps1')
        [System.IO.File]::WriteAllText((Join-Path $Root $Relative), "# added part`n")
    }
}

Describe 'tools/build_release.py on a copy of the project' {
    BeforeEach { $script:Root = New-SecProjectCopy }
    AfterEach { Remove-Item -LiteralPath $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

    It 'python3 is there' { $script:Python | Should -Not -BeNullOrEmpty }
    It 'the build script names two launchers and two modules' {
        $script:Files | Should -Contain 'Setup-HyperVNode.ps1'
        $script:Files | Should -Contain 'Setup-AzureLocalCluster.ps1'
        $script:Files | Should -Contain 'Update-HyperVNode.ps1'
        $script:Modules | Should -Be @('HyperVNode', 'AzureLocalCluster')
    }
    It '--list works with a current list: exit 0, the list, the parts file and the dry run page in it' {
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Be 0 -Because $r.Text
        $r.Lines | Should -Contain 'HyperVNode/Parts.psd1'
        $r.Lines | Should -Contain 'DRY-RUN.html'
        $r.Lines | Should -Contain 'LICENSE'
        $r.Lines | Should -Contain 'HyperVNode/Core/Names.ps1'
        $r.Lines[-1] | Should -Match '^\d+ files$'
    }
    It '--list holds chapter 2: its launcher, its module, its list of parts, its parts, the data of its steps and the lists of addresses' {
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Be 0 -Because $r.Text
        $need = @('Setup-AzureLocalCluster.ps1', 'Update-HyperVNode.ps1', 'HyperVNode/Start/ChapterTwo.ps1', 'AzureLocalCluster/AzureLocalCluster.psd1',
            'AzureLocalCluster/AzureLocalCluster.psm1', 'AzureLocalCluster/Parts.psd1')
        $parts = @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:Root 'AzureLocalCluster/Parts.psd1')).Parts)
        $need += @($parts | ForEach-Object { "AzureLocalCluster/$_" })
        $need += @(7..18 | ForEach-Object { "AzureLocalCluster/Steps/Step$_.psd1" })
        # The two official lists of addresses of the firewall test: a data file that a part reads, no part itself.
        $need += 'AzureLocalCluster/Firewall/Endpoints.psd1'
        # The values of the switch report (Microsoft's figures and its list of switches): a data file too.
        $need += 'AzureLocalCluster/Cables/Switches.psd1'
        # What runs on real servers have shown, for the tasks that cannot be taken back: a data file too.
        $need += 'AzureLocalCluster/Lab/LabProofs.psd1'
        # The texts of the catch-up's tasks: a data file too.
        $need += 'AzureLocalCluster/CatchUp/Tasks.psd1'
        foreach ($name in $need) { $r.Lines | Should -Contain $name }
        @($r.Lines | Where-Object { $_ -like 'AzureLocalCluster/*' }).Count | Should -Be ($need.Count - 3)
    }
    It '--list stops with its message when a part was added to chapter 2 without --parts, and names its list' {
        Add-SecPart -Root $script:Root -Relative 'AzureLocalCluster/Flow/Added.ps1'
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match '^AzureLocalCluster/Parts\.psd1 does not name the part files as they are: run tools/build_release\.py --parts$'
    }
    It 'a part added to both modules names both lists, and no zip is made' {
        Add-SecPart -Root $script:Root
        Add-SecPart -Root $script:Root -Relative 'AzureLocalCluster/Flow/Added.ps1'
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--out', $script:Root)
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match '^HyperVNode/Parts\.psd1 and AzureLocalCluster/Parts\.psd1 do not name the part files as they are: run '
        @(Get-ChildItem -LiteralPath $script:Root -Filter '*.zip').Count | Should -Be 0
    }
    It 'without the folder of a module it stops and names the folder, for --list and for --parts' {
        [System.IO.Directory]::Delete((Join-Path $script:Root 'AzureLocalCluster'), $true)
        foreach ($argument in @('--list', '--parts')) {
            $r = Invoke-SecBuild -Root $script:Root -Arguments @($argument)
            $r.Code | Should -Not -Be 0
            $r.Text | Should -Match '^missing: the folder AzureLocalCluster$'
        }
    }
    It '--list stops with its message when a part was added without --parts' {
        Add-SecPart -Root $script:Root
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'HyperVNode/Parts\.psd1 does not name the part files as they are: run tools/build_release\.py --parts'
        $r.Lines | Should -Not -Contain 'HyperVNode/Core/Added.ps1'
    }
    It 'a build without --list stops the same way and makes no zip' {
        Add-SecPart -Root $script:Root
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--out', $script:Root)
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'run tools/build_release\.py --parts'
        @(Get-ChildItem -LiteralPath $script:Root -Filter '*.zip').Count | Should -Be 0
    }
    It 'a part that was removed without --parts stops it too' {
        Remove-Item -LiteralPath (Join-Path $script:Root 'HyperVNode/Core/Names.ps1')
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'run tools/build_release\.py --parts'
    }
    It 'a list that was edited by hand stops it' {
        $list = Join-Path $script:Root 'HyperVNode/Parts.psd1'
        [System.IO.File]::WriteAllText($list, ([System.IO.File]::ReadAllText($list) + "# a note`n"))
        (Invoke-SecBuild -Root $script:Root -Arguments @('--list')).Code | Should -Not -Be 0
    }
    It 'a list that is missing stops it' {
        Remove-Item -LiteralPath (Join-Path $script:Root 'HyperVNode/Parts.psd1')
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'run tools/build_release\.py --parts'
    }
    It '--parts then repairs it: the list names the new part, and --list works' {
        Add-SecPart -Root $script:Root
        $w = Invoke-SecBuild -Root $script:Root -Arguments @('--parts')
        $w.Code | Should -Be 0 -Because $w.Text
        $w.Text | Should -Match '^HyperVNode/Parts\.psd1: \d+ parts'
        ([System.IO.File]::ReadAllText((Join-Path $script:Root 'HyperVNode/Parts.psd1'))) | Should -Match "'Core/Added\.ps1'"
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Be 0 -Because $r.Text
        $r.Lines | Should -Contain 'HyperVNode/Core/Added.ps1'
    }
    It '--parts repairs the list of chapter 2 too: it names the new part, and --list works' {
        Add-SecPart -Root $script:Root -Relative 'AzureLocalCluster/Flow/Added.ps1'
        $w = Invoke-SecBuild -Root $script:Root -Arguments @('--parts')
        $w.Code | Should -Be 0 -Because $w.Text
        $w.Lines[1] | Should -Match '^AzureLocalCluster/Parts\.psd1: \d+ parts$'
        ([System.IO.File]::ReadAllText((Join-Path $script:Root 'AzureLocalCluster/Parts.psd1'))) | Should -Match "'Flow/Added\.ps1'"
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--list')
        $r.Code | Should -Be 0 -Because $r.Text
        $r.Lines | Should -Contain 'AzureLocalCluster/Flow/Added.ps1'
    }
    It '--parts writes the list that the module accepts: the copy loads' {
        Add-SecPart -Root $script:Root
        $null = Invoke-SecBuild -Root $script:Root -Arguments @('--parts')
        $r = Import-SecModule -Copy (Join-Path $script:Root 'HyperVNode')
        $r.Ok | Should -BeTrue -Because $r.Message
    }
    It '--parts removes a part that is gone from the list' {
        Remove-Item -LiteralPath (Join-Path $script:Root 'HyperVNode/Core/Version.ps1')
        $null = Invoke-SecBuild -Root $script:Root -Arguments @('--parts')
        ([System.IO.File]::ReadAllText((Join-Path $script:Root 'HyperVNode/Parts.psd1'))) | Should -Not -Match 'Core/Version\.ps1'
    }
    It 'the list of the project itself is written by --parts exactly as it is (the copy is unchanged by --parts)' {
        $before = [System.IO.File]::ReadAllText((Join-Path $script:Root 'HyperVNode/Parts.psd1'))
        $null = Invoke-SecBuild -Root $script:Root -Arguments @('--parts')
        [System.IO.File]::ReadAllText((Join-Path $script:Root 'HyperVNode/Parts.psd1')) | Should -BeExactly $before
    }
    It 'the list of chapter 2 of the project itself is written by --parts exactly as it is' {
        $before = [System.IO.File]::ReadAllText((Join-Path $script:Root 'AzureLocalCluster/Parts.psd1'))
        $null = Invoke-SecBuild -Root $script:Root -Arguments @('--parts')
        [System.IO.File]::ReadAllText((Join-Path $script:Root 'AzureLocalCluster/Parts.psd1')) | Should -BeExactly $before
    }
    It 'a full build of a current copy makes a zip that holds the list and the dry run page' {
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--out', $script:Root)
        $r.Code | Should -Be 0 -Because $r.Text
        $zip = @(Get-ChildItem -LiteralPath $script:Root -Filter 'HyperV-Node-Setup-*.zip')
        $zip.Count | Should -Be 1
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [System.IO.Compression.ZipFile]::OpenRead($zip[0].FullName)
        try { $names = @($archive.Entries | ForEach-Object { $_.FullName }) } finally { $archive.Dispose() }
        $names | Should -Contain 'HyperV-Node-Setup/HyperVNode/Parts.psd1'
        $names | Should -Contain 'HyperV-Node-Setup/DRY-RUN.html'
    }
    # Given a copy of the project; When a release is built, a build for the lab, and then both from a list that says LAB BUILD itself; Then the
    # lab's zip has a name of its own and differs from the release in the one line of that list, and the last two make no zip; So that a
    # build for test servers never goes out as a release; As measured by the names and the texts in both zips.
    It 'S-LAB-4: a build for the lab says it in its name and in its list, and nothing else in it differs from the release' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $texts = @{}
        foreach ($kind in 'release', 'lab') {
            $arguments = @('--out', $script:Root) + @(@{ lab = '--lab' }[$kind] | Where-Object { $_ })
            $r = Invoke-SecBuild -Root $script:Root -Arguments $arguments
            $r.Code | Should -Be 0 -Because $r.Text
            $r.Lines[0] | Should -Match (@{ release = 'Setup-[\d.]+\.zip$'; lab = 'Setup-[\d.]+-LAB\.zip$' }[$kind])
            $texts[$kind] = Get-SecZipTexts -Path $r.Lines[0]
        }
        $name = 'HyperV-Node-Setup/AzureLocalCluster/Lab/LabProofs.psd1'
        @($texts.lab.Keys | Sort-Object) | Should -Be @($texts.release.Keys | Sort-Object)
        @($texts.lab.Keys | Where-Object { $texts.lab[$_] -cne $texts.release[$_] }) | Should -Be @($name)
        $texts.release[$name] | Should -Match "(?m)^    Build = ''\r?$"
        $texts.lab[$name] | Should -BeExactly ($texts.release[$name].Replace("    Build = ''", "    Build = 'LAB BUILD'"))
        [System.IO.File]::WriteAllText((Join-Path $script:Root 'AzureLocalCluster/Lab/LabProofs.psd1'), $texts.lab[$name])
        Remove-Item -Path (Join-Path $script:Root '*.zip')
        foreach ($arguments in @('--out', $script:Root), @('--lab', '--out', $script:Root)) {
            $r = Invoke-SecBuild -Root $script:Root -Arguments $arguments
            $r.Code | Should -Not -Be 0
            $r.Text | Should -Match "LabProofs\.psd1 does not say Build = ''"
        }
        @(Get-ChildItem -LiteralPath $script:Root -Filter '*.zip').Count | Should -Be 0
    }
    It 'the zip holds chapter 2 and the update script, all under its one folder, and exactly the files of --list' {
        $listed = @((Invoke-SecBuild -Root $script:Root -Arguments @('--list')).Lines | Where-Object { $_ -notmatch '^\d+ files$' })
        $r = Invoke-SecBuild -Root $script:Root -Arguments @('--out', $script:Root)
        $r.Code | Should -Be 0 -Because $r.Text
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = @(Get-ChildItem -LiteralPath $script:Root -Filter 'HyperV-Node-Setup-*.zip')[0]
        $archive = [System.IO.Compression.ZipFile]::OpenRead($zip.FullName)
        try { $names = @($archive.Entries | ForEach-Object { $_.FullName }) } finally { $archive.Dispose() }
        foreach ($name in @('Setup-AzureLocalCluster.ps1', 'Update-HyperVNode.ps1', 'AzureLocalCluster/Parts.psd1', 'AzureLocalCluster/Steps/Step7.psd1',
                'AzureLocalCluster/Flow/Entry.ps1', 'AzureLocalCluster/AzureLocalCluster.psm1')) { $names | Should -Contain "HyperV-Node-Setup/$name" }
        @($names | Sort-Object) | Should -Be @($listed | ForEach-Object { "HyperV-Node-Setup/$_" } | Sort-Object)
    }
}
