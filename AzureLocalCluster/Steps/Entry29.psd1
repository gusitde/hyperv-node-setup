# Entry 29 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 29
    Title = 'Add a server to the new cluster'
    Page = 'Add a server to the new cluster'
    Runs = 'the loaner; the work itself runs on a node of the new cluster'
    Kind = 'It changes the new cluster: one more node.'
    Lead = @(
        'A server that entry 27 has installed joins the new cluster. One node becomes two, and later',
        'two become three. Microsoft takes a third node only when the storage network goes through',
        'switches.'
    )
    Back = @(
        'Before step 29.3: nothing to undo but the witness. After it: none. Microsoft: "It isn''t',
        'possible to permanently remove a node from a system."'
    )
    Steps = @(
        @{
            Id = '29.1'; Name = 'Check'
            Marks = @()
            What = @(
                'reads that the new server was installed from the image of the same version as the cluster',
                'and is registered with Azure Arc, and runs Microsoft''s own check for adding a node: the same',
                'model, processors, network ports and drives as the nodes of the cluster. A third node is',
                'refused here when the storage ports are cabled server to server.'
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
            Id = '29.2'; Name = 'Witness'
            Marks = @(
                'CHANGES THE NEW CLUSTER'
            )
            What = @(
                'gives the cluster the witness of the parameters file: a storage account in Azure. This step',
                'applies when one node becomes two; later it is shown as done.'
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
            Id = '29.3'; Name = 'Add the node'
            Marks = @(
                'CHANGES THE NEW CLUSTER',
                'NO WAY BACK'
            )
            What = @(
                'the cluster takes AZN-02 in: it joins the domain in the cluster''s unit, gets the cluster''s',
                'settings, and its drives join the pool. About one to two hours.'
            )
            Why = @(
                'more room, and the protection of one more node.'
            )
            Risk = @(
                'the drives of AZN-02 are taken into the pool. A node cannot be taken out of an Azure Local',
                'system again.'
            )
            Command = 'Add-Server -Name AZN-02 -HostIpv4 10.10.50.12 (on a node of the cluster)'
            Shows = @()
            Ask = 'Add AZN-02 to the cluster AZL-NEW?'
            Word = 'AZN-02'
            Hint = 'the name of the server (AZN-02)'
            Reads = 'the cluster lists AZN-01 and AZN-02, both up'
        },
        @{
            Id = '29.4'; Name = 'Storage'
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
            Id = '29.5'; Name = 'Verify'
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
