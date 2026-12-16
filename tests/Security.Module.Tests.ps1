# Security: the module loads only the parts that Parts.psd1 names. Every test works on a COPY of the module folder in a
# temp folder, never on the project. A copy that is complete loads; a copy with a part missing, a script added (in a new sub folder, next to
# a part, anywhere), or without the list does not load, says why, and the added script did NOT run. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $script:Planted = '$global:HVPlantedRan = "planted code ran"'
    function script:Add-SecFile {
        param([string]$Copy, [string]$Relative, [string]$Text = $script:Planted)
        $path = Join-Path $Copy $Relative
        $null = [System.IO.Directory]::CreateDirectory((Split-Path -Parent $path))
        [System.IO.File]::WriteAllText($path, $Text)
        return $path
    }
}
AfterAll { Remove-Variable -Name HVPlantedRan -Scope Global -ErrorAction SilentlyContinue }

Describe 'The module of a complete copy' {
    BeforeEach { $script:Copy = New-SecModuleCopy; $global:HVPlantedRan = $null }
    AfterEach { Remove-SecModuleCopy -Copy $script:Copy }

    It 'loads and exports only Start-HyperVNode' {
        $r = Import-SecModule -Copy $script:Copy
        $r.Message | Should -Be ''
        $r.Ok | Should -BeTrue
        @($r.Exports) | Should -Be @('Start-HyperVNode')
    }
    It 'is not the project: the copy lives in the temp folder' {
        $script:Copy | Should -Not -Be (Join-Path $global:HVSecProject 'HyperVNode')
        $script:Copy | Should -BeLike ([System.IO.Path]::GetTempPath() + '*')
    }
    It 'does not mind a file that is no script: <Name>' -ForEach @(@{ Name = 'notes.txt' }, @{ Name = 'x.ps1x' }, @{ Name = 'Core/readme.md' },
        @{ Name = 'Core/Names.ps1.bak' }, @{ Name = 'new/x.ps1.txt' }, @{ Name = 'data.json' }, @{ Name = 'a.psm1' }) {
        $null = Add-SecFile -Copy $script:Copy -Relative $Name
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeTrue -Because $r.Message
        @($r.Exports) | Should -Be @('Start-HyperVNode')
        $global:HVPlantedRan | Should -BeNullOrEmpty
    }
}

Describe 'A copy with a part removed does not load' {
    BeforeEach { $script:Copy = New-SecModuleCopy; $global:HVPlantedRan = $null }
    AfterEach { Remove-SecModuleCopy -Copy $script:Copy }

    It 'without <Part>: it throws, names the part, says that nothing was run and loads nothing' -ForEach @(
        @{ Part = 'Core/Names.ps1' }, @{ Part = 'Core/Console.ps1' }, @{ Part = 'Cluster/Directory.ps1' }, @{ Part = 'Start/Folder.ps1' }
        @{ Part = 'Wizard/Wizard.ps1' }) {
        $path = Join-Path $script:Copy $Part
        if (-not (Test-Path -LiteralPath $path)) { Set-ItResult -Skipped -Because "$Part is not a part of this version"; return }
        Remove-Item -LiteralPath $path
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match ([regex]::Escape("missing: $Part"))
        $r.Message | Should -Match 'Nothing was run\.$'
        @($r.Exports).Count | Should -Be 0
    }
    It 'without two parts: both are named' {
        Remove-Item -LiteralPath (Join-Path $script:Copy 'Core/Names.ps1')
        Remove-Item -LiteralPath (Join-Path $script:Copy 'Core/Console.ps1')
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match 'missing: Core/Console\.ps1, Core/Names\.ps1'
    }
    It 'without a whole folder: every part in it is named' {
        Remove-Item -LiteralPath (Join-Path $script:Copy 'Cluster') -Recurse
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match 'missing: Cluster/ClusterAnswer\.ps1, Cluster/Commands\.ps1, Cluster/Directory\.ps1'
    }
}

