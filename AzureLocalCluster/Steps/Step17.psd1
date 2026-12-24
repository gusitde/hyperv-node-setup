# Step 17 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 17
    Title = 'Take down the old cluster'
    Runs = 'the loaner, through a remote session to each server of the old cluster'
    Kind = 'It gives the old cluster up: from the release on, step 14 can erase its servers.'
    Lead = @(
        'When every VM has left the old cluster. The step proves that nobody needs anything on it',
        'any more, shows what is still stored there, and lists what it leaves behind in Active',
        'Directory, in DNS and in Azure. Then it releases its last servers: step 14 erases them',
        'one by one, and step 18 joins each to the new cluster. The wizard runs no command that',
        'destroys the old cluster: it ends when its servers are erased. Chosen once more after',
        'that, the step cleans up. What others may share is deleted by a person, never by the',
        'wizard. For an old cluster that was deployed from Azure the step ends after the list:',
        'Microsoft Support comes first.'
    )
    Back = @(
        'Tasks 17.1 to 17.3 change nothing. A member, a registration, a record or an account that',
        'tasks 17.4, 17.5, 17.7 and 17.8 removed does not come back. A release (17.6) changes',
        'nothing on the old cluster: its servers are lost when step 14 erases them.'
    )
    Tasks = @(
        @{
            Id = '17.1'; Name = 'Check'
            Marks = @()
            What = @(
                'asks which cluster is the old one, finds a server of it that answers, and reads of which',
                'kind it is: the older one that was registered with Azure (22H2), or one that was',
                'deployed from Azure. It reads every one of its servers: its VMs, its roles, its service',
                'tag, and which other computers have files or sessions open there. It joins every list of',
                'VMs that there is (the scan of step 3, the records of steps 5, 11 and 16, the roles of',
                'the old cluster) and looks for each VM by its id on this server and on the new cluster.',
                'Of every VM it reads where its disks, the disks they stand on, its checkpoints and its',
                'images lie. Last it reads whether the new cluster can take a server now. Something that',
                'is still needed ends the step, and is named.',
                'Three things only you can say, by typing a name: that a VM which is found nowhere is',
                'given up, which server of the new cluster an old one was that is down now, and that',
                'the new cluster was installed from the image file that lies here. When VMs left the old',
                'cluster before the scan, write the names of all VMs that it had into the file',
                'HyperV-Node.vms-before.txt next to the script, one in each line: each is looked for.'
            )
            Why = @(
                'the old cluster is given up only when it is empty and nobody works with it. A VM that',
                'runs elsewhere can still have a disk here.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-ClusterGroup; Get-VM; Get-VHD; Get-SmbOpenFile (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-OLD holds no VM; 14 of 14 VMs are found on AZL-NEW or on this server; 12 of 12 lines are OK'
        },
        @{
            Id = '17.2'; Name = 'What is still stored there'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'reads every volume of every server of the old cluster: the shared volumes, the cluster',
                'disks that are no shared volume, and the local drives, the system drive too (without the',
                'Windows folder). It shows first the files that no record of a move explains, with their',
                'size and date, then the old files that moves kept, and the file shares. What cannot be',
                'read, and what was not looked at, is named. Nothing is copied. You type yes when all of',
                'it may be erased with the servers. The yes covers what is there now: a file that comes',
                'or changes later needs a new one, and any other answer takes an earlier yes back. Then',
                'you say which backup holds the VMs, which VMs are not in it, which VM was restored from',
                'it, and when. The answers are kept in HyperV-Node.takedown.json.'
            )
            Why = @(
                'step 14 erases all of it. And after the release every VM lives on one server until the',
                'next one has joined: a backup counts when a VM was restored from it.'
            )
            Risk = @()
            Command = 'Get-ClusterSharedVolume; Get-Volume; Get-SmbShare; Get-ChildItem (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'every volume was read, a yes covers the files that are there, and the backup is named: 3 of 3 lines are OK'
        },
        @{
            Id = '17.3'; Name = 'The list of what it left'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes the list HyperV-Node.takedown.json while the old cluster still answers: for every',
                'one of its servers the name, the service tag, its account in Active Directory, its DNS',
                'record and its machine in Azure; for the cluster and its roles their accounts and DNS',
                'records; and every record in Azure with its exact id. Of a thing that others can share',
                '(a vault, a storage account, a resource group) it reads who else uses it and what is in',
                'it. It never says that nobody else does: it says in how many subscriptions it looked.',
                'What the old cluster does not explain reads DO NOT DELETE, ASK. What belongs to the new',
                'cluster is left to no task. A server or a thing that an earlier run named stays on the',
                'list. For a cluster that was deployed from Azure it writes a page as well, which names',
                'every record for Microsoft Support, and the step ends there.'
            )
            Why = @(
                'once the servers are erased nobody can ask the old cluster any more. What is not on the',
                'list is forgotten, and a forgotten account or record blocks a name.'
            )
            Risk = @()
            Command = 'Get-ClusterResource on the old cluster; Get-ADComputer; Resolve-DnsName; reads of Azure'
            Shows = @(
    '  What the old cluster left                              Where                            What happens',
    '  -------------------------                              -----                            ------------',
    '  Cluster record AZL-OLD                                 resource group rg-azl-old        for task 17.5 (dry run)',
    '  3 x Machine record AZL-N1, AZL-N2, AZL-N3              resource group rg-azl-old        for task 17.7 (dry run)',
    '  4 x Computer account AZL-N1$, AZL-N2$, AZL-N3$,        OU=Clusters,DC=corp,DC=example   for task 17.8 (dry run)',
    '      AZL-OLD$',
    '  4 x DNS record AZL-N1 (10.10.50.21), AZL-N2            zone corp.example                for task 17.8 (dry run)',
    '      (10.10.50.22), AZL-N3 (10.10.50.23), AZL-OLD',
    '      (10.10.50.30)',
    '  Witness azloldwitness                                  resource group rg-azl-old        LEFT TO YOU',
    '  Resource group rg-azl-old                              subscription Production          DO NOT DELETE, ASK'
            )
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the list is there: 14 things; for tasks 17.5, 17.7, 17.8: 12; left to you: 2'
        },
        @{
            Id = '17.4'; Name = 'The member that is gone'
            Marks = @(
                'CHANGES THE OLD CLUSTER',
                'NO WAY BACK'
            )
            What = @(
                'applies to a cluster of version 22H2 from which step 14 took a server: the old cluster',
                'still lists that server, as down. The task takes it off that list, through a server that',
                'is up. Microsoft names this way for a node that cannot be handled when a cluster is',
                'unregistered, and does not describe it for a server that was already installed anew. No',
                'drive is cleaned. It is refused while a storage job runs, while a volume or the witness',
                'is offline, and when the old name leads to a server of the new cluster.'
            )
            Why = @(
                'the end of the registration (task 17.5) asks every member of the cluster, and this one',
                'answers as another server now.'
            )
            Risk = @(
                'nobody brings the member back. Its server has a new life already.'
            )
            Command = 'Remove-ClusterNode -Name <the server that is gone> -IgnoreStorageConnectivityLoss'
            Shows = @()
            Ask = 'Remove AZL-N1 from the old cluster AZL-OLD?'
            Word = 'AZL-N1'
            Hint = 'the name of that server (AZL-N1)'
            Reads = 'AZL-OLD lists AZL-N2 and AZL-N3, both up; its volumes are online'
        },
        @{
            Id = '17.5'; Name = 'Unregister from Azure'
            Marks = @(
                'CHANGES AZURE',
                'NO WAY BACK'
            )
            What = @(
                'applies to a cluster of version 22H2 that is registered with Azure. Microsoft''s own',
                'command ends the registration while the cluster still runs. It can also delete the',
                'resource group that the registration made, when that is empty, and the registration apps',
                'in Entra ID: the task shows before the question what is in that group now. The command',
                'signs this window out of Azure. The task signs in again, and reads by the id of each',
                'record what is gone.'
            )
            Why = @(
                'unregistered while it runs, the cluster cleans up after itself. After a no its records',
                'stay: Microsoft says for this kind that they are harmless and are not billed. They are',
                'left to you.'
            )
            Risk = @(
                'the old cluster is no longer known to Azure.'
            )
            Command = 'Unregister-AzStackHCI -ComputerName <a server of the old cluster> -TenantId <tenant>'
            Shows = @()
            Ask = 'Unregister AZL-OLD from Azure? It may also delete the empty group rg-azl-old and the registration apps.'
            Word = 'AZL-OLD'
            Hint = 'the name of the cluster (AZL-OLD)'
            Reads = 'Azure shows no record of AZL-OLD any more'
        },
        @{
            Id = '17.6'; Name = 'Release the servers'
            Marks = @(
                'GIVES THE OLD SERVERS UP'
            )
            What = @(
                'reads tasks 17.1 and 17.2 once more, right now. When nothing is open, it writes a',
                'release for each server that belongs to the old cluster and not to the new one, by its',
                'service tag. Steps 13 and 14 take a server of the old cluster only with such a release,',
                'and it works once. Nothing on the old cluster is changed. From then on there is one',
                'order: steps 13, 14 and 18 for the first released server; when the storage is at rest,',
                'the same for the next one; then this step once more.'
            )
            Why = @(
                'a server is given away on what is true at that moment, and only when the new cluster can',
                'take it.'
            )
            Risk = @(
                'when the first of them is erased, the volumes of the old cluster most likely go offline:',
                'nothing on them can be fetched then. And every VM lives on one server until the next one',
                'has joined.'
            )
            Command = 'the reads of tasks 17.1 and 17.2; the releases go into HyperV-Node.takedown.json'
            Shows = @()
            Ask = 'Release AZL-N2 and AZL-N3 to be erased? 2 of 14 VMs have no backup.'
            Word = 'AZL-OLD'
            Hint = 'the name of the old cluster (AZL-OLD)'
            Reads = 'AZL-N2 and AZL-N3 are released; AZL-N1 is not: it runs the new cluster'
        },
        @{
            Id = '17.7'; Name = 'What is left in Azure'
            Marks = @(
                'DELETES AZURE RECORDS'
            )
            What = @(
                'comes up when the step is chosen again after step 14. For each old server whose old',
                'system is gone it removes that server''s own lock and its machine record, each by its',
                'exact id. Everything that others can share is a list for you, in the order in which it',
                'is removed: locks, the record of the cluster, the storage account of the witness, the',
                'vault, the resource group, and what monitors it. Who else uses each is read again now.',
                'What you removed is read back.'
            )
            Why = @(
                'one vault and one storage account can serve several clusters: a wrong delete there stops',
                'a healthy one. The machine record of a server that is gone serves nobody.'
            )
            Risk = @(
                'a machine record does not come back.'
            )
            Command = 'a DELETE request for each lock and each machine record, by its id; reads of Azure'
            Shows = @()
            Ask = 'Remove the machine records of AZL-N2 and AZL-N3?'
            Word = 'AZL-OLD'
            Hint = 'the name of the old cluster (AZL-OLD)'
            Reads = 'the 2 machine records are gone; 4 things are left to you, each with its id'
        },
        @{
            Id = '17.8'; Name = 'What is left in the directory'
            Marks = @(
                'DELETES DIRECTORY OBJECTS'
            )
            What = @(
                'removes the computer account and the DNS record of each old server whose old system and',
                'drives are gone, and, when the last one is cleared, those of the old cluster and of its',
                'roles. Each account is found by its place and compared by its SID, each DNS record by',
                'its old address. A name or an address that belongs to the new cluster is left alone.',
                'When your account may not delete, the exact commands are saved in a file for a domain',
                'administrator. The recovery keys of encrypted drives lie under these accounts, and go',
                'with them.'
            )
            Why = @(
                'the names must be free, and nothing may still be able to sign in as the old cluster or',
                'as one of its servers.'
            )
            Risk = @(
                'the wizard does not bring a deleted account back.'
            )
            Command = 'Get-ADComputer <account> | Remove-ADObject -Recursive; Remove-DnsServerResourceRecord'
            Shows = @()
            Ask = 'Delete these 4 accounts and 4 DNS records of the old cluster?'
            Word = 'AZL-OLD'
            Hint = 'the name of the old cluster (AZL-OLD)'
            Reads = 'the 4 accounts and the 4 DNS records are gone'
        },
        @{
            Id = '17.9'; Name = 'Verify and report'
            Marks = @(
                'WRITES FILES'
            )
            What = @(
                'reads everything on the list once more and writes the page HyperV-Node.takedown.html:',
                'what is gone, what is still there and what could not be read, who removed it and when,',
                'and what is left to you. What is gone it notes in the list, with the time. It says when',
                'the work is not finished yet. When every old server is cleared, it closes the record of',
                'the pause of step 11 and the list: steps 13 and 14 do not count the old cluster then.'
            )
            Why = @(
                '"removed" is a claim until a second read shows it. A read that does not find what must',
                'be there proves nothing, and is said.'
            )
            Risk = @()
            Command = 'the reads of task 17.3 once more; it writes one page and its notes in the list'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'gone: 10 of 14; left to you: 4; every old server is cleared'
        }
    )
}
