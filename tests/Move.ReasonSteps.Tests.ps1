# The list CANNOT MOVE AS THEY ARE says what a person can do about each reason (Move/ReasonSteps.ps1, Move/Pick.ps1). Fictional
# names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'What a person can do about a VM that cannot move' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # S-STEPS-1 Every reason of the list "cannot move as they are" that the wizard knows comes with a step in plain words.
    #   Given   three VMs that cannot move: one with a virtual TPM, one with two disks of one file name and an ISO attached, one
    #           whose reason no entry knows,
    #   When    the lists of a flow are written,
    #   Then    under each VM's reasons one INFO line "what you can do:" gives the step of each known reason: for the TPM that
    #           this wizard does not move such a VM and how to move it yourself (the two certificates of its guardian with their
    #           private keys, exported from the store 'Shielded VM Local Certificates' of the source and imported into the same store
    #           at the destination, then your own tools); for the two disks to rename one disk file with the VM shut
    #           down and attach it again; a reason that names its step already (the ISO) and an unknown one get none,
    #   So that a VM that cannot move is never a dead end, and nothing is promised that the wizard does not do,
    #   As measured by the INFO lines of the list.
    It 'S-STEPS-1: each known reason gets its step; a reason with its own step, or an unknown one, gets none' {
        $tpm = @{ Row = @{ name = 'APP-TPM01'; computer = 'HV-NODE-01' }; Why = @(Get-MoveDeviceBlockers -Row @{ tpm = $true; usedGB = 1 }) }
        $twin = @{ Row = @{ name = 'APP-TWO01'; computer = 'HV-NODE-01' }
            Why = @('two of its disks have the same file name (disk.vhdx): one folder cannot hold both',
                'an ISO is attached: Hyper-V stops the move with error 0xC03A0014: eject it first') }
        $odd = @{ Row = @{ name = 'APP-ODD01'; computer = 'HV-NODE-01' }; Why = @('something the wizard has no word for') }
        Write-MoveLists -Can @() -Cannot @($tpm, $twin, $odd)
        $step = '^INFO APP-TPM01: what you can do: this wizard does not move such a VM\. To move it yourself: export the two certificates of ' +
            'its guardian with their private keys \(certificate store ''Shielded VM Local Certificates'' of the source server\), import them ' +
            'into the same store at the destination, and move the VM with your own tools\.$'
        (Get-HVLineMatch $step).Count | Should -Be 1
        $step = '^INFO APP-TWO01: what you can do: shut the VM down, rename one of the two disk files, attach it again under its new name, ' +
            'then run the move again\.$'
        (Get-HVLineMatch $step).Count | Should -Be 1
        (Get-HVLineMatch '^INFO APP-ODD01: what you can do').Count | Should -Be 0
        (Get-HVLineMatch '^INFO .+: what you can do').Count | Should -Be 2
    }
}