Describe 'A copy with an added script does not load, and the script does not run' {
    BeforeEach { $script:Copy = New-SecModuleCopy; $global:HVPlantedRan = $null }
    AfterEach { Remove-SecModuleCopy -Copy $script:Copy }

    It 'a script at <Where> is named and did not run' -ForEach @(
        @{ Where = 'a new sub folder'; Relative = 'zz-new/anything.ps1'; Named = 'zz-new/anything.ps1' }
        @{ Where = 'a part of the same folder'; Relative = 'Core/Extra.ps1'; Named = 'Core/Extra.ps1' }
        @{ Where = 'the module folder itself'; Relative = 'evil.ps1'; Named = 'evil.ps1' }
        @{ Where = 'a deep sub folder'; Relative = 'a/b/c/d/e.ps1'; Named = 'a/b/c/d/e.ps1' }
        @{ Where = 'a folder with a space in its name'; Relative = 'My Folder/x y.ps1'; Named = 'My Folder/x y.ps1' }
        @{ Where = 'a name in capitals'; Relative = 'Core/EVIL.PS1'; Named = 'Core/EVIL.PS1' }
    ) {
        $null = Add-SecFile -Copy $script:Copy -Relative $Relative
        $r = Import-SecModule -Copy $script:Copy
        $global:HVPlantedRan | Should -BeNullOrEmpty -Because 'the planted script must never run'
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match 'not a part of the wizard'
        $r.Message | Should -Match ([regex]::Escape($Named))
        $r.Message | Should -Match 'Nothing was run\.$'
    }
    It 'a script that is hidden (a name with a leading dot) is never run either' {
        $null = Add-SecFile -Copy $script:Copy -Relative 'Core/.hidden.ps1'
        $null = Import-SecModule -Copy $script:Copy
        $global:HVPlantedRan | Should -BeNullOrEmpty
    }
    It 'a hidden script at <Where> is named too, and the module does not load' -ForEach @(
        @{ Where = 'a part folder (a name with a leading dot)'; Relative = 'Core/.hidden.ps1' }
        @{ Where = 'a hidden folder'; Relative = '.hid/x.ps1' }
        @{ Where = 'the module folder, marked hidden'; Relative = 'marked.ps1'; Mark = $true }
    ) {
        $path = Add-SecFile -Copy $script:Copy -Relative $Relative
        if ($Mark) { [System.IO.File]::SetAttributes($path, [System.IO.FileAttributes]::Hidden) }
        $r = Import-SecModule -Copy $script:Copy
        $global:HVPlantedRan | Should -BeNullOrEmpty
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match ('not a part of the wizard: ' + [regex]::Escape($Relative))
        $r.Message | Should -Match 'Nothing was run\.$'
    }
    It 'two added scripts are both named' {
        $null = Add-SecFile -Copy $script:Copy -Relative 'one/a.ps1'
        $null = Add-SecFile -Copy $script:Copy -Relative 'two/b.ps1'
        $r = Import-SecModule -Copy $script:Copy
        $r.Message | Should -Match 'not a part of the wizard: one/a\.ps1, two/b\.ps1'
    }
    It 'a part that is missing and a script that was added: both are said' {
        Remove-Item -LiteralPath (Join-Path $script:Copy 'Core/Names.ps1')
        $null = Add-SecFile -Copy $script:Copy -Relative 'zz/a.ps1'
        $r = Import-SecModule -Copy $script:Copy
        $r.Message | Should -Match 'missing: Core/Names\.ps1; not a part of the wizard: zz/a\.ps1'
    }
}

