# Entry 30 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 30
    Title = 'Take down the old cluster and remove everything it left'
    Page = 'Take down the old cluster and remove everything it left'
    Runs = 'the loaner, through the link with the old cluster'
    Kind = 'It ends the old cluster and has no way back.'
    Lead = @(
        'Only when nothing runs on it any more. The old 22H2 cluster is unregistered from Azure and',
        'destroyed, and everything it left is removed: its objects in Active Directory, its DNS',
        'records, its records and resource groups in Azure, its registration apps. What is left is',
        'listed first, removed after the typed word, and read back: at the end nothing of the old',
        'cluster is found any more.'
    )
    Back = @(
        'Until step 30.4 nothing was changed. After it: none.'
    )
    Steps = @(
        @{
            Id = '30.1'; Name = 'Check'
            Marks = @()
            What = @(
                'reads that no VM is registered on the old cluster and that it holds no VM role, and that the',
                'record of the moves names for every VM of the first scan where it is now. A VM that is still',
                'there is named, and the entry ends.'
            )
            Why = @(
                'a cluster is taken down only when it is empty. Gate B was the promise; this is the proof.'
            )
            Risk = @()
            Command = 'Get-VM; Get-ClusterGroup (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-OLD runs no VM and holds no VM role; 14 of 14 VMs of the scan are on this server or on AZL-NEW'
        },
        @{
            Id = '30.2'; Name = 'What is still stored there'
            Marks = @()
            What = @(
                'lists what still lies on the volumes of the old cluster: the old files that moves kept, with',
                'their sizes. Nothing is copied.'
            )
            Why = @(
                'these files are the last way back for a VM. They go with the cluster, and you see them',
                'before they go.'
            )
            Risk = @()
            Command = 'Get-ChildItem (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '3 folders of kept old files, 212 GB: they are erased with the nodes'
        },
        @{
            Id = '30.3'; Name = 'The list of what it left'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'reads Active Directory, DNS, Azure and Entra ID for everything that belongs to the old',
                'cluster, and writes the list to HyperV-Node.takedown.json: each thing with its kind, its',
                'place and the step that removes it. What the wizard must not judge is listed as LEFT TO YOU,',
                'with the reason.'
            )
            Why = @(
                'a 22H2 cluster leaves records in four places. What is not on a list is forgotten, and a',
                'forgotten record is billed or blocks a name.'
            )
            Risk = @()
            Command = 'Get-ADComputer; Get-DnsServerResourceRecord; Get-AzResource; Get-AzADApplication; Get-AzRoleAssignment (reads only)'
            Shows = @(
    '  What the old cluster left                              Where                            What happens',
    '  -------------------------                              -----                            ------------',
    '  The cluster''s record AZL-OLD (Azure Stack HCI)         resource group rg-azl-old        removed by step 30.4',
    '  Registration apps AZL-OLD and AZL-OLD.arc              Entra ID                         removed by step 30.4',
    '  The cluster''s own account AZL-OLD$                     OU=Clusters,DC=corp,DC=example   removed by step 30.5',
    '  The account of its updating role CAU-AZL-OLD$          OU=Clusters,DC=corp,DC=example   removed by step 30.5',
    '  Machine records AZL-N2 and AZL-N3, 4 extensions each   resource group rg-azl-old        removed by step 30.6',
    '  Witness storage account azloldwitness                  resource group rg-azl-old        removed by step 30.6',
    '  2 monitoring rules with their links                    resource group rg-azl-old        removed by step 30.6',
    '  3 role assignments that name them                      subscription, rg-azl-old         removed by step 30.6',
    '  Resource group rg-azl-old                              subscription Production          removed by step 30.6, when it is empty',
    '  Computer accounts AZL-N2$ and AZL-N3$                  OU=Clusters,DC=corp,DC=example   removed by step 30.7',
    '  4 DNS records (the cluster, its role, 2 servers)       zone corp.example                removed by step 30.7',
    '  Vault rsv-backup, with backups of 9 of its VMs         resource group rg-backup         LEFT TO YOU: the wizard removes no backup',
    '  Workspace law-shared                                   resource group rg-monitor        LEFT TO YOU: other systems report to it'
            )
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the list is there: 20 things to remove, 2 left to you'
        },
        @{
            Id = '30.4'; Name = 'Unregister from Azure'
            Marks = @(
                'CHANGES AZURE',
                'NO WAY BACK'
            )
            What = @(
                'unregisters the cluster AZL-OLD from Azure while it still runs. Microsoft: this',
                '"automatically cleans up the Azure resource that represents the cluster, the Azure resource',
                'group (if the group was created during registration and doesn''t contain any other',
                'resources), and the Microsoft Entra app identity."'
            )
            Why = @(
                'unregistered first, the cluster cleans up after itself. A cluster that is destroyed first',
                'leaves its records in Azure, and they are billed.'
            )
            Risk = @(
                'the old cluster is no longer known to Azure: its monitoring, its support and its billing',
                'through Azure end here.'
            )
            Command = 'Unregister-AzStackHCI -SubscriptionId <subscription> -ResourceName AZL-OLD (on a node of the old cluster)'
            Shows = @()
            Ask = 'Unregister the cluster AZL-OLD from Azure?'
            Word = 'AZL-OLD'
            Hint = 'the name of the cluster (AZL-OLD)'
            Reads = 'Azure lists no Azure Stack HCI record AZL-OLD; Entra ID lists no app AZL-OLD and no app AZL-OLD.arc'
        },
        @{
            Id = '30.5'; Name = 'Destroy the cluster'
            Marks = @(
                'DESTROYS THE OLD CLUSTER',
                'DELETES DIRECTORY OBJECTS'
            )
            What = @(
                'the cluster AZL-OLD is destroyed on AZL-N2 and AZL-N3, and its own objects in Active',
                'Directory are removed with it: the cluster''s account and the accounts of its roles.'
            )
            Why = @(
                'Microsoft: the switch "Specifies that when the cluster is destroyed, the objects in Active',
                'Directory that are associated with the cluster are removed."'
            )
            Risk = @(
                'the old cluster is over. Its two servers are erased by entry 27 next, and with them the kept',
                'old files.'
            )
            Command = 'Remove-Cluster -Cluster AZL-OLD -CleanupAD -Force'
            Shows = @()
            Ask = 'Destroy the cluster AZL-OLD for good?'
            Word = 'AZL-OLD'
            Hint = 'the name of the cluster (AZL-OLD)'
            Reads = 'no cluster answers under the name AZL-OLD; the accounts AZL-OLD$ and CAU-AZL-OLD$ are gone from the directory'
        },
        @{
            Id = '30.6'; Name = 'What is left in Azure'
            Marks = @(
                'DELETES AZURE RECORDS'
            )
            What = @(
                'removes the rest of the list in Azure, each shown by name: the machine records of AZL-N2 and',
                'AZL-N3 with their extensions, the witness storage account, the monitoring rules, the role',
                'assignments that name them, and the resource group rg-azl-old when nothing else is in it. A',
                'resource group that still holds something else is left, and what it holds is named.'
            )
            Why = @(
                'the servers register anew under the new cluster. Two records for one server confuse Azure,',
                'and an empty group is clutter that somebody pays to audit.'
            )
            Risk = @()
            Command = 'Remove-AzResource (each record of the list, by its id); Remove-AzRoleAssignment; Remove-AzResourceGroup (only when it is empty)'
            Shows = @()
            Ask = 'Remove the 9 records of the old cluster that are left in Azure?'
            Word = 'yes'
            Hint = ''
            Reads = 'Azure lists nothing of the list any more; the resource group rg-azl-old is gone'
        },
        @{
            Id = '30.7'; Name = 'What is left in the directory'
            Marks = @(
                'DELETES DIRECTORY OBJECTS'
            )
            What = @(
                'deletes the computer accounts of AZL-N2 and AZL-N3 and the four DNS records that are left:',
                'the old cluster, its role and these two servers. Each is shown by name first. When your',
                'account may not do it, the commands are saved as a file for a domain administrator.'
            )
            Why = @(
                'the names must be free, and nothing may still be able to sign in as the old cluster or one',
                'of its servers.'
            )
            Risk = @()
            Command = 'Remove-ADComputer; Remove-DnsServerResourceRecord (each of the list, by name)'
            Shows = @()
            Ask = 'Delete the 2 computer accounts and the 4 DNS records of the old cluster?'
            Word = 'yes'
            Hint = ''
            Reads = 'the directory holds no account of the list; no DNS record names AZL-OLD, its role or its servers'
        },
        @{
            Id = '30.8'; Name = 'Verify and report'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'reads Active Directory, DNS, Azure and Entra ID once more, against the list of step 30.3,',
                'and writes HyperV-Node.takedown.html: what was removed, when and by whom, and what is left',
                'to you. The 22H2 system on AZL-N2 and AZL-N3 goes when entry 27 erases them.'
            )
            Why = @(
                '"removed" is a claim until a second read shows that nothing of the list can be found.'
            )
            Risk = @()
            Command = '(the reads of step 30.3 again; writes one HTML file)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '20 of 20 things of the list are gone; 2 are left to you and named on the page'
        }
    )
}
