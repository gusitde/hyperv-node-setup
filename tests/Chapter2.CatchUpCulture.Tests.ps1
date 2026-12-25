# The catch-up (letter C) on a server in another language, and its second and third run on the same day. Each test says what must hold. The
# world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll { Restore-HVEnvironment }

Describe 'The catch-up: catch-up on a server in another language' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given a German server; When the catch-up runs; Then it reads, says and writes what it does on an English one, but for the comma.
    It 'S-CATCH-85: on a German server the run says and writes the same' {
        $null = Invoke-HVCatchUp
        $say = { (Get-HVCatchUpText) -replace 'The page is in .+?catchup\.html', '' -replace '\d{8}-\d{6}', '' -replace '20\d\d-\d\d-\d\d \d\d:\d\d', '' }
        $file = { ((Get-HVCatchUpFiles)['HyperV-Node.newcluster.json']) -replace '20\d\d-\d\d-\d\d \d\d:\d\d', '' }
        $was = @((& $say), (& $file))
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks; Set-HVCatchUp; Install-HVCatchUpMocks
        Invoke-HVInCulture -Culture 'de-DE' -Script { Invoke-HVCatchUp } | Should -Be 0
        ((& $say) -replace '(\d),(\d)', '$1.$2') | Should -Be ($was[0] -replace '(\d),(\d)', '$1.$2')
        (& $file) | Should -Be $was[1]
    }

    # Given a server with the Thai calendar, whose year of today is another one; When the catch-up notes the cluster as formed; Then the note
    # carries the year that every other file of the wizard carries.
    It 'S-CATCH-86: the note of the formation carries the year of the common calendar' {
        $null = Invoke-HVInCulture -Culture 'th-TH' -Script { Invoke-HVCatchUp }
        "$((Read-ChapterTwoParameters).formed.at)" | Should -Match "^$(Get-HVThisYear)-"
    }

    # Given a server with Thai settings, where PowerShell 7 passes over signs like ":" and "," when it looks for a text without saying how;
    # When the room on the volumes is read; Then the volumes of the new cluster are found as on any other server.
    It 'S-CATCH-87: on a Thai server the volumes of the new cluster are found as on any other' {
        $null = Invoke-HVInCulture -Culture 'th-TH' -Script { Invoke-HVCatchUp }
        Get-HVCatchUpSaid 'K-5' | Should -Match '^OK K-5'
    }
}
