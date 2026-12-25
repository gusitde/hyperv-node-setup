# The first page and a record of the moves that nobody can read (Start/PhaseState.ps1, Start/ChapterTwo.ps1; S-STATE-4). Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Unread = 'its record of the moves cannot be read: choose this step, it says why'
}
AfterAll { Restore-HVEnvironment }

Describe 'The first page: a record of the moves that cannot be read' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Notes = @{ '5' = [pscustomobject]@{ code = 0; at = '2026-12-20 10:00:00' }; '16' = [pscustomobject]@{ code = 0; at = '2026-12-21 10:00:00' } }
        $script:Step5 = Get-MoveRecordPath
        $script:Step16 = Get-OutputPath 'HyperV-Node.cluster-moves.json'
    }

    # Given steps 5 and 16 are noted as done, and their records of the moves are cut in the middle, as a full disk leaves them; When the first
    # page is shown; Then the line of each step says that its record cannot be read, and not that the step is done; and Given both records
    # hold no open move, or there is none yet; Then the notes stand as they are; So that a VM that a broken move left behind is not hidden
    # by the word done; As measured by the lines of the two steps.
    It 'S-STATE-4: a record that cannot be read is said in the line of its step, and is never taken for an empty one' {
        Get-PhaseLiveMoves | Should -Be ''
        Get-ChapterTwoLiveMoves | Should -Be ''
        [System.IO.File]::WriteAllText($script:Step5, '{ "tool": "hyperv-node-setup", "moves": [ { "vm": "APP-VM-01", "res')
        [System.IO.File]::WriteAllText($script:Step16, '{ "moves": [ { "name": "APP-VM-02", "result": "star')
        $live = Get-PhaseLive -Cfg (New-HVCfg) -State $script:Notes
        $five = @(Get-FirstPageEntries -State $script:Notes -Live $live | Where-Object { "$($_.Phase)" -eq '5' })[0]
        $five.Text | Should -Match "$([regex]::Escape($script:Unread))\z"
        $five.Text | Should -Not -Match '\bdone\b'
        $sixteen = @(Get-ChapterTwoPageEntries -State $script:Notes | Where-Object { "$($_.Key)" -eq '16' })[0]
        $sixteen.Text | Should -Match "$([regex]::Escape($script:Unread))\z"
        $sixteen.Text | Should -Not -Match '\bdone\b'

        [System.IO.File]::Delete($script:Step5)
        [System.IO.File]::WriteAllText($script:Step16, '{ "moves": [ { "id": "1", "name": "APP-VM-02", "result": "moved by copy" } ] }')
        Get-PhaseLiveMoves | Should -Be ''
        Get-ChapterTwoLiveMoves | Should -Be ''
    }
}
