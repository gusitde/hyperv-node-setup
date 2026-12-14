# The update of a folder of the wizard from a fresh folder of a newer version (Update-HyperVNode.ps1): the scenarios S-UPDATE-1 to
# S-UPDATE-7, one case each, named after its id. Given is the set-up, When the action, Then and As measured by the assertions. The
# folders are real folders in the temp folder, and the script runs in a PowerShell of its own, as an operator starts it.
# Fictional names only. ASCII only.

BeforeAll {
    $script:Exe = (Get-Process -Id $PID).Path
    $script:Script = Join-Path (Split-Path -Parent $PSScriptRoot) 'Update-HyperVNode.ps1'
    # A folder of the wizard of one version: its launcher, two pages and two parts, each marked with $Mark.
    function New-HVUpdKit {
        param([string]$Root, [string]$Version, [string]$Mark, [switch]$Fresh)
        foreach ($sub in @('HyperVNode\Core', 'HyperVNode\Move')) { $null = [System.IO.Directory]::CreateDirectory((Join-Path $Root $sub)) }
        [System.IO.File]::WriteAllText((Join-Path $Root 'HyperVNode\Core\Version.ps1'), "`$script:ScriptVersion = '$Version'`r`n")
        [System.IO.File]::WriteAllText((Join-Path $Root 'HyperVNode\Move\Part.ps1'), "# a part of $Mark`r`n")
        [System.IO.File]::WriteAllText((Join-Path $Root 'Setup-HyperVNode.ps1'), "# the launcher of $Mark`r`n")
        [System.IO.File]::WriteAllText((Join-Path $Root 'HyperV-Node.example.json'), "{ `"of`": `"$Mark`" }")
        [System.IO.File]::WriteAllText((Join-Path $Root 'GUIDE.html'), "<p>$Mark</p>")
        if ($Fresh) { [System.IO.File]::Copy($script:Script, (Join-Path $Root 'Update-HyperVNode.ps1')) }
    }
    # What a wizard that ran in the folder left there, a file of the operator, and a part that a newer version no longer has.
    function Add-HVUpdUsed {
        param([string]$Root)
        $saved = @('HyperV-Node.answers.json', 'HyperV-Node.phases.json', 'HyperV-Node.moves.json', 'HyperV-Node.scan.json',
            'HyperV-Node.report.html', 'HyperV-Node_20260131-101500.log', 'site-settings.json')
        foreach ($name in $saved) { [System.IO.File]::WriteAllText((Join-Path $Root $name), "saved: $name, phases 1 to 4 done") }
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $Root 'HyperVNode\Gone'))
        [System.IO.File]::WriteAllText((Join-Path $Root 'HyperVNode\Gone\Old.ps1'), '# a part of an older version')
        return $saved
    }
    # Every file under a folder with its SHA-256, as lines "path=hash" in name order.
    function Get-HVUpdState {
        param([string]$Root)
        return @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
                "$($_.FullName.Substring($Root.Length))=$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)" })
    }
    # Runs the update script of a folder. $Typed: the lines an operator types. Returns @{ Code; Text }.
    function Invoke-HVUpd {
        param([string]$Kit, [string[]]$Arguments = @(), [string[]]$Typed = @(''))
        $out = @($Typed | & $script:Exe -NoProfile -File (Join-Path $Kit 'Update-HyperVNode.ps1') @Arguments 2>&1)
        return @{ Code = $LASTEXITCODE; Text = (@($out | ForEach-Object { "$_" }) -join "`n") }
    }
}

