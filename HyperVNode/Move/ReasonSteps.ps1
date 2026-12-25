# What a person can do about each reason that keeps a VM from moving, for the list CANNOT MOVE AS THEY
# ARE (Move/Pick.ps1). The reasons stay as the checks write them (Move/Blockers.ps1, Move/CopyPlan.ps1);
# here each kind of reason is known by the start of its sentence and gets its task in plain words. A
# task never promises what this wizard does not do. A reason that already names its task, or that
# no entry knows, gets none.

# The task for two disks of one file name (also said by the check of a move by copy).
$script:MoveSameNameStep = ('shut the VM down, rename one of the two disk files, attach it again under its new name, then run the move ' +
    'again')

# Each kind of reason, by a pattern of its sentence, and its task.
$script:MoveReasonSteps = @(
    @{ Match = '^its state is '; Step = 'start it, resume it or shut it down, then run the move again' }
    @{ Match = "^Hyper-V reports '"; Step = 'wait until the backup, the merge or the move has ended (Hyper-V Manager shows it), then move it again' }
    @{ Match = 'treated as a VM of Azure Local itself'; Step = 'nothing: Azure Local moves its own VMs, and this one stays where it is' }
    @{ Match = '^its configuration version '; Step = 'move it only to a server that runs its configuration version, or build the VM anew there' }
    @{ Match = '^it has a pass-through disk'; Step = ('copy the data of the pass-through disk into a virtual disk, take the pass-through disk ' +
            'out of the VM, then run the move again') }
    @{ Match = '^it has an assigned device or a GPU partition'; Step = ('remove the device or the GPU partition from the VM (Hyper-V ' +
            'Manager), then run the move again') }
    @{ Match = '^it has a shared virtual disk'; Step = 'this wizard does not move a VM of a guest cluster: move it with your own tools' }
    @{ Match = '^it has a virtual TPM'; Step = ('this wizard does not move such a VM. To move it yourself: export the two certificates of its ' +
            'guardian with their private keys (certificate store ''Shielded VM Local Certificates'' of the source server), import them into ' +
            'the same store at the destination, and move the VM with your own tools') }
    @{ Match = '^whether it has a virtual TPM could not be read'; Step = ('look at the VM in Hyper-V Manager on its own server (Settings, Security), ' +
            'then run the move again') }
    @{ Match = '^Hyper-V Replica is set up'; Step = 'remove its replication first, and set it up again at the destination after the move' }
    @{ Match = '^the size of its disks could not be read'; Step = 'make sure that its disk files can be reached from this server, then run the move again' }
    @{ Match = '^two of its disks have the same file name'; Step = $script:MoveSameNameStep }
    @{ Match = "managed by the cluster's network controller"; Step = 'this wizard does not move it: move it with the tools that manage the network controller' }
    @{ Match = '^too little free space on '; Step = 'make room on that volume, or choose a volume or a node that has it' }
    @{ Match = '^too little free memory on '; Step = 'free memory on that node, choose another node, or shut the VM down and move it while it is off' }
)

# The tasks for the reasons of one VM, each once, in the order of its reasons.
function Get-MoveReasonSteps {
    param([string[]]$Why)
    $steps = @()
    foreach ($reason in @($Why | Where-Object { $_ })) {
        if ("$reason" -match 'To move it:|eject it first|shut it down to move it') { continue }
        $known = @($script:MoveReasonSteps | Where-Object { "$reason" -match $_.Match }) | Select-Object -First 1
        if ($known -and $steps -notcontains $known.Step) { $steps += $known.Step }
    }
    return $steps
}
