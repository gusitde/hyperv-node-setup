# Helper U of the first page (HyperVNode/Start/Update.ps1): a newer version of the wizard is put into this folder from its release
# zip. The scenarios S-UPDATE-8 to S-UPDATE-12, S-UPDATE-15 and S-UPDATE-16, one case each, named after its id. The folder and the zip are real files in the
# temp folder; the zip holds the update script of the repository, which runs in a PowerShell of its own. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $global:HVUpdScript = Join-Path $global:HVRoot 'Update-HyperVNode.ps1'
    # A folder of the wizard of one version, marked with $Mark; with -Script it holds what a release zip holds besides: the update
    # script and chapter 2 (the list of parts of its folder AzureLocalCluster), without which the update script does not start.
    function global:New-HVUpdFolder {
        param([string]$Root, [string]$Version, [string]$Mark, [switch]$Script)
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $Root 'HyperVNode\Core'))
        if ($Version) { [System.IO.File]::WriteAllText((Join-Path $Root 'HyperVNode\Core\Version.ps1'), "`$script:ScriptVersion = '$Version'`r`n") }
        [System.IO.File]::WriteAllText((Join-Path $Root 'Setup-HyperVNode.ps1'), "# the launcher of $Mark`r`n")
        if (-not $Script) { return }
        [System.IO.File]::Copy($global:HVUpdScript, (Join-Path $Root 'Update-HyperVNode.ps1'))
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $Root 'AzureLocalCluster'))
        [System.IO.File]::WriteAllText((Join-Path $Root 'AzureLocalCluster\Parts.psd1'), "@{ Parts = @() } # chapter 2 of $Mark`r`n")
    }
    # A release zip of one version in the temp folder of the test: the one folder HyperV-Node-Setup with its files. Returns its path.
    function global:New-HVUpdZip {
        param([string]$Version, [string]$Mark = 'the zip', [bool]$Script = $true)
        $source = Join-Path $global:HVUpdTop "zip-$Version-$([guid]::NewGuid().ToString('N'))\HyperV-Node-Setup"
        New-HVUpdFolder -Root $source -Version $Version -Mark $Mark -Script:$Script
        $zip = "$(Split-Path -Parent $source).zip"
        [System.IO.Compression.ZipFile]::CreateFromDirectory($source, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $true)
        return $zip
    }
}
AfterAll {
    Close-DetailLog
    Remove-Item -Path function:global:New-HVUpdFolder, function:global:New-HVUpdZip -ErrorAction SilentlyContinue
    Remove-Variable -Name HVUpdScript, HVUpdTop, HVUpdRoot, HVUpdZip -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The first page: helper U, the update of the wizard from a zip' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
        $global:HVUpdTop = Join-Path ([System.IO.Path]::GetTempPath()) ('hvupdu-' + [guid]::NewGuid().ToString('N'))
        $global:HVUpdRoot = Join-Path $global:HVUpdTop 'in use'
        New-HVUpdFolder -Root $global:HVUpdRoot -Version '2.0.0' -Mark 'the version in use'
        foreach ($name in @('HyperV-Node.answers.json', 'HyperV-Node.phases.json')) {
            [System.IO.File]::WriteAllText((Join-Path $global:HVUpdRoot $name), "saved: $name")
        }
        $global:HVUpdZip = ''
        Mock Get-ScriptFolder { $global:HVUpdRoot }
        Mock Show-FileDialog { $global:HVUpdZip }
    }
    AfterEach { if (Test-Path -LiteralPath $global:HVUpdTop) { [System.IO.Directory]::Delete($global:HVUpdTop, $true) } }

    It 'S-UPDATE-8: the zip is chosen in the file window; after a yes the folder holds its version, and what was saved stays' {
        $global:HVUpdZip = New-HVUpdZip -Version '99.1.0'
        $hash = (Get-FileHash -LiteralPath $global:HVUpdZip -Algorithm SHA256).Hash
        Set-HVAnswers @('y')
        Invoke-UpdateEntry -Cfg @{} | Should -Be 11
        @(Get-HVLineMatch "^INFO The zip .+ holds version 99\.1\.0\. This folder \(.+in use\) holds version ").Count | Should -Be 1
        @(Get-HVLineMatch "^INFO SHA-256 of the zip: $hash$").Count | Should -Be 1
        @(Get-HVConsoleMatch 'Put version 99\.1\.0 into this folder\?').Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $global:HVUpdRoot 'Setup-HyperVNode.ps1')) | Should -Match 'the launcher of the zip'
        [System.IO.File]::ReadAllText((Join-Path $global:HVUpdRoot 'HyperVNode\Core\Version.ps1')) | Should -Match "'99\.1\.0'"
        foreach ($name in @('HyperV-Node.answers.json', 'HyperV-Node.phases.json')) {
            [System.IO.File]::ReadAllText((Join-Path $global:HVUpdRoot $name)) | Should -Be "saved: $name"
        }
        @(Get-HVLineMatch '^OK .+ holds version 99\.1\.0 now: 4 file\(s\) of the wizard, each the same as in this folder').Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $global:HVUpdRoot 'AzureLocalCluster\Parts.psd1')) | Should -Match 'chapter 2 of the zip'
        @(Get-HVLineMatch '^OK This folder holds version 99\.1\.0 now\. This window still runs version ').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO The wizard ends now\. Start it again').Count | Should -Be 1
        @(Get-ChildItem -LiteralPath $global:HVUpdTop -Directory | Where-Object { $_.Name -like 'in use.before-99.1.0-*' }).Count | Should -Be 1
        @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter 'HyperVNode-update-*').Count | Should -Be 0
    }

    It 'S-UPDATE-9: a no changes nothing' {
        $global:HVUpdZip = New-HVUpdZip -Version '99.1.0'
        Set-HVAnswers @('n')
        Invoke-UpdateEntry -Cfg @{} | Should -Be 2
        @(Get-HVLineMatch '^INFO You said no: nothing was changed\.$').Count | Should -Be 1
        [System.IO.File]::ReadAllText((Join-Path $global:HVUpdRoot 'Setup-HyperVNode.ps1')) | Should -Match 'the launcher of the version in use'
        @(Get-ChildItem -LiteralPath $global:HVUpdTop -Directory | Where-Object { $_.Name -like 'in use.before-*' }).Count | Should -Be 0
    }

    It 'S-UPDATE-10: a zip that is no release zip, an older one, or one without the update script is refused before any question' {
        $global:HVUpdZip = New-HVUpdZip -Version ''
        Invoke-UpdateEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: it is not a release zip of the wizard ').Count | Should -Be 1
        $global:HVUpdZip = New-HVUpdZip -Version '0.9.0'
        Invoke-UpdateEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: the zip holds version 0\.9\.0, which is older than this one ').Count | Should -Be 1
        $global:HVUpdZip = New-HVUpdZip -Version '99.1.0' -Script $false
        Invoke-UpdateEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: it holds version 99\.1\.0 without Update-HyperVNode\.ps1 ').Count | Should -Be 1
        $global:HVUpdZip = Join-Path $global:HVUpdTop 'not-a-zip.zip'
        [System.IO.File]::WriteAllText($global:HVUpdZip, 'this is no zip')
        Invoke-UpdateEntry -Cfg @{} | Should -Be 1
        @(Get-HVLineMatch '^FAIL Nothing was changed: it could not be read as a zip ').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Put version').Count | Should -Be 0
        [System.IO.File]::ReadAllText((Join-Path $global:HVUpdRoot 'Setup-HyperVNode.ps1')) | Should -Match 'the launcher of the version in use'
    }

    It 'S-UPDATE-11: no file window and no typed path: nothing is changed; a typed path is taken as the window is' {
        Set-HVAnswers @('')
        Invoke-UpdateEntry -Cfg @{} | Should -Be 2
        @(Get-HVLineMatch '^INFO No zip was named: nothing was changed\.$').Count | Should -Be 1
        $typed = New-HVUpdZip -Version '99.2.0'
        Set-HVAnswers @("`"$typed`"", 'y')
        Invoke-UpdateEntry -Cfg @{} | Should -Be 11
        [System.IO.File]::ReadAllText((Join-Path $global:HVUpdRoot 'HyperVNode\Core\Version.ps1')) | Should -Match "'99\.2\.0'"
    }

    It 'S-UPDATE-15: the update script is run by a console PowerShell, also when the window is of another program' {
        $console = Join-Path $PSHOME 'powershell.exe'
        $windows = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
        Get-UpdateShell -Own $windows | Should -Be $windows
        Get-UpdateShell -Own 'C:\Tools\PowerShell\7\PWSH.EXE' | Should -Be 'C:\Tools\PowerShell\7\PWSH.EXE'
        Get-UpdateShell -Own 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell_ise.exe' | Should -Be $console
        Get-UpdateShell -Own 'C:\Tools\Editor\Code.exe' | Should -Be $console
        Get-UpdateShell -Own '' | Should -Be $console
        [System.IO.Path]::GetFileName((Get-UpdateShell)) | Should -BeIn @('powershell.exe', 'pwsh.exe')
    }

    It 'S-UPDATE-16: an update script that ends without an error and leaves the old version is a FAIL, not an update' {
        $global:HVUpdZip = New-HVUpdZip -Version '99.1.0'
        Mock Invoke-UpdateFromZip { 0 }
        Set-HVAnswers @('y')
        Invoke-UpdateEntry -Cfg @{} | Should -Be 1
        $said = "^FAIL The update script ended without an error, but this folder holds version '2\.0\.0', not 99\.1\.0: nothing more is done\.$"
        @(Get-HVLineMatch $said).Count | Should -Be 1
        @(Get-HVLineMatch '^OK This folder holds version').Count | Should -Be 0
        Get-UpdateFolderVersion -Root $global:HVUpdRoot | Should -Be '2.0.0'
        Get-UpdateFolderVersion -Root (Join-Path $global:HVUpdTop 'nowhere') | Should -Be ''
    }

    It 'S-UPDATE-12: the first page offers U, and ends at once when the folder holds the new version' {
        $global:HVUpdZip = New-HVUpdZip -Version '99.1.0'
        Set-HVAnswers @('U', 'y')
        Invoke-FirstPage -Cfg @{ Source = 'x' } | Should -Be 11
        @(Get-HVConsoleMatch 'U\) Update: put a newer version of the wizard into this folder \(what you have done stays\)').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Enter = back to the first page').Count | Should -Be 0
    }
}