Describe 'Update-HyperVNode.ps1: a newer version into the folder in use' {
    BeforeEach {
        $script:Top = Join-Path ([System.IO.Path]::GetTempPath()) ('hvupd-' + [guid]::NewGuid().ToString('N'))
        $script:New = Join-Path $script:Top 'new\HyperV-Node-Setup'
        $script:Old = Join-Path $script:Top 'in use'
        New-HVUpdKit -Root $script:New -Version '2.4.3' -Mark 'the new version' -Fresh
        New-HVUpdKit -Root $script:Old -Version '2.4.2' -Mark 'the old version'
        $script:Saved = @(Add-HVUpdUsed -Root $script:Old)
    }
    AfterEach { if (Test-Path -LiteralPath $script:Top) { [System.IO.Directory]::Delete($script:Top, $true) } }

    It 'S-UPDATE-1: a yes puts the new version into the folder; what the wizard saved and the folder as it was are both kept' {
        $before = @(Get-HVUpdState -Root $script:Old)
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:Old, '-Yes')
        $run.Code | Should -Be 0
        foreach ($name in @('Setup-HyperVNode.ps1', 'GUIDE.html', 'HyperV-Node.example.json', 'HyperVNode\Core\Version.ps1', 'HyperVNode\Move\Part.ps1')) {
            (Get-FileHash -LiteralPath (Join-Path $script:Old $name)).Hash | Should -Be (Get-FileHash -LiteralPath (Join-Path $script:New $name)).Hash
        }
        Test-Path -LiteralPath (Join-Path $script:Old 'HyperVNode\Gone') | Should -BeFalse
        foreach ($name in $script:Saved) { [System.IO.File]::ReadAllText((Join-Path $script:Old $name)) | Should -Be "saved: $name, phases 1 to 4 done" }
        $kept = @(Get-ChildItem -LiteralPath $script:Top -Directory | Where-Object { $_.Name -match '\Ain use\.before-2\.4\.3-\d{8}-\d{6}\z' })
        $kept.Count | Should -Be 1
        @(Get-HVUpdState -Root $kept[0].FullName) | Should -Be $before
        $run.Text | Should -Match 'holds version 2\.4\.3 now: 6 file\(s\) of the wizard, each the same as in this folder \(SHA-256\)'
        $kept = '7 other file\(s\) are as they were \(SHA-256 before and after\): .*HyperV-Node\.phases\.json.*, and 1 log and support file\(s\)\.'
        $run.Text | Should -Match $kept
    }

    It 'S-UPDATE-2: a no changes nothing and copies nothing' {
        $before = @(Get-HVUpdState -Root $script:Top)
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:Old) -Typed @('n')
        $run.Code | Should -Be 2
        $run.Text | Should -Match 'Put version 2\.4\.3 into .+in use\?'
        $run.Text | Should -Match 'You said no: nothing was changed\.'
        @(Get-HVUpdState -Root $script:Top) | Should -Be $before
    }

    It 'S-UPDATE-3: a folder that the wizard itself has used is no source of an update' {
        [System.IO.File]::WriteAllText((Join-Path $script:New 'HyperV-Node.answers.json'), '{ "of": "another server" }')
        $before = @(Get-HVUpdState -Root $script:Old)
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:Old, '-Yes')
        $run.Code | Should -Be 1
        $run.Text | Should -Match 'FAIL\s+Nothing was changed: this folder was used by the wizard itself \(it holds HyperV-Node\.answers\.json\)'
        @(Get-HVUpdState -Root $script:Old) | Should -Be $before
    }

    It 'S-UPDATE-4: a folder that is not there, or holds no wizard, is refused' {
        $empty = Join-Path $script:Top 'empty'
        $null = [System.IO.Directory]::CreateDirectory($empty)
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', (Join-Path $script:Top 'nowhere'), '-Yes')
        $run.Code | Should -Be 1
        $run.Text | Should -Match 'Nothing was changed: no folder was named, or it is not there\.'
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $empty, '-Yes')
        $run.Code | Should -Be 1
        $run.Text | Should -Match 'holds no Setup-HyperVNode\.ps1'
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:New, '-Yes')
        $run.Code | Should -Be 1
        $run.Text | Should -Match 'that is the folder this update was started from'
    }

    It 'S-UPDATE-5: a folder that holds a newer version is not taken back to an older one' {
        [System.IO.File]::WriteAllText((Join-Path $script:Old 'HyperVNode\Core\Version.ps1'), "`$script:ScriptVersion = '2.5.0'")
        $before = @(Get-HVUpdState -Root $script:Top)
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:Old, '-Yes')
        $run.Code | Should -Be 1
        $run.Text | Should -Match 'holds version 2\.5\.0, which is newer than this one \(2\.4\.3\)'
        @(Get-HVUpdState -Root $script:Top) | Should -Be $before
    }

    It 'S-UPDATE-6: without -Folder the folder is asked, then the one question' {
        $run = Invoke-HVUpd -Kit $script:New -Typed @($script:Old, 'y')
        $run.Code | Should -Be 0
        [System.IO.File]::ReadAllText((Join-Path $script:Old 'Setup-HyperVNode.ps1')) | Should -Match 'the launcher of the new version'
        [System.IO.File]::ReadAllText((Join-Path $script:Old 'HyperV-Node.phases.json')) | Should -Be 'saved: HyperV-Node.phases.json, phases 1 to 4 done'
    }

    It 'S-UPDATE-13: a log that a running wizard holds open for writing does not stop the update, and it is named' {
        $log = Join-Path $script:Old 'HyperV-Node_20260201-090000.log'
        [System.IO.File]::WriteAllText($log, 'the log of the wizard that is running')
        $held = [System.IO.File]::Open($log, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::Read)
        try {
            $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:Old, '-Yes')
            $text = [System.Text.Encoding]::ASCII.GetBytes(' and one more line')
            $held.Write($text, 0, $text.Length)
        }
        finally { $held.Dispose() }
        $run.Code | Should -Be 0
        $run.Text | Should -Match 'holds version 2\.4\.3 now: 6 file\(s\) of the wizard'
        $run.Text | Should -Match '8 other file\(s\) are as they were \(SHA-256 before and after\)'
        [System.IO.File]::ReadAllText($log) | Should -Be 'the log of the wizard that is running and one more line'
        [System.IO.File]::ReadAllText((Join-Path $script:Old 'HyperV-Node.phases.json')) | Should -Be 'saved: HyperV-Node.phases.json, phases 1 to 4 done'
    }

    It 'S-UPDATE-14: a failure before anything is changed says that the folder was not changed, and names its copy' {
        # Given: a file of the folder in use cannot be read (another program holds it), so its copy aside cannot be made
        $lock = [System.IO.File]::Open((Join-Path $script:Old 'Setup-HyperVNode.ps1'), 'Open', 'Read', 'None')
        try { $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:Old, '-Yes') } finally { $lock.Dispose() }
        $run.Code | Should -Be 1
        $run.Text | Should -Match 'FAIL\s+The update did not end: '
        $run.Text | Should -Match 'The folder was not changed\.'
        [System.IO.File]::ReadAllText((Join-Path $script:Old 'Setup-HyperVNode.ps1')) | Should -Match 'the launcher of the old version'
        Test-Path -LiteralPath (Join-Path $script:Old 'HyperVNode\Gone\Old.ps1') | Should -BeTrue
    }

    It 'S-UPDATE-7: the same version is put again: a file of the wizard that was changed is as in the zip afterwards' {
        [System.IO.File]::WriteAllText((Join-Path $script:Old 'HyperVNode\Core\Version.ps1'), "`$script:ScriptVersion = '2.4.3'`r`n")
        $run = Invoke-HVUpd -Kit $script:New -Arguments @('-Folder', $script:Old, '-Yes')
        $run.Code | Should -Be 0
        [System.IO.File]::ReadAllText((Join-Path $script:Old 'HyperVNode\Move\Part.ps1')) | Should -Match 'a part of the new version'
        [System.IO.File]::ReadAllText((Join-Path $script:Old 'HyperV-Node.answers.json')) | Should -Be 'saved: HyperV-Node.answers.json, phases 1 to 4 done'
    }
}
