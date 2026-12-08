# Step 1.7 (2.0.1 after the third review): a copy of the ISO that fails part way, comes out short, or is stopped, leaves no
# '<name>.<12 hex>.partial' file behind, and its error says so. The real Copy-IsoToDataVolume and Copy-IsoFile on real files
# in a temp folder; only Copy-Item answers as a copy that broke off would (it writes 1000 of the 4096 bytes). The stop of a
# run is a real stop of a second PowerShell in this process. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The partial files that are left in the ISO folder of the test.
    function script:Get-PartialFiles { return @(Get-ChildItem -LiteralPath $script:Dst -Filter '*.partial' | ForEach-Object { $_.FullName }) }
    function script:Invoke-IsoCopy {
        $out = @{ Used = ''; Error = '' }
        $ErrorActionPreference = 'Stop'  # as Start-HyperVNode sets it (Start/Entry.ps1)
        try { $out.Used = Copy-IsoToDataVolumeReal -Cfg $script:Cfg -Source $script:Source }
        catch { $out.Error = "$($_.Exception.Message)" }
        return $out
    }
    # The texts of product functions, to define them in a second PowerShell.
    function script:Get-FunctionText {
        param([string[]]$Names)
        $texts = foreach ($n in $Names) { [regex]::Match((Get-HVSourceText), "(?s)function $n \{.*?\r?\n\}\r?\n").Value }
        return ($texts -join "`n")
    }
}
AfterAll {
    Remove-Item 'function:global:Copy-IsoToDataVolumeReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Copy-IsoFile: a copy that does not end with the name of the ISO is removed' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Import-HVRealFunction -Name 'Copy-IsoToDataVolume'
        $script:Root = Join-Path ([System.IO.Path]::GetTempPath()) ('hvisocopy-' + [guid]::NewGuid().ToString('N'))
        $script:Dst = Join-Path $script:Root 'V-ISO'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:Root 'src'))
        $null = [System.IO.Directory]::CreateDirectory($script:Dst)
        $script:Source = Join-Path (Join-Path $script:Root 'src') 'WS2022.iso'
        [System.IO.File]::WriteAllBytes($script:Source, [byte[]]::new(4096))
        $script:Cfg = [pscustomobject]@{ IsoDir = $script:Dst }
        $script:Cut = '\AThe copy of the ISO to ' + [regex]::Escape((Join-Path $script:Dst 'WS2022.iso')) + '\.[0-9a-f]{12}\.partial '
        Clear-HVRun
    }
    AfterEach { if ([System.IO.Directory]::Exists($script:Root)) { [System.IO.Directory]::Delete($script:Root, $true) } }

    It 'Copy-Item breaks off part way (the disk is full): the error says what failed and that the copy was removed; two tries leave nothing' {
        Mock Copy-Item { [System.IO.File]::WriteAllBytes($Destination, [byte[]]::new(1000)); throw 'There is not enough space on the disk.' }
        foreach ($try in 1, 2) {
            $out = Invoke-IsoCopy
            $out.Error | Should -Match ($script:Cut + 'failed \(There is not enough space on the disk\.\)\. The copy was removed again\.\z')
            $out.Used | Should -BeNullOrEmpty
        }
        @(Get-PartialFiles).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $script:Dst 'WS2022.iso') | Should -BeFalse
    }
    It 'the copy comes out short: "incomplete", and the copy was removed; two tries leave nothing' {
        Mock Copy-Item { [System.IO.File]::WriteAllBytes($Destination, [byte[]]::new(1000)) }
        foreach ($try in 1, 2) {
            (Invoke-IsoCopy).Error | Should -Match ($script:Cut + 'is incomplete\. The copy was removed again\.\z')
        }
        @(Get-PartialFiles).Count | Should -Be 0
    }
    It 'Copy-Item fails before it writes anything: the error says that no part of the copy was left behind' {
        Mock Copy-Item { throw 'The network name cannot be found.' }
        (Invoke-IsoCopy).Error | Should -Match ($script:Cut + 'failed \(The network name cannot be found\.\)\. No part of the copy was left behind\.\z')
        @(Get-PartialFiles).Count | Should -Be 0
    }
    It 'a cut copy that cannot be removed: the error names the file to delete by hand, and it is that file' {
        Mock Copy-Item { [System.IO.File]::WriteAllBytes($Destination, [byte[]]::new(1000)); throw 'The specified network name is no longer available.' }
        Mock Remove-Item { } -ParameterFilter { "$LiteralPath" -like '*.partial' }
        $said = (Invoke-IsoCopy).Error
        $left = @(Get-PartialFiles)
        $left.Count | Should -Be 1
        $said | Should -BeExactly ("The copy of the ISO to $($left[0]) failed (The specified network name is no longer available.). " +
            "The copy could not be removed: delete $($left[0]) by hand.")
    }
    It 'a copy that works: the ISO has its name and no partial file is left' {
        (Invoke-IsoCopy).Used | Should -Be (Join-Path $script:Dst 'WS2022.iso')
        @(Get-PartialFiles).Count | Should -Be 0
        (Get-Item -LiteralPath (Join-Path $script:Dst 'WS2022.iso')).Length | Should -Be 4096
    }
}

Describe 'Copy-IsoFile: a run that is stopped during the copy (Ctrl+C) removes the copy' {
    BeforeAll {
        $script:Root = Join-Path ([System.IO.Path]::GetTempPath()) ('hvisostop-' + [guid]::NewGuid().ToString('N'))
        $null = [System.IO.Directory]::CreateDirectory($script:Root)
        $script:Src = Join-Path $script:Root 'source.iso'
        [System.IO.File]::WriteAllBytes($script:Src, [byte[]]::new(4096))
    }
    AfterAll { if ([System.IO.Directory]::Exists($script:Root)) { [System.IO.Directory]::Delete($script:Root, $true) } }

    It 'the stop comes while Copy-Item still runs: the partial file it wrote is gone afterwards, and the ISO has no file' {
        $stubs = 'function Write-Line { param($Status, $Text) }; function Format-Size { param($Bytes) "4 KB" }; ' +
            'function Copy-Item { [CmdletBinding()] param($LiteralPath, $Destination, [switch]$Force) ' +
            '[System.IO.File]::WriteAllBytes($Destination, [byte[]]::new(1000)); Start-Sleep -Seconds 60 }'
        $text = "param(`$s, `$t)`n" + $stubs + "`n" + (Get-FunctionText 'Copy-IsoFile', 'Get-IsoCopyError', 'Remove-IsoPartial') +
            "`nCopy-IsoFile -Source `$s -Target `$t -Length 4096"
        $target = Join-Path $script:Root 'WS2022.iso'
        $ps = [powershell]::Create()
        $null = $ps.AddScript($text).AddArgument($script:Src).AddArgument($target)
        $null = $ps.BeginInvoke()
        $deadline = [DateTime]::UtcNow.AddSeconds(20)
        while (@(Get-ChildItem -LiteralPath $script:Root -Filter '*.partial').Count -eq 0 -and [DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Milliseconds 50
        }
        @(Get-ChildItem -LiteralPath $script:Root -Filter '*.partial').Count | Should -Be 1 -Because 'the copy had started'
        $ps.Stop()
        $ps.Dispose()
        @(Get-ChildItem -LiteralPath $script:Root -Filter '*.partial').Count | Should -Be 0
        Test-Path -LiteralPath $target | Should -BeFalse
    }
}