Describe 'A copy without a good list does not load' {
    BeforeEach { $script:Copy = New-SecModuleCopy; $global:HVPlantedRan = $null }
    AfterEach { Remove-SecModuleCopy -Copy $script:Copy }

    It 'without Parts.psd1 it says that the list is missing' {
        Remove-Item -LiteralPath (Join-Path $script:Copy 'Parts.psd1')
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match 'the list of its parts \(HyperVNode\\Parts\.psd1\) is missing'
    }
    It 'without Parts.psd1 and with an added script: the list is what is said, and the script did not run' {
        Remove-Item -LiteralPath (Join-Path $script:Copy 'Parts.psd1')
        $null = Add-SecFile -Copy $script:Copy -Relative 'zz/a.ps1'
        $r = Import-SecModule -Copy $script:Copy
        $r.Message | Should -Match 'is missing'
        $global:HVPlantedRan | Should -BeNullOrEmpty
    }
    It 'a list that names a script outside the folder (<Entry>) is refused as a missing part, and the script did not run' -ForEach @(
        @{ Entry = '../outside.ps1' }, @{ Entry = 'Core/../../outside.ps1' }, @{ Entry = 'C:/outside.ps1' }) {
        $outside = Join-Path (Split-Path -Parent $script:Copy) 'outside.ps1'
        [System.IO.File]::WriteAllText($outside, $script:Planted)
        $list = Join-Path $script:Copy 'Parts.psd1'
        # The list has the line ends of the checkout (LF, or CR LF on Windows): the entry is added with the same ones.
        $text = [System.IO.File]::ReadAllText($list)
        $end = "`n"
        if ($text.Contains("`r`n")) { $end = "`r`n" }
        $head = '    Parts = @(' + $end
        $text.Contains($head) | Should -BeTrue -Because 'the entry must really be in the list that is loaded'
        [System.IO.File]::WriteAllText($list, $text.Replace($head, "$head        '$Entry',$end"))
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match 'missing: '
        $global:HVPlantedRan | Should -BeNullOrEmpty
    }
    It 'a list that holds a command is not run: Import-PowerShellDataFile refuses it' {
        $list = Join-Path $script:Copy 'Parts.psd1'
        [System.IO.File]::WriteAllText($list, "@{ Parts = @( (Set-Variable -Name HVPlantedRan -Scope Global -Value 'list ran') ) }`n")
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeFalse
        $global:HVPlantedRan | Should -BeNullOrEmpty
    }
    It 'an empty list: every part is then a script that was added' {
        [System.IO.File]::WriteAllText((Join-Path $script:Copy 'Parts.psd1'), "@{ Parts = @() }`n")
        $r = Import-SecModule -Copy $script:Copy
        $r.Ok | Should -BeFalse
        $r.Message | Should -Match 'not a part of the wizard: '
        $r.Message | Should -Match 'Core/Names\.ps1'
    }
}

Describe 'Parts.psd1 of the project' {
    BeforeAll {
        $script:Module = Join-Path $global:HVSecProject 'HyperVNode'
        $script:Listed = @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:Module 'Parts.psd1')).Parts)
        $found = Get-ChildItem -LiteralPath $script:Module -Recurse -File | Where-Object { $_.Extension -eq '.ps1' }
        $script:OnDisk = @($found | ForEach-Object { $_.FullName.Substring($script:Module.Length + 1).Replace('\', '/') })
    }

    It 'names exactly the part files that are on disk' {
        @($script:Listed | Sort-Object) | Should -Be @($script:OnDisk | Sort-Object)
        $script:Listed.Count | Should -BeGreaterThan 80
    }
    It 'names no part twice' { @($script:Listed | Select-Object -Unique).Count | Should -Be $script:Listed.Count }
    It 'names only relative paths of .ps1 files inside the folder' {
        @($script:Listed | Where-Object { $_ -match '\.\.|^[/\\]|:|\\' -or $_ -notmatch '\.ps1$' }).Count | Should -Be 0
    }
    It 'is written in sorted order, as tools/build_release.py writes it' {
        @($script:Listed) | Should -Be @($script:Listed | Sort-Object { $_ } -CaseSensitive)
    }
}

Describe 'Parts.psd1 of chapter 2 (the folder AzureLocalCluster) of the project' {
    BeforeAll {
        $script:Module = Join-Path $global:HVSecProject 'AzureLocalCluster'
        $script:Listed = @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:Module 'Parts.psd1')).Parts)
        $found = Get-ChildItem -LiteralPath $script:Module -Recurse -File -Force | Where-Object { $_.Extension -eq '.ps1' }
        $script:OnDisk = @($found | ForEach-Object { $_.FullName.Substring($script:Module.Length + 1).Replace('\', '/') })
    }

    It 'names exactly the part files that are on disk, each once' {
        @($script:Listed | Sort-Object) | Should -Be @($script:OnDisk | Sort-Object)
        @($script:Listed | Select-Object -Unique).Count | Should -Be $script:Listed.Count
        $script:Listed.Count | Should -BeGreaterThan 4
    }
    It 'names only relative paths of .ps1 files inside the folder, in sorted order, as tools/build_release.py writes it' {
        @($script:Listed | Where-Object { $_ -match '\.\.|^[/\\]|:|\\' -or $_ -notmatch '\.ps1$' }).Count | Should -Be 0
        @($script:Listed) | Should -Be @($script:Listed | Sort-Object { $_ } -CaseSensitive)
    }
}
