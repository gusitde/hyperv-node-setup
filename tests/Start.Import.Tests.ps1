# Helper I of the first page (HyperVNode/Start/Import.ps1): what the folder of an earlier install of the wizard saved is brought into
# this folder. The scenarios S-IMPORT-1 to S-IMPORT-8, one case each, named after its id. Given is the set-up, When the action, Then
# and As measured by the assertions. The two folders are real folders in the temp folder. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The files of a folder with their SHA-256, as lines "name=hash" in name order.
    function global:Get-HVImpState {
        param([string]$Root)
        return @([System.IO.Directory]::GetFiles($Root) | Sort-Object | ForEach-Object {
                "$([System.IO.Path]::GetFileName($_))=$((Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash)" })
    }
    # Writes files into a folder, each with a content that names it and $Mark.
    function global:Add-HVImpFiles {
        param([string]$Root, [string[]]$Names, [string]$Mark)
        $null = [System.IO.Directory]::CreateDirectory($Root)
        foreach ($name in $Names) { [System.IO.File]::WriteAllText((Join-Path $Root $name), "$Mark`: $name") }
    }
}
AfterAll {
    Close-DetailLog
    Remove-Item -Path function:global:Get-HVImpState, function:global:Add-HVImpFiles -ErrorAction SilentlyContinue
    Remove-Variable -Name HVImpTop, HVImpRoot, HVImpOld, HVImpPick, HVImpOpen, HVImpPlace -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The first page: helper I, the import of what an earlier install saved' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
        $global:HVImpTop = Join-Path ([System.IO.Path]::GetTempPath()) ('hvimp-' + [guid]::NewGuid().ToString('N'))
        $global:HVImpRoot = Join-Path $global:HVImpTop 'new folder'
        $global:HVImpOld = Join-Path $global:HVImpTop 'earlier install'
        $script:Saved = @('HyperV-Node.answers.json', 'HyperV-Node.phases.json', 'HyperV-Node.moves.json', 'HyperV-Node.scan.json',
            'HyperV-Node.report.html', 'HyperV-Node_20260131-101500.log', 'HyperV-Node_20260131-101500.detail.log')
        $script:NotTaken = @('HyperV-Node.example.json', 'HyperV-Node-support_20260131-111500.zip', 'site-settings.json', 'Setup-HyperVNode.ps1')
        Add-HVImpFiles -Root $global:HVImpOld -Names ($script:Saved + $script:NotTaken) -Mark 'the earlier install'
        Add-HVImpFiles -Root $global:HVImpRoot -Names @('HyperV-Node.example.json', 'Setup-HyperVNode.ps1') -Mark 'the new version'
        $global:HVImpPick = $global:HVImpOld
        $global:HVImpOpen = @()
        $global:HVImpPlace = ''
        Mock Get-ScriptFolder { $global:HVImpRoot }
        Mock Show-FolderDialog { $global:HVImpPick }
        Mock Get-OpenFolderWriters { $global:HVImpOpen }
        Mock Get-FolderPlaceProblem { $global:HVImpPlace }
    }
    AfterEach { if (Test-Path -LiteralPath $global:HVImpTop) { [System.IO.Directory]::Delete($global:HVImpTop, $true) } }

    It 'S-IMPORT-1: the folder is chosen in the folder window; after a yes its saved files are in this folder, and it is not changed' {
        $before = @(Get-HVImpState -Root $global:HVImpOld)
        Set-HVAnswers @('y')
        Invoke-ImportEntry -Cfg @{} | Should -Be 11
        foreach ($name in $script:Saved) { [System.IO.File]::ReadAllText((Join-Path $global:HVImpRoot $name)) | Should -Be "the earlier install: $name" }
        foreach ($name in @('HyperV-Node-support_20260131-111500.zip', 'site-settings.json')) {
            [System.IO.File]::Exists((Join-Path $global:HVImpRoot $name)) | Should -BeFalse
        }
        foreach ($name in @('HyperV-Node.example.json', 'Setup-HyperVNode.ps1')) {
            [System.IO.File]::ReadAllText((Join-Path $global:HVImpRoot $name)) | Should -Be "the new version: $name"
        }
        @(Get-HVImpState -Root $global:HVImpOld) | Should -Be $before
        $held = '^INFO .+earlier install holds 7 file\(s\) that a wizard saved: .*HyperV-Node\.phases\.json.*, and 2 log file\(s\)\.$'
        @(Get-HVLineMatch $held).Count | Should -Be 1
        @(Get-HVConsoleMatch 'Take what the wizard saved in .+earlier install into this folder\?').Count | Should -Be 1
        @(Get-HVLineMatch '^OK 7 file\(s\) are in this folder now, each the same as in .+earlier install \(SHA-256\)\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO The wizard ends now\. Start it again').Count | Should -Be 1
    }

    It 'S-IMPORT-2: a no changes nothing' {
        $before = @(Get-HVImpState -Root $global:HVImpRoot)
        Set-HVAnswers @('n')
        Invoke-ImportEntry -Cfg @{} | Should -Be 2
        @(Get-HVLineMatch '^INFO You said no: nothing was changed\.$').Count | Should -Be 1
        @(Get-HVImpState -Root $global:HVImpRoot) | Should -Be $before
    }

    It 'S-IMPORT-3: saved files of its own with another content: the import is refused; the same content is left as it is' {
        Add-HVImpFiles -Root $global:HVImpRoot -Names @('HyperV-Node.answers.json') -Mark 'another install'
        $before = @(Get-HVImpState -Root $global:HVImpRoot)
        Invoke-ImportEntry -Cfg @{} | Should -Be 1
        $said = '^FAIL Nothing was changed: this folder has saved files of its own with another content \(HyperV-Node\.answers\.json\): '
        @(Get-HVLineMatch $said).Count | Should -Be 1
        @(Get-HVConsoleMatch 'Take what the wizard saved').Count | Should -Be 0
        @(Get-HVImpState -Root $global:HVImpRoot) | Should -Be $before
        Add-HVImpFiles -Root $global:HVImpRoot -Names @('HyperV-Node.answers.json') -Mark 'the earlier install'
        Set-HVAnswers @('y')
        Invoke-ImportEntry -Cfg @{} | Should -Be 11
        @(Get-HVLineMatch '^OK 6 file\(s\) are in this folder now').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO Not taken, because this folder holds them already: HyperV-Node\.answers\.json$').Count | Should -Be 1
    }

    It 'S-IMPORT-4: a folder that is not there, this folder itself, or a folder with nothing saved is refused before any question' {
        $global:HVImpPick = Join-Path $global:HVImpTop 'nowhere'
        Invoke-ImportEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: there is no folder ').Count | Should -Be 1
        $global:HVImpPick = $global:HVImpRoot
        Invoke-ImportEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: that is the folder this wizard runs from\.$').Count | Should -Be 1
        $empty = Join-Path $global:HVImpTop 'empty'
        Add-HVImpFiles -Root $empty -Names @('Setup-HyperVNode.ps1', 'HyperV-Node.example.json') -Mark 'a folder never used'
        $global:HVImpPick = $empty
        Invoke-ImportEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: .+empty holds nothing that a wizard saved ').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Take what the wizard saved').Count | Should -Be 0
    }

    It 'S-IMPORT-5: no folder window and no typed path: nothing is changed; a typed path is taken as the window is' {
        $global:HVImpPick = ''
        Set-HVAnswers @('')
        Invoke-ImportEntry -Cfg @{} | Should -Be 2
        @(Get-HVLineMatch '^INFO No folder was named: nothing was changed\.$').Count | Should -Be 1
        Set-HVAnswers @("`"$($global:HVImpOld)\`"", 'y')
        Invoke-ImportEntry -Cfg @{} | Should -Be 11
        [System.IO.File]::ReadAllText((Join-Path $global:HVImpRoot 'HyperV-Node.phases.json')) | Should -Be 'the earlier install: HyperV-Node.phases.json'
    }

    It 'S-IMPORT-6: a folder that others than administrators can change, or one on a file share, gives nothing' {
        $before = @(Get-HVImpState -Root $global:HVImpRoot)
        $global:HVImpOpen = @('CORP\bob may write to the folder itself')
        Invoke-ImportEntry -Cfg @{} | Should -Be 1
        $said = '^FAIL Nothing was changed: accounts other than the administrators can change .+earlier install \(CORP\\bob may write to the folder itself\): '
        @(Get-HVLineMatch $said).Count | Should -Be 1
        $global:HVImpOpen = @()
        $global:HVImpPlace = 'is on a file share'
        Invoke-ImportEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: .+earlier install is on a file share: what is saved there is not taken\.').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Take what the wizard saved').Count | Should -Be 0
        @(Get-HVImpState -Root $global:HVImpRoot) | Should -Be $before
    }

    It 'S-IMPORT-8: a settings file of your own with its usual name is not taken, is named, and is no clash' {
        Add-HVImpFiles -Root $global:HVImpOld -Names @('HyperV-Node.json') -Mark 'the settings of the earlier install'
        Add-HVImpFiles -Root $global:HVImpRoot -Names @('HyperV-Node.json') -Mark 'the settings of the new folder'
        @(Get-ImportNames -Folder $global:HVImpOld) | Should -Not -Contain 'HyperV-Node.json'
        @(Get-ImportClash -Folder $global:HVImpOld -Root $global:HVImpRoot).Count | Should -Be 0
        Set-HVAnswers @('y')
        Invoke-ImportEntry -Cfg @{} | Should -Be 11
        $said = '^INFO It also holds HyperV-Node\.json, a settings file of your own: that one is not taken\. Copy it yourself '
        @(Get-HVLineMatch $said).Count | Should -Be 1
        @(Get-HVLineMatch '^OK 7 file\(s\) are in this folder now').Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $global:HVImpRoot 'HyperV-Node.json')) | Should -Be 'the settings of the new folder: HyperV-Node.json'
        [System.IO.File]::ReadAllText((Join-Path $global:HVImpOld 'HyperV-Node.json')) | Should -Be 'the settings of the earlier install: HyperV-Node.json'
        $only = Join-Path $global:HVImpTop 'only settings'
        Add-HVImpFiles -Root $only -Names @('HyperV-Node.json', 'Setup-HyperVNode.ps1') -Mark 'a folder never run'
        $global:HVImpPick = $only
        Invoke-ImportEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: .+only settings holds nothing that a wizard saved ').Count | Should -Be 1
    }

    It 'S-IMPORT-7: the first page offers I, and ends at once when the files are in this folder' {
        Set-HVAnswers @('I', 'y')
        Invoke-FirstPage -Cfg @{ Source = 'x' } | Should -Be 11
        @(Get-HVConsoleMatch 'I\) Import: bring what an earlier install saved into this folder \(its folder is not changed\)').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Enter = back to the first page').Count | Should -Be 0
    }
}
