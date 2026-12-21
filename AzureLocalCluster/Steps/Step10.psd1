# Step 10 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 10
    Title = 'Check the plan'
    Runs = 'the loaner, through a remote session to each node of the old cluster'
    Kind = 'It only reads, and writes one page.'
    Lead = @(
        'Do the workloads fit at every stage of the work, and can the first server start a cluster',
        'alone? The sums are shown with their figures. A sum that does not fit stops nothing here:',
        'the step that depends on it judges it again before it changes anything.'
    )
    Back = @(
        'Nothing was changed.'
    )
    Tasks = @(
        @{
            Id = '10.1'; Name = 'Read both sides'
            Marks = @()
            What = @(
                'asks which cluster is the old one and which of its nodes is freed first, and reads, as',
                'things are now: the old cluster (its nodes with memory and processors, every VM with its',
                'node, memory, processors and what its disks hold), this server (free memory, processors, and',
                'the free space of its data volume, where chapter 1 keeps the VMs that it moves), and the',
                'server that starts the new cluster, with its drives: server 1 of the parameters, which is',
                'the node that is freed first when that node carries its service tag, else server 1 under the',
                'name that task 13.1 keeps for it. A node that is down, or that cannot be read, is named. The',
                'VMs of Azure Local itself (Arc resource bridge, AKS) are left out, as in chapter 1; the VMs',
                'of the first server itself count when it is no node of the old cluster.'
            )
            Why = @(
                'every sum below is made from what is true now, not from the scan of last week.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-VM; Get-VHD; Get-Volume; Get-PhysicalDisk (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'read: 3 nodes, 14 VMs (11 running), this server with 3 VMs'
        },
        @{
            Id = '10.2'; Name = 'Gate A: the node to free'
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
            Command = '(a calculation on what task 10.1 read)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'gate A: the 6 running VMs of AZL-N1 (62 GB) fit on AZL-N2 (48 GB free) and AZL-N3 (51 GB free)'
        },
        @{
            Id = '10.3'; Name = 'Gate B: the loaner and one node'
            Marks = @()
            What = @(
                'adds up every VM of the old cluster, and holds the sum against this server and the first',
                'server of the new cluster together: the memory of the VMs that run (plus 2 GB), their',
                'virtual processors (4 for each logical processor), and the disk space (what the disks hold',
                'plus 5 percent, plus 10 GB). The first server gives its memory less 8 GB for its own system,',
                'and its flash drives as a two-way mirror less 250 GB for the infrastructure volume. Then it',
                'places every VM whole on one of the two, the largest first by memory and then by disk space,',
                'with 2 GB of memory and 10 GB of disk space kept free on each; a VM with more virtual',
                'processors than a server has logical processors does not go there. It says MISSING only',
                'where no placement can exist. The sums are made for a new cluster that starts with one',
                'server, and hold nothing back for its own Arc resource bridge or for the repair reserve of',
                'its storage.'
            )
            Why = @(
                'the old cluster is taken down only when all of its workloads have a place: on the loaner or',
                'on the new cluster of one node. A move carries a VM whole: a sum over the two servers can',
                'say yes where neither has room for the largest VM.'
            )
            Risk = @()
            Command = '(a calculation on what task 10.1 read)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'gate B: 148 of 190 GB memory, 96 of 320 virtual processors, 2.9 of 4.1 TB, each VM placed whole'
        },
        @{
            Id = '10.4'; Name = 'The first server alone'
            Marks = @()
            What = @(
                'holds the data drives of the server that starts the new cluster (AZL-N1) against Microsoft''s',
                'rule for a system of one machine: one drive type (NVMe or SSD), at least two drives of 500',
                'GB or more, no hard disks. A drive behind a RAID controller, or one that does not say what',
                'it is, is not known: NOT CHECKED. Microsoft''s own checker reads the drives again in task',
                '13.3.'
            )
            Why = @(
                'the new cluster starts on this server alone. A server with hard disks and SSDs mixed is',
                'refused by Microsoft''s own check: "Expected all flash".'
            )
            Risk = @()
            Command = '(a calculation on what task 10.1 read)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 has 6 SSD of 1.6 TB and no hard disk: it can start a cluster alone'
        },
        @{
            Id = '10.5'; Name = 'The plan page'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes HyperV-Node.plan.html next to the script: for every VM where task 10.3 placed it in',
                'this run (the loaner or the new cluster), in which wave, and in which order. Wave 1 is the',
                'VMs that go to the new cluster, wave 2 those that go to the loaner, each the largest first;',
                'from wave 3 on, each domain controller, as the directory of the domain names them, alone in',
                'a wave of its own, one at a time, last. The page carries every line of tasks 10.2 to 10.4,',
                'and never reads as ready on less than the step read. A VM has a wave only when task 10.3',
                'placed every VM and the domain controllers are known: else each VM points to the line that',
                'says what sets it right. The task asks the directory of the domain for its controllers, and',
                'changes nothing.'
            )
            Why = @(
                'the people who own the VMs read one page and know when their VM moves.'
            )
            Risk = @()
            Command = 'the domain controllers, from the directory of the domain (reads only); writes one HTML file'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the plan page is there: 14 VM(s) in 4 wave(s); 22 lines, 22 OK, 0 MISSING, 0 NOT CHECKED'
        }
    )
}
