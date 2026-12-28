# Step 16 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 16
    Title = 'Move VMs to Azure Local'
    Runs = 'the loaner, which asks both clusters from here: no remote session is opened'
    Kind = 'It reads both clusters, writes one report page, and then moves the VMs that you mark, each after its own questions.'
    Lead = @(
        'This step moves VMs from Azure Local to Azure Local. Once step 15 has formed the new cluster, the',
        'workloads of the old cluster move to it; the step does that between any two Azure Local systems,',
        'in the way of chapter 1: it scans both sides, writes the report, and then moves the VMs that you',
        'mark. A VM moves by copy: it is shut down, its files are copied straight from its node to a',
        'volume of the other cluster and compared, it is registered there with the same identity, and',
        'only then is it taken off the cluster it was on. Each VM is away once, for as long as its copy',
        'takes. The move of a VM that is shut down is the way that Microsoft names onto Azure Local.',
        'That is option A (task 16.4). In option B (task 16.5) the VM is copied while it runs, and is off',
        'only for its last changes: for some minutes.'
    )
    Back = @(
        'The scan and the report change nothing. A move that fails before the VM is registered on the',
        'other cluster is put back by the wizard: the copy is removed and the VM is started again where',
        'it was. A VM that has moved is moved back by this same step, with the two clusters named the',
        'other way round.'
    )
    Tasks = @(
        @{
            Id = '16.1'; Name = 'Cluster commands'
            Marks = @(
                'CHANGES THIS SERVER'
            )
            What = @(
                'installs what this server lacks of two Windows features: RSAT-Clustering-PowerShell, the',
                'PowerShell commands for a failover cluster, and Hyper-V-PowerShell, those of Hyper-V. Nothing',
                'else comes with them: no cluster service, no Hyper-V role, no restart, and this server does not',
                'become a node. The task is left out when the commands are there already.'
            )
            Why = @(
                'the volumes of a cluster and the cluster role of a VM are read with these commands, and a role',
                'is removed and made with them. They must run here: inside a remote session on a node they are',
                'refused.'
            )
            Risk = @()
            Command = 'Install-WindowsFeature -Name RSAT-Clustering-PowerShell, Hyper-V-PowerShell (what is missing)'
            Shows = @()
            Ask = 'Install the cluster commands on this server?'
            Word = ''
            Hint = ''
            Reads = 'the cluster commands are on this server, and they load in this PowerShell window'
        },
        @{
            Id = '16.2'; Name = 'Scan both clusters'
            Marks = @()
            What = @(
                'asks which cluster the VMs leave, the old one, and which cluster takes them, the new one,',
                'and reads both: every node with its Windows, its switches and the configuration versions it',
                'runs; every VM of the old one with its memory, its disks, its cards and its cluster role.',
                'Then the place on the new one is chosen by number: a node, and a workload volume. Every VM',
                'is judged against that place, and the lines X-1 to X-9 say whether the two systems and the',
                'place are fit for a move. When an earlier run was cut off, it says what is left of that',
                'move and, when it is known where the VM is, asks whether the move is settled as it is.'
            )
            Why = @(
                'no VM is marked, and none is moved, on a guess: the report and every move are made from what',
                'this task reads in this run.'
            )
            Risk = @()
            Command = 'Get-CimInstance; Get-VM; Get-VMSwitch; Get-ClusterSharedVolume (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-OLD with 3 nodes and 12 VMs; AZL-NEW with 1 node; the place is AZN-01, C:\ClusterStorage\UserStorage_1'
        },
        @{
            Id = '16.3'; Name = 'The report'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes what task 16.2 read as the page HyperV-Node.cluster-move.html next to the script: the',
                'two systems and the place with their lines, and every VM of the old one with a line that says',
                'whether it can move, and what is held against it.'
            )
            Why = @(
                'the people who own the VMs see before the move which of them can move, and what must be set',
                'right for the others.'
            )
            Risk = @()
            Command = '(reads no server; writes one page on this server)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the report page is there: 12 VMs, 11 can move'
        },
        @{
            Id = '16.4'; Name = 'Option A: move the VMs by copy'
            Marks = @(
                'MOVES VMS BETWEEN TWO CLUSTERS'
            )
            What = @(
                'shows the list and lets you mark the VMs that move; they are never typed. Then they move one at',
                'a time, each through tasks of its own that are explained and asked: check (V.1), out of the',
                'care of the old cluster (V.2), the move by copy (V.3), under the care of the new one (V.4),',
                'verify (V.5: a VM that ran must run and answer again), start a VM that was off (V.6, after a',
                'yes), and delete its old disk files on the old cluster (V.7, after the typed word yes; any',
                'other answer keeps them). The entry of a VM goes into the record',
                'HyperV-Node.cluster-moves.json before anything is changed for it. After a VM that failed no',
                'further VM is started. Once a VM has moved on this way, one typed yes can stand for the',
                'questions of all marked VMs: they then move one after the other without a question, no old disk',
                'file is deleted, and the run stops at the first VM that does not end as it should.'
            )
            Why = @(
                'the workloads leave the old cluster one by one, each only after a read showed that it can,',
                'and each is read back on the new cluster before the next one starts.'
            )
            Risk = @(
                'a VM is away while its files are copied. From task V.2 to task V.4 no cluster cares for it: it',
                'is not started again when its node fails. On the new cluster a moved VM is a plain Hyper-V',
                'VM: Azure does not show it.'
            )
            Command = 'Remove-ClusterGroup; Stop-VM; copy; Compare-VM -Register; Import-VM; Remove-VM; Start-VM; Add-ClusterVirtualMachineRole; Remove-Item'
            Shows = @()
            Ask = 'Option A, each VM is off while it is copied: mark the VMs that move to the other cluster, and move them?'
            Word = ''
            Hint = ''
            Reads = '2 of 2 VMs moved to AZN-01 of AZL-NEW (APP-VM-01, APP-VM-02)'
        },
        @{
            Id = '16.5'; Name = 'Option B: move the VMs while they run'
            Marks = @(
                'MOVES VMS BETWEEN TWO CLUSTERS'
            )
            What = @(
                'moves VMs with a short stop. You mark them in the list, as in task 16.4. Each marked VM leaves the',
                'care of its old cluster (V.2) and is copied while it runs (V.2b): a checkpoint makes its disks',
                'stand still, they are copied and compared, and then its changes, round by round. When all are',
                'copied, you are asked for each VM when it is cut over (V.3): its newest changes are copied, it is',
                'shut down, its last changes are copied, it is registered on the other cluster and started there.',
                'Then it gets a cluster role there (V.4), is verified (V.5), and its old disk files are deleted',
                'after the typed word yes, or kept (V.7).'
            )
            Why = @(
                'in option A a VM is off for as long as its copy takes: for hours, when it is large. Here it is off',
                'for some minutes, at a time that you choose.'
            )
            Risk = @(
                'from task V.2 to task V.4 no cluster cares for a VM: it is not started again when its node fails.',
                'While a VM is copied it stands on checkpoints of the wizard: nobody may delete or apply them, no',
                'backup should make one, and its changes take room on its old volume.'
            )
            Command = 'Remove-ClusterGroup; Checkpoint-VM; copy; Stop-VM; copy; Merge-VHD; Remove-VMSnapshot; Import-VM; Remove-VM; Start-VM; Add-ClusterVirtualMachineRole'
            Shows = @()
            Ask = 'Option B, each VM is copied while it runs: mark the VMs that move to the other cluster, and move them?'
            Word = ''
            Hint = ''
            Reads = '2 of 2 VMs moved to AZN-01 of AZL-NEW (APP-VM-01, APP-VM-02)'
        }
    )
}
