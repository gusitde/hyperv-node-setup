# Extra helpers of the tests of the typed yes, the link with the cluster and the stopped step.
# Install-HVMocksExtraReview is called in BeforeEach after Install-HVMocks (and after Install-HVMocksExtraCluster, when that is used).
#   - Read-Answer: the answer to the typed-yes question "Type yes ..." can be set apart: $global:HVTypedYesAnswer ($null = the queue).
#   - Add-DirectoryDelegation with the world additions of the link tests ($global:HVAdIgnore, $global:HVAdRefusal).
# The cluster service of this server is a world key: $global:HVWorld.ClusterService (Helpers/Mocks.System.ps1).
# Fictional names only. ASCII only.

# For AfterAll of a test file: the global of these helpers goes back to its rest state.
function global:Clear-HVExtraReview {
    $global:HVTypedYesAnswer = $null
}

function global:Install-HVMocksExtraReview {
    $global:HVTypedYesAnswer = $null
    Mock Read-Answer {
        Add-HVCall 'Read-Answer'
        if ($null -ne $global:HVTypedYesAnswer -and $Prompt -match 'Type yes') {
            [void]$global:HVPrompts.Add($Prompt)
            return [string]$global:HVTypedYesAnswer
        }
        Get-HVNextAnswer -Prompt $Prompt
    }
    Mock Add-DirectoryDelegation {
        Add-HVCall 'Add-DirectoryDelegation'
        if ($global:HVAdIgnore) { return }
        if ($global:HVAdRefusal -and ($global:HVWorld.AdFail -eq '*' -or $global:HVWorld.AdFail -ieq $Name)) { throw $global:HVAdRefusal }
        Set-HVDelegation -Name $Name -Spns $Spns -Flag $Flag
    }
}

# Ctrl+C from outside: a part of the real code runs in a second PowerShell instance and its pipeline is stopped while it waits.
# $Source: the part files of the product to load; $Stand: stand-in functions (defined after the parts, so they win);
# $Call: the call to make. The stand-ins write marks with Add-Mark ($global:MarkFile); a stand-in that waits marks 'waiting'
# first. Returns the marks, in order.
function global:Invoke-HVStoppedRun {
    param([string[]]$Source, [string]$Stand, [string]$Call, [string]$MarkFile)
    [System.IO.File]::WriteAllText($MarkFile, '')
    $load = ($Source | ForEach-Object { ". '$(Join-Path (Join-Path $global:HVRoot 'HyperVNode') $_)'" }) -join "`n"
    $head = "`$global:MarkFile = '$MarkFile'`nfunction Add-Mark { param([string]`$T) [System.IO.File]::AppendAllText(`$global:MarkFile, `"`$T``n`") }"
    $ps = [powershell]::Create()
    $null = $ps.AddScript("$head`n$load`n$Stand`n$Call")
    $async = $ps.BeginInvoke()
    $until = (Get-Date).AddSeconds(15)
    while ((Get-Date) -lt $until -and -not ([System.IO.File]::ReadAllText($MarkFile) -match 'waiting')) { Start-Sleep -Milliseconds 100 }
    $ps.Stop()
    $ps.Dispose()
    return @([System.IO.File]::ReadAllLines($MarkFile))
}
