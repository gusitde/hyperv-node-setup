# The catch-up on the first page (helper C): the line that names it when the new cluster was probably built without this wizard, how its
# steps are shown after it, and what its letter starts (S-CATCH-1, 10, 18). What it does is in Chapter2.CatchUp.Tests.ps1. Fictional names
# only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Hint = 'Was the new cluster built without this wizard? C reads it, and goes on from there.'
    # The first page as text, with these steps noted as done.
    function script:Get-PageWith {
        param([int[]]$Done = @(), [int[]]$Outside = @())
        foreach ($n in $Done) { Save-PhaseResult -Phase $n -Code 0 }
        foreach ($n in $Outside) { Save-PhaseResult -Phase $n -Code 0 -Outside }
        $global:HVConsole.Clear()
        Set-HVAnswers @('X')
        $null = Read-FirstPageChoice -Cfg @{ Source = 'a test' }
        return ($global:HVConsole -join "`n")
    }
}
AfterAll {
    Remove-HVExtraFlow
    Restore-HVEnvironment
}

Describe 'The catch-up on the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given the steps up to 11 with a result and none of the steps 12 to 15, as at a site where the cluster was built in the portal; When
    # the first page is shown; Then a line under the list names C; it is not there before step 11 ran, nor after any of the steps that
    # build the cluster; So that the person finds the way on; As measured by the page.
    It 'S-CATCH-1: after step 11, and before any of the steps 12 to 15, a line under the list names C' {
        Get-PageWith -Done 1, 2, 3, 4 | Should -Not -Match ([regex]::Escape($script:Hint))
        Get-PageWith -Done 5, 7, 8, 9, 10, 11 | Should -Match ('(?m)^  ' + [regex]::Escape($script:Hint) + '$')
        Get-PageWith -Done 12 | Should -Not -Match ([regex]::Escape($script:Hint))
    }

    # Given the steps 12 to 15 marked by the catch-up; When the page is shown; Then each says that it was done without this wizard, carries the
    # check mark, and counts as done; So that the page tells how the cluster came to be; As measured by the page.
    It 'S-CATCH-10: a step that was done without this wizard says so, with the check mark' {
        $text = Get-PageWith -Done 11 -Outside 12, 13, 14, 15
        $sign = [string][char]0x221A
        foreach ($n in 12..15) { $text | Should -Match "(?m)^ $sign  $n\) Step $n - .* done without this wizard \(seen \d{4}-\d\d-\d\d \d\d:\d\d" }
        $text | Should -Not -Match ([regex]::Escape($script:Hint))
        @($text -split "`n" | Where-Object { $_ -match ' done without ' -and $_.Length -gt 118 }) | Should -BeNullOrEmpty
    }

    # Given a page with the letter C; When C is typed in a session that cannot ask; Then the catch-up starts with the parts of chapter 2 and
    # ends with the exit code 1 and its reason; and with a folder of chapter 2 that is not whole, it ends with one sentence; So that nothing
    # of chapter 1 depends on it; As measured by the lines and the codes.
    It 'S-CATCH-18: the letter C starts the catch-up, and a folder of chapter 2 that is not whole ends it with a sentence' {
        Set-HVAnswers @('c')
        $entry = Read-FirstPageChoice -Cfg @{ Source = 'a test' }
        $entry.Action | Should -Be 'catchup'
        Set-HVCanAsk $false
        Invoke-FirstPageEntry -Entry $entry -Cfg (New-HVCfg) | Should -Be 1
        (Get-HVLineMatch '^WARN This session cannot ask: the clusters are named at the console of this server\.').Count | Should -Be 1
        Mock Import-PowerShellDataFile { throw 'the file is cut short' } -ParameterFilter { "$LiteralPath" -like '*CatchUp*Tasks.psd1' }
        Invoke-FirstPageEntry -Entry $entry -Cfg (New-HVCfg) | Should -Be 1
        (Get-HVLineMatch '^FAIL The catch-up cannot start: its tasks cannot be read \(AzureLocalCluster\\CatchUp\\Tasks\.psd1 is not as').Count | Should -Be 1
        Mock Get-ChapterTwoParts { throw 'the folder AzureLocalCluster is not as the zip holds it (missing: Flow/Entry.ps1).' }
        Invoke-FirstPageEntry -Entry $entry -Cfg (New-HVCfg) | Should -Be 1
        (Get-HVLineMatch '^FAIL The catch-up cannot start: the folder AzureLocalCluster is not as the zip holds it').Count | Should -Be 1
    }
}
