# The catch-up (letter C) and the witness of the new cluster (S-CATCH-120). A cluster of one server needs no witness, and step 18 makes the
# planned account when a second server joins. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Named = 'the name of the storage account for the witness'
    $script:None = 'AZL-REAL has no witness in Azure\. The planned account azlnewwitness stays in the file: a cluster needs a witness from two servers on\.'
}
AfterAll {
    $names = 'HVWho', 'HVJoin', 'HVAcross', 'HVCatchUp', 'HVGuard', 'HVServers', 'HVServerReads', 'HVIdrac', 'HVInstall', 'HVNew', 'HVPlan'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: a planned witness that the cluster does not have yet' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given a plan that names the account azlnewwitness, and a cluster of one server that was built without a witness; When the catch-up reads
    # it and gets its yes; Then the table and a sentence say that there is none, the planned account stays in the file, and it is not among the
    # values that could not be read; and Given the values of that part could not be read; Then the account is among them, and nobody says that
    # there is none; and Given the cluster has a witness; Then its account takes the place of the planned one; So that the account is still
    # there when a second server joins, and no value that was read is called unread; As measured by the text, the table and the file.
    It 'S-CATCH-120: a cluster without a witness is told as one, and the planned account stays for the second server' {
        Invoke-HVCatchUp | Should -Be 0
        Get-HVCatchUpText | Should -Match "INFO $($script:None)"
        Get-HVCatchUpConsole | Should -Match 'Account of the witness none: it has no witness in Azure'
        Get-HVCatchUpSaid 'Not read' | Should -Match 'the name of the vault'
        Get-HVCatchUpSaid 'Not read' | Should -Not -Match $script:Named
        "$((Read-ChapterTwoParameters).cluster.witness)" | Should -Be 'azlnewwitness'

        Set-HVCatchUp
        $global:HVCatchUp.MoreFails = 'no answer'
        $null = Invoke-HVCatchUp
        Get-HVCatchUpText | Should -Not -Match 'has no witness in Azure'
        Get-HVCatchUpSaid 'Not read' | Should -Match $script:Named
        "$((Read-ChapterTwoParameters).cluster.witness)" | Should -Be 'azlnewwitness'

        Set-HVCatchUp
        $global:HVCatchUp.More.Witness = 'azlrealwitness'
        Invoke-HVCatchUp | Should -Be 0
        Get-HVCatchUpText | Should -Not -Match 'has no witness in Azure'
        "$((Read-ChapterTwoParameters).cluster.witness)" | Should -Be 'azlrealwitness'
    }
}
