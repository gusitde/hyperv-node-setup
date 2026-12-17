# Entry 29 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 29
    Title = 'Add a new server to an existing cluster'
    Page = 'Add a new server to an existing cluster (it reads the cluster first)'
    Runs = 'the loaner; the join itself runs on a node of the cluster'
    Kind = 'It changes the cluster: one more node.'
    Lead = @(
        'A cluster that runs gets one more node: its second server, its third, and so on, one server',
        'in one run. The wizard reads from the cluster itself what the new server must match and what',
        'the join needs: its nodes, the version of its system, where it lives in Azure, its networks,',
        'its storage and its witness. Microsoft adds no node to a cluster whose storage is cabled',
        'server to server (switchless): such a cluster is deployed again to grow. The one case its',
        'page lists without a switch is one node that becomes two.'
    )
    Back = @(
        'Before step 29.4: nothing to undo but the witness. After it: none. Microsoft: "It isn''t',
        'possible to permanently remove a node from a system."'
    )
    Steps = @(
        @{
            Id = '29.1'; Name = 'The cluster'
            Marks = @()
            What = @(
                'asks which cluster gets the new server, from the list of the clusters that Active Directory',
                'knows, finds one of its nodes, and reads the cluster through a remote session to that node:',
                'every node and its state, the version of the system, the subscription, resource group,',
                'region and tenant that its nodes are registered with, the network ports and what they carry,',
                'the storage, the witness. Six lines are judged: it is an Azure Local system; every node is',
                'up; it has room for one more node (Microsoft: 16 at most, one at a time); it is registered',
                'with Azure and connected; its storage is healthy and at rest; and its storage network takes',
                'one more node (none for a cluster of two nodes or more that is cabled server to server).',
                'Then it shows what a new server must match. What is read is kept for the steps after this',
                'one.'
            )
            Why = @(
                'the facts of the join are the cluster''s own: the version of the image, where it lives in',
                'Azure, the names of its ports. Read from the cluster they are right; typed from memory they',
                'are a guess.'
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
            Id = '29.2'; Name = 'The new server'
            Marks = @()
            What = @(
                'asks which server joins, reads it through a remote session, and compares it with what step',
                '29.1 read on the cluster: it was installed from the image of the same version, it is no node',
                'of a cluster already and its service tag is none of the nodes'', its network ports have the',
                'names that the nodes use, its drives are as many and as large as a node gives the pool, and',
                'it is registered with Azure Arc in the same subscription, resource group, region and tenant.',
                'Then Microsoft''s own check for adding a node runs.'
            )
            Why = @(
                'a server that differs is refused by the cluster after it has already taken part of it in.'
            )
            Risk = @()
            Command = 'Invoke-AzStackHciAddNodeValidation (it reads)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZN-02 matches the cluster; Microsoft''s check for adding a node: all passed'
        },
        @{
            Id = '29.3'; Name = 'Witness'
            Marks = @(
                'CHANGES THE CLUSTER'
            )
            What = @(
                'gives the cluster the witness of the parameters file: a storage account in Azure. This step',
                'applies when one node becomes two; for a cluster that has a witness it is shown as done.'
            )
            Why = @(
                'a cluster of two nodes without a witness stops when one node fails.'
            )
            Risk = @()
            Command = 'Set-ClusterQuorum -CloudWitness (the account azlnewwitness; its key comes from the vault)'
            Shows = @()
            Ask = 'Set a cloud witness for AZL-NEW?'
            Word = ''
            Hint = ''
            Reads = 'the witness of AZL-NEW is a cloud witness and online'
        },
        @{
            Id = '29.4'; Name = 'Add the node'
            Marks = @(
                'CHANGES THE CLUSTER',
                'NO WAY BACK'
            )
            What = @(
                'the cluster takes AZN-02 in, on a node of the cluster, with the name and the address that',
                'step 29.2 read on the new server: it joins the domain in the cluster''s unit, gets the',
                'cluster''s settings, and its drives join the pool. The password of the local administrator of',
                'the new server is typed at the console and is not saved. About one to two hours.'
            )
            Why = @(
                'more room, and the protection of one more node.'
            )
            Risk = @(
                'the drives of AZN-02 are taken into the pool. A node cannot be taken out of an Azure Local',
                'system again.'
            )
            Command = 'Add-Server -Name AZN-02 -HostIpv4 10.10.50.12 -LocalAdminCredential (asked) (on a node of the cluster)'
            Shows = @()
            Ask = 'Add AZN-02 to the cluster AZL-NEW?'
            Word = 'AZN-02'
            Hint = 'the name of the server (AZN-02)'
            Reads = 'the cluster lists AZN-01 and AZN-02, both up'
        },
        @{
            Id = '29.5'; Name = 'Storage'
            Marks = @()
            What = @(
                'waits until no storage job runs. The system itself changes the volumes from "protected',
                'across drives" to "protected across nodes"; the step shows the jobs and ends when every',
                'volume is healthy.'
            )
            Why = @(
                'until then no node may be paused or restarted, and no VM is moved in.'
            )
            Risk = @()
            Command = 'Get-StorageJob; Get-VirtualDisk (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'no storage job runs; 3 volumes healthy, each with a copy on both nodes'
        },
        @{
            Id = '29.6'; Name = 'Verify'
            Marks = @()
            What = @(
                'reads the cluster and Azure: every node up, the witness online, Azure shows the new number',
                'of nodes.'
            )
            Why = @(
                'the join is done when both the cluster and Azure show it.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-ClusterQuorum; the system''s record in Azure (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-NEW: 2 nodes up, the witness online; Azure shows 2 nodes'
        }
    )
}
