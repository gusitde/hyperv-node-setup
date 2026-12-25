# The list of the files next to the script in the guide (chapter 14): every file that the wizard keeps there under a name of its own has
# a row. Steps 16 and 17 and the catch-up had none. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The names of files next to the script that the code of a folder names, without the lines of its comments.
    function script:Get-GuideFileNames {
        param([string]$Folder)
        foreach ($file in [System.IO.Directory]::GetFiles((Join-Path $global:HVRoot $Folder), '*.ps1', [System.IO.SearchOption]::AllDirectories)) {
            foreach ($line in [System.IO.File]::ReadAllLines($file)) {
                if ($line -match '^\s*#') { continue }
                foreach ($m in [regex]::Matches($line, 'HyperV-Node\.[a-z][a-z-]*\.(json|html|csv|txt)(\.bak)?')) { $m.Value }
            }
        }
    }
    # The names in the first column of the table of chapter 14.
    function script:Get-GuideFileRows {
        foreach ($line in [System.IO.File]::ReadAllLines((Join-Path $global:HVRoot 'source/guide/14-the-files-next-to-the-script.md'))) {
            if (-not $line.StartsWith('| `')) { continue }
            foreach ($m in [regex]::Matches($line.Split('|')[1], '`([^`]+)`')) { $m.Groups[1].Value }
        }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The guide: the files next to the script' {
    # S-FILES-1 The guide's list of the files next to the script names every file that the wizard keeps there.
    #   Given   the code of both chapters, and the table of chapter 14 of the guide,
    #   When    every name of a file next to the script that the code names is looked for in the first column of the table,
    #   Then    each has a row; the only one without a row is the example of the settings, which comes with the kit and is never written,
    #   So that a person who finds a file next to the script can read what it is, and whether it has to stay,
    #   As measured by the names that have no row.
    It 'S-FILES-1: every file that the wizard keeps next to the script has a row in chapter 14 of the guide' {
        $names = @('HyperVNode', 'AzureLocalCluster' | ForEach-Object { Get-GuideFileNames -Folder $_ } | Sort-Object -Unique)
        $rows = @(Get-GuideFileRows)
        $names.Count | Should -BeGreaterThan 20
        $rows.Count | Should -BeGreaterThan 30
        @($names | Where-Object { $rows -cnotcontains $_ }) -join ', ' | Should -BeExactly 'HyperV-Node.example.json'
    }
}
