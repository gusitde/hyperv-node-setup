# Step 18 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 18
    Title = 'Add a server'
    Runs = 'the loaner; the join itself runs on a node of the cluster'
    Kind = 'It changes the cluster: one more node.'
    Lead = @(
        'A cluster that runs gets one more node: its second server, its third, and so on, one',
        'server in one run. The wizard reads from the cluster itself what the new server must',
        'match and what the join needs: its nodes, the version of its system, where it lives in',
        'Azure, its networks, its storage and its witness. Microsoft adds no node to a cluster',
        'whose storage is cabled server to server (switchless): such a cluster is deployed again',
        'to grow. The one case its page lists without a switch is one node that becomes two. A',
        'server of an old cluster takes three steps, in this order: step 17 releases it, step 14',
        'installs it, step 18 joins it.'
    )
    Back = @(
        'Before task 18.6 the roles, the storage network and the witness are taken back by hand.',
        'After it: none. Microsoft: "It isn''t possible to permanently remove a node from a',
        'system."'
    )
    Tasks = @(
        @{
            Id = '18.1'; Name = 'The cluster'
            Marks = @()
            What = @(
                'asks which cluster gets the new server, from the list of the clusters that Active',
                'Directory knows, finds one of its nodes, and reads the cluster through a remote session',
                'to that node: every node and its state, the version of the system and the one it was',
                'formed with, the subscription, resource group, region and tenant that its nodes are',
                'registered with, the network ports and what they carry, the storage, the witness. Six',
                'lines are judged: it is an Azure Local system; every node is up; it has room for one',
                'more node (Microsoft: 16 at most, one at a time); it is registered with Azure and',
                'connected; its storage is healthy and at rest; and its storage network takes one more',
                'node (none for a cluster of two nodes or more that is cabled server to server). Then it',
                'shows what a new server must match. What is read is kept for the tasks after this one.'
            )
            Why = @(
                'the facts of the join are the cluster''s own: its version, where it lives in Azure, the',
                'names of its ports. Read from the cluster they are right; typed from memory they are a',
                'guess.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-StampInformation; Get-AzureStackHCI; Get-NetIntent (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-NEW is an Azure Local system of version 12.2606.1003.205 with 1 node, up; 6 of 6 lines are OK'
        },
        @{
            Id = '18.2'; Name = 'The new server'
            Marks = @()
            What = @(
                'asks which server of the parameters joins, opens its new system as its local',
                'administrator, and proves it by its service tag. Then ten lines compare it with what',
                'task 18.1 read, and with one of the nodes: it is of the version that the cluster runs',
                '(two versions can share one build of Windows, so the version counts that was chosen when',
                'task 14.9 registered it); it is in no cluster and in no domain, and no old cluster needs',
                'it; its data drives are as many and as large as a node gives the pool, healthy and',
                'empty; its network ports have the names and the speed of those of the node; its storage',
                'ports carry nothing yet; its address is the planned one; it uses the DNS servers and a',
                'time server of the cluster; the two reach each other; Azure Arc lists it as connected,',
                'next to the nodes; and Active Directory has no computer account of its name. Less memory',
                'or fewer processor cores than the node has are told, and stop nothing.'
            )
            Why = @(
                'a node never leaves the system again, and a server that differs is refused after the',
                'cluster has taken part of it in. What does not fit is found here, while nothing is',
                'changed.'
            )
            Risk = @()
            Command = 'Get-PhysicalDisk; Get-NetAdapter; Get-ADComputer; its machine in Azure (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZN-02 fits the cluster AZL-NEW: 10 of 10 lines are OK'
        },
        @{
            Id = '18.3'; Name = 'Azure for the new server'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'gives the identity of the new server the three roles on the resource group of the',
                'cluster that Microsoft''s page on adding a node names: Azure Stack HCI Device Management',
                'Role, Azure Stack HCI Connected InfraVMs and Key Vault Secrets User. They are compared',
                'with the roles that a node of the cluster holds, and each one is noted when it is given.',
                'Then the task reads the four extensions of Azure Local on that server, and waits up to',
                '30 minutes for one that is still coming. Their versions must be those of a node. It',
                'installs and raises no extension by hand.'
            )
            Why = @(
                'the join works with these roles and through these extensions: it must not begin before',
                'they are there.'
            )
            Risk = @()
            Command = 'New-AzRoleAssignment for each role; the machine and its extensions in Azure (read)'
            Shows = @()
            Ask = 'Give the 3 roles to AZN-02 on the resource group rg-azl-new?'
            Word = ''
            Hint = ''
            Reads = 'AZN-02 holds the 3 roles in rg-azl-new, and its 4 extensions read Succeeded'
        },
        @{
            Id = '18.4'; Name = 'Storage network'
            Marks = @(
                'CHANGES THE CLUSTER'
            )
            What = @(
                'applies to a cluster of one node that has no storage network yet; for any other it is',
                'left out. It reads which ports of the node are free (a port that a virtual switch, a',
                'team, a network, an address, a route or a VLAN uses is not), and asks which two carry',
                'storage: the new server must have the same two free. The two VLANs are those of the',
                'parameters file. After the typed name of the cluster it saves in a file on this server',
                'how the networks are now, and shows one command. A person signs in at the iDRAC console',
                'of that node with the deployment account and types it there: it tests first that this is',
                'the right cluster. The task then waits until the storage network reads Success and',
                'Completed. It types nothing on the node itself.'
            )
            Why = @(
                'the drives of both servers form one pool over this network, so it is there before the',
                'second server joins.'
            )
            Risk = @(
                'nobody has proven yet that the VMs on this server keep running while the network is',
                'made. Take a quiet hour, and have a backup.'
            )
            Command = 'Get-NetAdapter; Get-VMSwitch; Get-NetIntent (reads); a person types the change'
            Shows = @()
            Ask = 'Show the command that gives AZL-NEW its storage network?'
            Word = 'AZL-NEW'
            Hint = 'the name of the cluster (AZL-NEW)'
            Reads = 'the storage network of AZL-NEW on Port3 and Port4 reads Success and Completed'
        },
        @{
            Id = '18.5'; Name = 'Witness'
            Marks = @(
                'CHANGES AZURE',
                'CHANGES THE CLUSTER'
            )
            What = @(
                'applies when one node becomes two; a cluster whose witness is online keeps it. It makes',
                'the storage account of the parameters file in the resource group of the cluster, reads',
                'its key from Azure into memory only, sets the cloud witness in a session to a node, and',
                'reads it back. An account that is somebody else''s, or that of the old cluster, is never',
                'used.'
            )
            Why = @(
                'a cluster of two nodes without a witness stops when one node fails.'
            )
            Risk = @()
            Command = 'New-AzStorageAccount; Set-ClusterQuorum -CloudWitness (its key is never shown)'
            Shows = @()
            Ask = 'Make the account azlnewwitness and set it as the witness of AZL-NEW?'
            Word = ''
            Hint = ''
            Reads = 'the witness of AZL-NEW is a cloud witness and online'
        },
        @{
            Id = '18.6'; Name = 'Add the node'
            Marks = @(
                'CHANGES THE CLUSTER',
                'NO WAY BACK'
            )
            What = @(
                'reads every line of the tasks before it once more. After the typed name of the server it',
                'shows one command. A person signs in at the iDRAC console of AZN-01 with the deployment',
                'account and types it there: it tests first that this is the right cluster, and asks the',
                'password of the local administrator of AZN-02. The cluster then takes AZN-02 in: it',
                'joins the domain, gets the settings of the cluster, and its drives join the pool. The',
                'task asks the id of that operation, watches it and the nodes, one line a minute, and',
                'goes on watching when the step is chosen again. While a join may be running the command',
                'is never shown a second time. Microsoft names no time for it.'
            )
            Why = @(
                'more room, and the protection of one more node.'
            )
            Risk = @(
                'the drives of AZN-02 are taken into the pool. A node cannot be taken out of an Azure',
                'Local system again.'
            )
            Command = 'Add-Server -Name AZN-02 -HostIpv4 10.10.50.12 (a person types it on AZN-01)'
            Shows = @()
            Ask = 'Show the command that adds AZN-02 to AZL-NEW? It can never be taken out again.'
            Word = 'AZN-02'
            Hint = 'the name of the server (AZN-02)'
            Reads = 'the cluster lists AZN-01 and AZN-02, both up, and the operation ended well'
        },
        @{
            Id = '18.7'; Name = 'Storage'
            Marks = @()
            What = @(
                'waits until the storage is at rest after the join: two reads without a storage job, some',
                'minutes apart, and every volume healthy. Then it shows for every volume how many copies',
                'it has and whether they lie on different servers. The volumes that the deployment made',
                'are changed by the system itself. A volume that was made later is not: it is named NOT',
                'PROTECTED AGAINST THE LOSS OF A SERVER, with the VMs on it and the room that a new',
                'volume needs. Nothing is converted here. It can take days: the window may be closed, and',
                'the step chosen again.'
            )
            Why = @(
                'until then no node may be paused or restarted, and no VM is moved in. And a volume with',
                'both copies in one server reads as healthy, and is lost with that server.'
            )
            Risk = @()
            Command = 'Get-StorageJob; Get-VirtualDisk; Get-StorageTier (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'no storage job runs; 3 volumes healthy, each with a copy on both nodes'
        },
        @{
            Id = '18.8'; Name = 'Verify'
            Marks = @()
            What = @(
                'reads what shows that the join is done: every node up; the witness online; every network',
                'of the new node Success and Completed; as many of its drives in the pool as of the',
                'others; its place among the servers for the VMs; its machine in Azure connected, with',
                'its four extensions and its three roles; no storage job; and the operation ended well.',
                'Then the record of the join is closed, and the task says what comes next. Until then no',
                'other server is added.'
            )
            Why = @(
                'the join is done when both the cluster and Azure show it.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-NetIntentStatus; Get-MocNode; the records in Azure (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-NEW: 2 nodes up, the witness online; AZN-02 is connected in Azure'
        }
    )
}
