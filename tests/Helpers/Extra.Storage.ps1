# Helpers of the storage tests (Storage.*, Phase1.Storage*, Wizard.Storage). ASCII only.

# The place of the plan as the stand-in server can change it between the dry run and the step.
# Case: other disk (the same number, another UniqueId), partition moved, free space shrank, free space grew,
# disk got a partition (a RAW disk that is not RAW any more).
function global:Set-HVPlaceChange {
    param([string]$Case)
    $W = $global:HVWorld
    switch ($Case) {
        'other disk' { $W.Disks[1].UniqueId = 'SWAPPED' }
        'partition moved' { $W.DiskParts[1][0].Offset = [int64]5MB }
        'free space shrank' { $W.Disks[1].LargestFreeExtent = [int64]10GB }
        'free space grew' { $W.Disks[1].LargestFreeExtent = [int64]7TB }
        'disk got a partition' { $W.Disks[1].PartitionStyle = 'GPT' }
        default { throw "Set-HVPlaceChange: unknown case '$Case'" }
    }
}

# The ISO path the product handed to Copy-IsoToDataVolume (the last one), '' before any copy.
function global:Get-HVIsoSource { return "$($global:HVIsoSource)" }

# Extra mocks of the storage tests, called in BeforeEach after Install-HVMocks:
#   Test-IsoFile    every ISO path is a readable image (the ISO of these tests lives on a letter of the world)
#   Copy-IsoToDataVolume   also remembers its source path
function global:Install-HVMocksExtraStorage {
    $global:HVIsoSource = ''
    Mock Test-IsoFile { '' }
    Mock Copy-IsoToDataVolume {
        Add-HVCall 'Copy-IsoToDataVolume'
        $global:HVWorld.IsoCopied = $true
        $global:HVIsoSource = "$Source"
        'V:\ISO\' + [System.IO.Path]::GetFileName($Source)
    }
}

# Runs the change after the dry run and before the first step (the go question is taken as answered), so that a test
# can change the world between the plan and the step. Call it in the test, before the phase runs.
function global:Set-HVAfterPlan {
    param([string]$Case)
    $global:HVAfterCase = $Case
    Mock Confirm-PhaseSteps { Set-HVPlaceChange -Case $global:HVAfterCase; return $null }
}
