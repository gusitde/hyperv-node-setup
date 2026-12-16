# Entry 24 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 24
    Title = 'Pause one node of the old cluster and move its workloads to the other nodes'
    Page = 'Pause one node of the old cluster and move its workloads to the other nodes'
    Runs = 'the loaner, through the link with the old cluster'
    Kind = 'It changes the old cluster: one node is paused, its VMs move while they run.'
    Lead = @(
        'The node that becomes the first server of the new cluster is emptied. Nothing is stopped:',
        'the cluster moves the VMs while they run.'
    )
    Back = @(
        'Entry 24 again offers "Resume AZL-N1": the node is resumed, the VMs of the record go home,',
        'and the entry waits until no storage job runs and every volume is healthy.'
    )
    Steps = @(
        @{
            Id = '24.1'; Name = 'Check'
            Marks = @()
            What = @(
                'reads the health of the cluster (every node up, every volume healthy, no storage job, the',
                'witness online, no update running), makes gate A again with the figures of this minute, and',
                'looks for a VM that cannot move while it runs.'
            )
            Why = @(
                'everything that would stop the drain halfway is found here, before anything is changed.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-VirtualDisk; Get-StorageJob; Get-ClusterQuorum; Get-VM (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'nothing stops the drain: the cluster is healthy, and the 6 VMs of AZL-N1 fit on the other nodes'
        },
        @{
            Id = '24.2'; Name = 'Record'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes HyperV-Node.drain.json next to the script: the node, the time, and every VM and role',
                'that is on it now.'
            )
            Why = @(
                '"Resume" brings home exactly what this record names, and nothing that somebody moved on',
                'purpose.'
            )
            Risk = @()
            Command = '(writes one file on this server)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the record is there: AZL-N1, 6 VMs, 2 roles'
        },
        @{
            Id = '24.3'; Name = 'Pause and drain'
            Marks = @(
                'CHANGES THE CLUSTER'
            )
            What = @(
                'AZL-N1 is paused with drain: the cluster moves its 6 VMs and 2 roles to AZL-N2 and AZL-N3',
                'while they run. The node stays a member of the cluster and takes no workload back until it',
                'is resumed.'
            )
            Why = @(
                'the node must be empty before it can leave the cluster.'
            )
            Risk = @(
                'until "Resume" the data on AZL-N1 is not used: every volume has one copy less. A VM can lose',
                'its network for a second or two while it moves.'
            )
            Command = 'Suspend-ClusterNode -Cluster AZL-OLD -Name AZL-N1 -Drain -Wait'
            Shows = @()
            Ask = 'Pause AZL-N1 and move its workloads to the other nodes?'
            Word = 'AZL-N1'
            Hint = 'the name of the node (AZL-N1)'
            Reads = 'AZL-N1 is paused and owns no VM and no role'
        },
        @{
            Id = '24.4'; Name = 'Verify'
            Marks = @()
            What = @(
                'reads every VM of the record: it runs, on another node, with a heartbeat. Reads the volumes:',
                'online.'
            )
            Why = @(
                'a drain is done when every VM is seen running, not when the command returns.'
            )
            Risk = @()
            Command = 'Get-VM; Get-ClusterGroup; Get-VirtualDisk (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '6 of 6 VMs run with a heartbeat on AZL-N2 and AZL-N3; every volume is online'
        }
    )
}
