# Step 11 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 11
    Title = 'Pause one node'
    Runs = 'the loaner, through a remote session to a node of the old cluster'
    Kind = 'It changes the old cluster: one node is paused, its VMs move while they run.'
    Lead = @(
        'The node that becomes the first server of the new cluster is emptied. Nothing is stopped:',
        'the cluster moves the VMs while they run. The node stays a member of its cluster, paused:',
        'Microsoft takes no node out of an Azure Local system. These are Microsoft''s own tasks for',
        'suspending a machine of an Azure Local system.'
    )
    Back = @(
        'Step 11 again finds the node that it paused, by its record, and offers to resume it: the',
        'node is resumed, the workloads that the drain moved come home, the node goes back into the',
        'VM placement, and the step waits until the storage has caught up.'
    )
    Tasks = @(
        @{
            Id = '11.1'; Name = 'Check'
            Marks = @()
            What = @(
                'asks which cluster is meant and which of its nodes is paused, reads the cluster and every',
                'node, each through a remote session of its own, and judges five lines: every node is up;',
                'every volume is online and healthy and no storage job runs; the other nodes hold the cluster',
                'while this node is paused (one node alone needs a witness that is online); every running VM',
                'of the node fits on another node, whole, with 2 GB kept free there; and every VM of the node',
                'can move while it runs: it is a role of the cluster, and no device, GPU, disk or image of',
                'the node ties it down. A line that is MISSING ends the step here. A node that this wizard',
                'paused before, and that is still paused, is found by its record: the task then asks whether',
                'it stays paused or is resumed; when the record knows only that a pause began, it asks first',
                'who paused the node. A node that it resumed, and that is not back in the VM placement yet,',
                'is found there too: the task asks whether it goes back now, or whether that stays open while',
                'a node is chosen. A node that somebody else paused already is not paused again: the task',
                'reads that it owns no role and that no VM of its own lies on it, in place of the last two',
                'lines, and the step moves on with it as it is.'
            )
            Why = @(
                'everything that would stop the drain halfway is found here, before anything is changed.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-ClusterGroup; Get-VirtualDisk; Get-StorageJob; Get-VM (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'nothing stops the drain: the cluster is healthy, and the 6 VMs of AZL-N1 fit on the other nodes'
        },
        @{
            Id = '11.2'; Name = 'Record'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes HyperV-Node.drain.json next to the script: the cluster, the node, the time, and every',
                'VM and role that is on the node now. A node found paused is noted as found paused.'
            )
            Why = @(
                '"Resume" brings home exactly what this record names, and the step knows by it which node it',
                'paused itself.'
            )
            Risk = @()
            Command = '(writes one file on this server)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the record is there: AZL-N1 of AZL-OLD, 6 VMs, 2 roles'
        },
        @{
            Id = '11.3'; Name = 'Pause and drain'
            Marks = @(
                'CHANGES THE CLUSTER'
            )
            What = @(
                'the node is paused with drain: the cluster moves its VMs and its other roles to the other',
                'nodes while they run. The node stays a member of the cluster and takes no workload back',
                'until it is resumed. The name of the node is typed to do it.'
            )
            Why = @(
                'the node must be empty before its server can serve the new cluster.'
            )
            Risk = @(
                'while the node is paused, what is written to the volumes is not written to its drives: every',
                'volume has one copy less. A VM can lose its network for a second or two while it moves.'
            )
            Command = 'Suspend-ClusterNode -Name <the node> -Drain -Wait (on another node)'
            Shows = @()
            Ask = 'Pause AZL-N1 and move its workloads to the other nodes?'
            Word = 'AZL-N1'
            Hint = 'the name of the node (AZL-N1)'
            Reads = 'AZL-N1 is paused and owns no VM and no role'
        },
        @{
            Id = '11.4'; Name = 'VM placement'
            Marks = @(
                'CHANGES THE CLUSTER'
            )
            What = @(
                'takes the paused node out of the VM placement of Azure Local, so that no new VM is placed on',
                'it. It is the task that Microsoft''s page on suspending a machine names after the pause. A',
                'cluster that is no Azure Local system has no such placement, and the task is left out there.',
                'Microsoft''s command goes on from one node to the other, and Windows allows that only',
                'with a full sign-in: the task asks for the password of an administrator of both nodes.'
            )
            Why = @(
                'a node that is paused takes no VM that the cluster moves, but a new VM that Azure makes',
                'could still be placed on it.'
            )
            Risk = @()
            Command = 'Remove-MocPhysicalNode -nodeName <the node> (on another node)'
            Shows = @()
            Ask = 'Take AZL-N1 out of the VM placement of Azure Local, so that no new VM is placed on it?'
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 is out of the VM placement of Azure Local; it holds AZL-N2, AZL-N3'
        },
        @{
            Id = '11.5'; Name = 'Verify'
            Marks = @()
            What = @(
                'reads every VM of the record where it is now: it runs, on another node, with a heartbeat.',
                'Reads the volumes: online.'
            )
            Why = @(
                'a drain is done when every VM is seen running, not when the command returns.'
            )
            Risk = @()
            Command = 'Get-VM; Get-ClusterSharedVolume (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '6 of 6 VMs that ran on AZL-N1 run on another node; 3 of 3 volumes are online'
        },
        @{
            Id = '11.6'; Name = 'Resume'
            Marks = @(
                'CHANGES THE CLUSTER'
            )
            What = @(
                'the way back. It runs only when this step is chosen again for a node that it paused, and',
                '"resume" was chosen in task 11.1. The node is resumed, the workloads that the drain moved',
                'come home, the node goes back into the VM placement of Azure Local, and the task waits, half',
                'an hour at most, until no storage job runs and every virtual disk is healthy. The name of',
                'the node is typed to do it. A node that somebody else had paused is resumed too, and nothing',
                'is moved onto it: this wizard moved nothing off it. The way back into the VM placement',
                'asks for an account and its password, as task 11.4 did.'
            )
            Why = @(
                'the way back must be as sure as the way in: it is Microsoft''s own tasks for resuming a',
                'machine, in its order.'
            )
            Risk = @(
                'the VMs move again while they run. Until the storage has caught up, no other node may be',
                'paused.'
            )
            Command = 'Resume-ClusterNode -Failback Immediate; New-MocPhysicalNode (on another node)'
            Shows = @()
            Ask = 'Resume AZL-N1 and bring the workloads of the record home?'
            Word = 'AZL-N1'
            Hint = 'the name of the node (AZL-N1)'
            Reads = 'AZL-N1 is up and owns 8 roles; the storage is healthy and at rest'
        }
    )
}
