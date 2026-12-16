# Entry 25 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 25
    Title = 'Take the paused node out of the old cluster'
    Page = 'Take the paused node out of the old cluster'
    Runs = 'the loaner, through the link with the old cluster'
    Kind = 'It changes the old cluster and has no way back.'
    Lead = @(
        'The emptied node leaves the old cluster for good, by Microsoft''s steps for a 22H2 cluster.',
        'From here the old cluster runs with less protection until it is empty.'
    )
    Back = @(
        'None by the wizard. The server comes back only by a new install and a join.'
    )
    Steps = @(
        @{
            Id = '25.1'; Name = 'Check'
            Marks = @()
            What = @(
                'reads that AZL-N1 is the node this wizard paused, that it owns nothing, that the other nodes',
                'hold the cluster with the witness, that no storage job runs and every volume is healthy.'
            )
            Why = @(
                'a node is taken out only of a cluster that is healthy without it.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-ClusterQuorum; Get-StorageJob; Get-VirtualDisk (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 is paused by this wizard and empty; AZL-N2 and AZL-N3 hold the cluster'
        },
        @{
            Id = '25.2'; Name = 'Azure Arc off on the node'
            Marks = @(
                'CHANGES THE NODE'
            )
            What = @(
                'switches Azure Arc off on AZL-N1. It is Microsoft''s first step for taking a server out of a',
                '22H2 cluster.'
            )
            Why = @(
                'the server must stop reporting to Azure as a part of the old cluster before it leaves it.'
            )
            Risk = @()
            Command = 'Disable-AzureStackHCIArcIntegration (on AZL-N1)'
            Shows = @()
            Ask = 'Switch Azure Arc off on AZL-N1?'
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 no longer reports to Azure Arc'
        },
        @{
            Id = '25.3'; Name = 'Leave the cluster'
            Marks = @(
                'CHANGES THE CLUSTER',
                'NO WAY BACK'
            )
            What = @(
                'AZL-N1 is removed from the cluster AZL-OLD. The cluster goes on with AZL-N2, AZL-N3 and its',
                'witness.'
            )
            Why = @(
                'a server can be a node of one cluster only: it must leave the old one before it can start',
                'the new one.'
            )
            Risk = @(
                'Microsoft: "when you remove a server, you will also remove any virtual machines (VMs),',
                'drives, and workloads associated with the server." The node is empty, so its drives are what',
                'goes: every volume has one copy less from here on. There is no way back.'
            )
            Command = 'Remove-ClusterNode -Cluster AZL-OLD -Name AZL-N1'
            Shows = @()
            Ask = 'Take AZL-N1 out of the cluster AZL-OLD for good?'
            Word = 'AZL-N1'
            Hint = 'the name of the node (AZL-N1)'
            Reads = 'the cluster lists AZL-N2 and AZL-N3, both up; the witness is online'
        },
        @{
            Id = '25.4'; Name = 'Its drives in the pool'
            Marks = @(
                'CHANGES THE CLUSTER'
            )
            What = @(
                'reads the pool of the old cluster. When it still lists the drives of AZL-N1, now as missing,',
                'they are marked as retired and taken out.'
            )
            Why = @(
                'the cluster must not wait for drives that will never come back, and its health must show',
                'what is true.'
            )
            Risk = @(
                'every volume now has two copies where it had three. It still works when one more drive or',
                'node fails, but not two.'
            )
            Command = 'Set-PhysicalDisk -Usage Retired; Remove-PhysicalDisk (the drives of AZL-N1 only, by their ids)'
            Shows = @()
            Ask = 'Take the 6 drives of AZL-N1 out of the pool of AZL-OLD?'
            Word = ''
            Hint = ''
            Reads = 'the pool lists 12 drives, none missing; every volume is online with two copies'
        },
        @{
            Id = '25.5'; Name = 'Its records'
            Marks = @(
                'DELETES DIRECTORY OBJECTS',
                'DELETES AZURE RECORDS'
            )
            What = @(
                'deletes the computer account AZL-N1$ in Active Directory and its DNS record, and removes its',
                'machine record in Azure Arc. Each is shown by name first. The server gets a new name with',
                'its new life (AZN-01).'
            )
            Why = @(
                'a record of the server''s old life would stand in the way of its new one.'
            )
            Risk = @()
            Command = 'Remove-ADComputer AZL-N1; Remove-DnsServerResourceRecord; the Azure Arc machine record is deleted'
            Shows = @()
            Ask = 'Delete the computer account AZL-N1$, its DNS record and its machine record in Azure?'
            Word = 'yes'
            Hint = ''
            Reads = 'no account AZL-N1$ in the directory, no DNS record, no machine AZL-N1 in Azure'
        },
        @{
            Id = '25.6'; Name = 'Verify'
            Marks = @()
            What = @(
                'reads the old cluster once more: two nodes up, the witness online, every volume online,',
                'every VM of the record running.'
            )
            Why = @(
                'the old cluster must carry its workloads for the days of the move.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-ClusterQuorum; Get-VirtualDisk; Get-VM (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-OLD runs on 2 nodes; 11 of 11 VMs run'
        }
    )
}
