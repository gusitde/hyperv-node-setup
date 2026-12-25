# The move by copy: an import whose answer was lost (Move/CopyUndo.ps1, Move/CopyNow.ps1; S-COPYUNDO-9), and a copy that has its whole size
# before it has all its bytes (Move/CopyFiles.ps1; S-COPYSIZE-6). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d'
    $script:Folder = 'C:\ClusterStorage\Volume1\APP-COPY03'
    $script:Take = "Get-VM -Id '$($script:Id)' -ComputerName 'azl-n1.corp.example' | Remove-VM -Force; then delete the folder $($script:Folder)."
    function script:New-AnswerPlan {
        $row = [pscustomobject]@{ name = 'APP-COPY03'; id = $script:Id; startAction = 'StartIfRunning'; files = @(); cards = @() }
        New-MovePlan -Row $row -Vm ([pscustomobject]@{ State = 'Running' }) -From '' -FromLabel '' -To 'azl-n1.corp.example' -ToLabel 'AZL-N1' `
            -Folder $script:Folder
    }
    # The error of a move by copy whose import fails; what is at the destination then: 'registered', 'nothing', or 'silent'.
    function script:Get-AnswerError {
        param([string]$There)
        $global:HVAnswerDone = @(); $global:HVAnswerThere = $There
        $list = @(@{ Kind = 'configuration'; Leaf = 'A1B2.vmcx' })
        $cfg = @{ SettleSeconds = 0; PollSeconds = 1; CopyVerify = 'hash' }
        try { $null = Invoke-MoveCopySteps -Plan (New-AnswerPlan) -Cfg $cfg -List $list -Run @{ Stage = '' } }
        catch { return "$_" }
        return 'no error'
    }
}
AfterAll {
    Remove-Variable -Name HVAnswerDone, HVAnswerThere -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The move by copy: an import whose answer was lost' {
    BeforeEach {
        Initialize-HVMoveTest
        Clear-HVRun
        Mock Stop-MoveCopyVM { @{ Ran = $true; Vm = [pscustomobject]@{ Name = 'APP-COPY03' }; Beat = '' } }
        Mock Copy-MoveFiles { }
        Mock Compare-VM { @{ VM = 'planned'; Incompatibilities = @() } }
        foreach ($name in 'Set-MoveCopyDisks', 'Connect-MoveCopyCards') { Mock $name { } }
        Mock Get-MovePlannedVM { $null }
        Mock Get-MoveDiskFiles { }
        Mock Import-VM { $global:HVAnswerDone += 'import'; throw 'The RPC server is unavailable.' }
        # At its source (this server) the VM is off. At the destination there is none before the import.
        Mock Get-MoveVM {
            if (-not "$Fqdn") { return [pscustomobject]@{ Name = 'APP-COPY03'; State = 'Off' } }
            if ($global:HVAnswerDone -notcontains 'import' -or $global:HVAnswerThere -eq 'nothing') { return }
            if ($global:HVAnswerThere -eq 'silent') { throw 'The computer azl-n1.corp.example could not be reached.' }
            [pscustomobject]@{ Name = 'APP-COPY03'; State = 'Off' }
        }
        Mock Remove-MoveCopies { $global:HVAnswerDone += 'files removed'; @() }
        Mock Start-VM { $global:HVAnswerDone += 'started where it was' }
    }

    # Given Hyper-V on AZL-N1 takes the copy in, and its answer is lost; When the move undoes itself; Then no file at AZL-N1 is removed, the VM is
    # started again where it was, and the error says that it is registered there too, that nobody starts it there, and how the copy is taken
    # away; and Given AZL-N1 does not answer after the import; Then the files stay as well, and the error says that nobody knows; and Given
    # the import failed and no VM is there; Then the copies are removed as before; So that the disks of a VM that is registered are never
    # deleted under it, and no VM runs in two places; As measured by what was done, in its order, and by the error.
    It 'S-COPYUNDO-9: the files of a copy that Hyper-V took in, or may have taken in, are not removed' {
        $said = Get-AnswerError -There 'registered'
        $global:HVAnswerDone | Should -Be @('import', 'started where it was')
        $said | Should -Match 'The RPC server is unavailable'
        $said | Should -BeLike '*Nothing was taken off this server, and APP-COPY03 was started again where it was.*'
        $kept = "it is registered there too, off, and its files stay in $($script:Folder). Never start it there. Before the next try: $($script:Take)"
        $said | Should -Match "$([regex]::Escape("Hyper-V on AZL-N1 took the copy in all the same: $kept"))\z"

        $said = Get-AnswerError -There 'silent'
        $global:HVAnswerDone | Should -Be @('import', 'started where it was')
        $lost = 'Whether Hyper-V on AZL-N1 took the copy in all the same could not be read (The computer azl-n1.corp.example could not be reached): its '
        $said | Should -Match ([regex]::Escape($lost))
        $said | Should -Match "$([regex]::Escape("When the list of VMs there shows APP-COPY03, never start it there. Before the next try: $($script:Take)"))\z"

        $said = Get-AnswerError -There 'nothing'
        $global:HVAnswerDone | Should -Be @('import', 'files removed', 'started where it was')
        $said | Should -BeLike '*Nothing was moved: the copies were removed, and APP-COPY03 was started again where it was.'
    }
}

Describe 'The move by copy: a copy has its whole size before it has all its bytes' {
    BeforeEach { Initialize-HVKeep }

    # Given a copy whose size was set first and of which 1024 of 8192 bytes were written; When it is compared with what was read; Then it is
    # refused, also with the setting that compares sizes only; and Given a file that was copied as a whole; Then the count of the written bytes
    # is its size, and the same setting takes it; So that a copy with a hole at its end is never registered as a VM's disk; As measured by the
    # error and the count.
    It 'S-COPYSIZE-6: a copy that has its size but not its bytes is refused, whatever the setting CopyVerify says' {
        $from = Add-HVKeepFile -Path 'C:\ClusterStorage\Volume1\APP-VM-01\APP-VM-01.vhdx' -Fqdn $global:HVKeepNode -Bytes 8192
        $file = @{ From = $from; To = (Get-HVKeepOpen -Path 'V:\Hyper-V\APP-VM-01\APP-VM-01.vhdx'); Kind = 'disk'; Leaf = 'APP-VM-01.vhdx' }
        $null = Copy-MoveFiles -List @($file) -Cfg @{ CopyVerify = 'size'; PollSeconds = 1; GuestStopMinutes = 1 }
        "$($file.Put) $($file.Bytes)" | Should -Be '8192 8192'
        $file.Put = [int64]1024
        foreach ($way in 'size', 'hash') {
            { Confirm-MoveFileCopy -File $file -Cfg @{ CopyVerify = $way; PollSeconds = 1 } } |
                Should -Throw 'the copy of APP-VM-01.vhdx is not whole: 1024 of 8192 bytes were written' -Because $way
        }
    }
}
