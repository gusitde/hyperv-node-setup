# The texts of chapter 2 in a window that is narrower than the 100 characters that they are made for, as the console of a server is that a
# person sees through its iDRAC. The width of the window is mocked. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll { Restore-HVEnvironment }

Describe 'A text of chapter 2 in the window that is open' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Get-ConsoleWidth { $script:Window }
        $script:Text = 'C-1 AZL-NEW in the domain corp.example runs Azure Stack HCI 24H2 (26100.1000); its system is of version 12.2611.1004.13. ' +
            'Every node of it is up, its storage is healthy, no storage job runs, and Azure shows the system as connected. Nothing of it was changed.'
    }

    # S-WRAP-5 A line of chapter 2 is broken once.
    #   Given   a window that takes 98 characters in a line, a narrow one, a wide one, and a text that no window shows,
    #   When    a line of 250 characters is written,
    #   Then    each of its lines but the last is full, none is longer than the window or than 100 characters, and the window breaks none of them,
    #   So that a person reads sentences, and no word stands alone on a line,
    #   As measured by the lines that the console gets, and the whole text in them.
    It 'S-WRAP-5: a long line is broken once in a window of <Window> characters' -ForEach @(
        @{ Window = 98; Most = 98 }, @{ Window = 70; Most = 70 }, @{ Window = 160; Most = 100 }, @{ Window = 0; Most = 100 }
    ) {
        $script:Window = $Window
        Write-ChapterTwoWrapped -Status 'OK' -Text $script:Text
        $lines = @($global:HVConsole | ForEach-Object { "$_" } | Where-Object { $_.Trim() })
        @($lines | Where-Object { $_ -match "`n" -or $_.Length -gt $Most }) | Should -BeNullOrEmpty
        @($lines | Select-Object -SkipLast 1 | Where-Object { $_.Length -lt $Most - 15 }) | Should -BeNullOrEmpty
        ((@($lines | ForEach-Object { $_.Trim() }) -join ' ') -replace '^OK +', '') | Should -Be $script:Text
    }

    # The same with a word that is longer than a line, as a path or an answer of another program can be: it is cut into pieces of a line.
    It 'S-WRAP-5: a word that is longer than the window is cut into pieces of a line' {
        $script:Window = 70
        Write-ChapterTwoWrapped -Status 'INFO' -Text ('x' * 150)
        @($global:HVConsole | ForEach-Object { "$_".Trim().Length }) | Should -Be @(68, 62, 26)
    }
}
