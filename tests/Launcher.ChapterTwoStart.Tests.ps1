# The start of Setup-AzureLocalCluster.ps1 (S-C2START-1, S-C2START-2). The launcher hands the table of the parameters
# it was started with to the module, and the module reads from it which step is meant (Start/Run.ps1). That table has
# no method Contains that PowerShell can call with one argument: releases 2.5.0 and 2.5.1 ended at once with "Cannot
# find an overload for Contains", with a switch or without one. No test saw it: the tests handed the function a plain
# hashtable, which has that method, and no test started the launcher itself. The first test hands it a table of the
# kind a script gets; the second starts the launcher in a real Windows PowerShell 5.1, where one is on the computer
# (under PowerShell 7 the launcher ends at its check of the edition, before it reads a step). Fictional names only.
# ASCII only.

# Whether a Windows PowerShell 5.1 is on this computer is asked before the tests are listed: a test is left out by
# what is known then.
BeforeDiscovery { $script:HasOld = [bool](Get-Command -Name 'powershell.exe' -CommandType Application -ErrorAction SilentlyContinue) }
BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The table of bound parameters is a dictionary of text to object: the same kind, made here.
    function script:New-BoundTable {
        param([hashtable]$Values)
        $table = New-Object 'System.Collections.Generic.Dictionary[string,object]'
        foreach ($key in @($Values.Keys)) { $table[$key] = $Values[$key] }
        return , $table
    }
    $script:Old = (& $global:RealGetCommand -Name 'powershell.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1)
    # A copy of the kit as the zip holds it, as far as the launcher of chapter 2 needs it, in a folder of its own.
    # The folder is noted before the first file is copied: AfterAll removes it also when the copy fails halfway.
    function script:New-KitCopy {
        $to = Join-Path ([System.IO.Path]::GetTempPath()) ("hvkit-" + [guid]::NewGuid().ToString('N'))
        $script:Kit = $to
        $null = [System.IO.Directory]::CreateDirectory($to)
        [System.IO.File]::Copy((Join-Path $global:HVRoot 'Setup-AzureLocalCluster.ps1'), (Join-Path $to 'Setup-AzureLocalCluster.ps1'))
        foreach ($folder in 'HyperVNode', 'AzureLocalCluster') {
            $from = Join-Path $global:HVRoot $folder
            foreach ($file in [System.IO.Directory]::GetFiles($from, '*', [System.IO.SearchOption]::AllDirectories)) {
                $target = Join-Path (Join-Path $to $folder) $file.Substring($from.Length + 1)
                $null = [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($target))
                [System.IO.File]::Copy($file, $target)
            }
        }
        return $to
    }
    # One start of the launcher in Windows PowerShell 5.1, in a session that cannot ask, with a limit of three
    # minutes: a start that hangs is ended and fails its test. Returns @{ Exit; Text }; Exit is -1 after the limit.
    function script:Start-OldLauncher {
        param([string]$Kit, [string]$Switches = '')
        $start = New-Object System.Diagnostics.ProcessStartInfo
        $start.FileName = "$($script:Old.Source)"
        $start.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$(Join-Path $Kit 'Setup-AzureLocalCluster.ps1')`" $Switches"
        $start.UseShellExecute = $false
        # Windows PowerShell finds its own modules: the list that PowerShell 7 hands to a child names the modules of 7
        $start.EnvironmentVariables.Remove('PSModulePath')
        $start.RedirectStandardOutput = $true
        $start.CreateNoWindow = $true
        $process = [System.Diagnostics.Process]::Start($start)
        $reading = $process.StandardOutput.ReadToEndAsync()
        if (-not $process.WaitForExit(180000)) { $process.Kill(); return @{ Exit = -1; Text = 'the launcher did not end within three minutes' } }
        return @{ Exit = $process.ExitCode; Text = "$($reading.Result)" }
    }
}
AfterAll {
    if ($script:Kit -and [System.IO.Directory]::Exists($script:Kit)) { [System.IO.Directory]::Delete($script:Kit, $true) }
    Restore-HVEnvironment
}

Describe 'The start of Setup-AzureLocalCluster.ps1' {
    # Given the table of the parameters a script was started with (a dictionary of text to object, as PowerShell
    # hands it on); When the module reads which step is meant; Then -Step gives its step, -Entry the step that has
    # that work now, -Step wins over -Entry, and no parameter gives none; So that the launcher starts whatever kind
    # of table it was given; As measured by the step that is read from each table.
    It 'S-C2START-1: the step is read from the table of bound parameters, whatever kind of table it is' {
        Get-ChapterTwoStartStep -Bound (New-BoundTable @{ Step = 13 }) | Should -Be 13
        Get-ChapterTwoStartStep -Bound (New-BoundTable @{ Entry = 27 }) | Should -Be 14
        Get-ChapterTwoStartStep -Bound (New-BoundTable @{ Step = 9; Entry = 27 }) | Should -Be 9
        Get-ChapterTwoStartStep -Bound (New-BoundTable @{}) | Should -Be 0
        Get-ChapterTwoStartStep -Bound ([ordered]@{ Step = 15 }) | Should -Be 15
        Get-ChapterTwoStartStep -Bound @{ Entry = 20 } | Should -Be 7
    }

    # Given the kit as the zip holds it, on a computer that has Windows PowerShell 5.1; When Setup-AzureLocalCluster.ps1
    # is started there in a session that cannot ask, without a switch, with -Step 13 and with -Entry 27; Then each start
    # ends with exit code 0 and no line says FAILED: without a switch it lists the steps, with -Step 13 it shows step
    # 13 and not the list, with -Entry 27 step 14 and not the list (the title line of a step is told from its line in
    # the list); So that chapter 2 starts by its own launcher on the PowerShell the wizard is made for;
    # As measured by the exit code and the lines of each start (the word FAILED in capitals, with its colon: the table
    # of a step counts its tasks as "0 failed"). Left out where there is no Windows PowerShell.
    It 'S-C2START-2: the launcher starts under Windows PowerShell 5.1, without a switch, with -Step and with -Entry' -Skip:(-not $script:HasOld) {
        $list = 'This session cannot ask: start Setup-AzureLocalCluster\.ps1 at the console of the server to choose a step\.'
        $null = New-KitCopy
        $plain = Start-OldLauncher -Kit $script:Kit
        $plain.Text | Should -Not -MatchExactly 'FAILED:'
        $plain.Exit | Should -Be 0 -Because $plain.Text
        $plain.Text | Should -Match '(?m)^\s+7\) Step 7 - Check the requirements'
        $plain.Text | Should -Match $list
        $plain.Text | Should -Not -Match '(?m)^-- Step \d+ - '
        $step = Start-OldLauncher -Kit $script:Kit -Switches '-Step 13'
        $step.Text | Should -Not -MatchExactly 'FAILED:'
        $step.Exit | Should -Be 0 -Because $step.Text
        $step.Text | Should -Match '(?m)^-- Step 13 - Check a server -'
        $step.Text | Should -Not -Match $list
        $entry = Start-OldLauncher -Kit $script:Kit -Switches '-Entry 27'
        $entry.Text | Should -Not -MatchExactly 'FAILED:'
        $entry.Exit | Should -Be 0 -Because $entry.Text
        $entry.Text | Should -Match '(?m)^-- Step 14 - Install a server -'
        $entry.Text | Should -Not -Match $list
    }
}
