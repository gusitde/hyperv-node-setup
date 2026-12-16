# Entry 23 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 23
    Title = 'Plan and fit'
    Page = 'Plan and fit: do the workloads fit at every stage? (it only reads)'
    Runs = 'the loaner, through the link with the old cluster'
    Kind = 'It only reads, and writes one page.'
    Lead = @(
        'Do the workloads fit at every stage of the work, and can the first server start a cluster',
        'alone? The sums are shown with their figures, and each one blocks the entry that depends on',
        'it.'
    )
    Back = @(
        'Nothing was changed.'
    )
    Steps = @(
        @{
            Id = '23.1'; Name = 'Read both sides'
            Marks = @()
            What = @(
                'reads the old cluster (its nodes with memory and processors, every VM with its node, memory,',
                'processors and what its disks hold) and this server (free memory, processors, free space of',
                'the data volume).'
            )
            Why = @(
                'every sum below is made from what is true now, not from the scan of last week.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-VM; Get-VHD; Get-Volume (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'read: 3 nodes, 14 VMs (11 running), this server with 3 VMs'
        },
        @{
            Id = '23.2'; Name = 'Gate A: the node to free'
            Marks = @()
            What = @(
                'places every running VM of the node that is freed first (AZL-N1) on one of the other nodes,',
                'the largest first, and keeps 2 GB free on each node. A VM is placed whole: half a VM fits',
                'nowhere.'
            )
            Why = @(
                'a drain moves each VM to one node. A sum over all nodes can say yes where no single node has',
                'room for the largest VM.'
            )
            Risk = @()
            Command = '(a calculation on what step 23.1 read)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'gate A: the 6 running VMs of AZL-N1 (62 GB) fit on AZL-N2 (48 GB free) and AZL-N3 (51 GB free)'
        },
        @{
            Id = '23.3'; Name = 'Gate B: the loaner and one node'
            Marks = @()
            What = @(
                'adds up everything that will still run on AZL-N2 and AZL-N3 after the drain, and holds it',
                'against this server and one node of the new cluster together: memory, virtual processors,',
                'and disk space (what the disks hold plus 5 percent, plus 10 GB).'
            )
            Why = @(
                'the old cluster is taken down only when all of its workloads have a place: on the loaner or',
                'on the new cluster of one node.'
            )
            Risk = @()
            Command = '(a calculation on what step 23.1 read)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'gate B: 148 GB of 190 GB memory, 96 of 320 virtual processors, 2.9 TB of 4.1 TB: it fits'
        },
        @{
            Id = '23.4'; Name = 'The first server alone'
            Marks = @()
            What = @(
                'reads the drives of AZL-N1 and holds them against Microsoft''s rule for a system of one',
                'machine: one drive type (NVMe or SSD), at least two drives of 500 GB or more, no hard disks.'
            )
            Why = @(
                'the new cluster starts on this server alone. A server with hard disks and SSDs mixed is',
                'refused by Microsoft''s own check: "Expected all flash".'
            )
            Risk = @()
            Command = 'Get-PhysicalDisk (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 has 6 SSD of 1.6 TB and no hard disk: it can start a cluster alone'
        },
        @{
            Id = '23.5'; Name = 'The plan page'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes HyperV-Node.plan.html next to the script: for every VM where it goes (the loaner or',
                'the new cluster), in which wave, and in which order. Domain controllers go one at a time,',
                'and last.'
            )
            Why = @(
                'the people who own the VMs read one page and know when their VM moves.'
            )
            Risk = @()
            Command = '(writes one HTML file; no server is touched)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the plan page is there: 14 VMs in 4 waves'
        }
    )
}
