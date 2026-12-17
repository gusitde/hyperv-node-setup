# Entry 22 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 22
    Title = 'The parameters of the new cluster'
    Page = 'The parameters of the new cluster: names, addresses, the unit, where it lives in Azure'
    Runs = 'the loaner'
    Kind = 'It asks, checks and writes one file. No server is changed.'
    Lead = @(
        'Everything the new cluster is made of is asked once and kept in one file next to the script:',
        'the names, the addresses, the unit in Active Directory, where it lives in Azure. Every later',
        'entry reads this file and shows the values it uses. No password is ever in it.'
    )
    Back = @(
        'Run it again: every value can be shown and asked again, as entry 9 does for chapter 1. The',
        'file can also be written beforehand and read in.'
    )
    Steps = @(
        @{
            Id = '22.1'; Name = 'What is known already'
            Marks = @()
            What = @(
                'reads what the new cluster keeps, so that it is not typed: from this server the domain, the',
                'gateway and the size of its network, its DNS servers and its time zone; from the parameters',
                'file where the cluster lives in Azure and the place of its unit (step 20.2), and the answers',
                'of an earlier run of this entry. They become the proposals of the questions. In this version',
                'nothing is read from the old cluster.'
            )
            Why = @(
                'a value that is read is not typed wrong.'
            )
            Risk = @()
            Command = 'Get-NetRoute; Get-NetIPAddress; Get-DnsClientServerAddress; Get-TimeZone (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'known: 4 value(s) of this server, 3 of step 20.2, 0 answer(s) of an earlier run of this entry'
        },
        @{
            Id = '22.2'; Name = 'The questions'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'asks each value once. A question shows a value in [ ] when there is one to keep: one that',
                'step 22.1 read, or the answer of an earlier run; Enter keeps it. A value that cannot be used',
                'is said with the reason and asked again. The cluster: with how many servers it starts (one',
                'or two), how many it has in the end, its name. The management network: gateway, size, DNS',
                'servers. The servers, in the order they join: the computer name, the service tag, the iDRAC',
                'address and the address each one gets. Six free addresses in a row for the cluster''s own',
                'services; for two servers or more, storage with or without switches and its two VLANs.',
                'Active Directory: the name of the unit for the new cluster and of its deployment account.',
                'Azure: the names of the vault and of the witness; subscription, resource group and region',
                'are the answers of step 20.2. The install image and the time zone. In this version the ports',
                'of the servers are not asked: they are chosen from what a server shows once it is installed.'
            )
            Why = @(
                'asked once, in one place, and never again in the middle of an install.'
            )
            Risk = @()
            Command = '(questions; writes HyperV-Node.newcluster.json)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the parameters file holds the answers; no password is in it'
        },
        @{
            Id = '22.3'; Name = 'Check the values'
            Marks = @()
            What = @(
                'reads every parameter against what is there today, as lines that read OK, MISSING or NOT',
                'CHECKED. Every value goes through its rule once more: the file can be written by hand. The',
                'name of the cluster and each computer name are free in Active Directory and in DNS. The six',
                'addresses answer nobody (a ping, and the neighbour table of this server for a machine that',
                'answers no ping) and stand in no DNS record. The address of a server that answers reads NOT',
                'CHECKED: the machine there may be the server itself, before its install. The place of the',
                'unit is there and the unit is not there yet; the name of the deployment account is free. The',
                'names of the vault and of the witness are free in Azure, or are there already in the',
                'resource group of the new cluster: Azure is asked with the sign-in of this window. The',
                'install image is there. The service tags are not read here: step 26.1 reads the tag of a',
                'server from its BIOS, through a remote session to its Windows.'
            )
            Why = @(
                'a name or an address that is taken stops Azure''s deployment after an hour. Here it costs a',
                'minute.'
            )
            Risk = @()
            Command = 'Get-ADComputer; Get-ADObject; Resolve-DnsName; a ping; Get-NetNeighbor; a question to Azure about a name (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '10 of 10 lines are OK'
        },
        @{
            Id = '22.4'; Name = 'The parameters page'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'shows every value with what was checked, and writes HyperV-Node.newcluster.html for the',
                'people who must agree: the network, the directory and Azure.'
            )
            Why = @(
                'the people who own the addresses and the names sign one page before a server is erased.'
            )
            Risk = @()
            Command = '(writes one HTML file; no server is touched)'
            Shows = @(
    '  Parameter                               Value                                                   Checked',
    '  ---------                               -----                                                   -------',
    '  Cluster name                            AZL-NEW                                                 free in the directory and in DNS',
    '  Server 1 (starts the cluster)           AZN-01, tag ABC1234, iDRAC 10.10.60.11, 10.10.50.11     the name and the address are free',
    '  Server 2                                AZN-02, tag ABC1235, iDRAC 10.10.60.12, 10.10.50.12     the name and the address are free',
    '  Server 3                                AZN-03, tag ABC1236, iDRAC 10.10.60.13, 10.10.50.13     the name and the address are free',
    '  Addresses for the cluster''s services    10.10.50.60 to 10.10.50.65 (six, in a row)              answer nobody; in no DNS record',
    '  Gateway, network size, DNS              10.10.50.1, /24, 10.10.50.2 and 10.10.50.3              read from the old cluster',
    '  Ports for management and VMs            SLOT 1 Port 1, SLOT 1 Port 2 (compute_management)       the name the old cluster uses',
    '  Ports for storage                       NIC1, NIC2, through switches, VLANs 711 and 712         -',
    '  Unit in Active Directory                OU=AZL-NEW,OU=Servers,DC=corp,DC=example                its place exists; not there yet',
    '  Deployment account                      azl-new-deploy                                          the name is free',
    '  Azure tenant and subscription           corp.example, Production                                enabled',
    '  Resource group and region               rg-azl-new, East US                                     there; the region takes Azure Local',
    '  Vault for the secrets                   azl-new-kv                                              the name is free',
    '  Witness (from two servers on)           a storage account, azlnewwitness                        the name is free',
    '  Install image                           D:\Images\AzureLocal-2609.iso                           there; deployment media',
    '  Time zone                               W. Europe Standard Time                                 read from the old cluster'
            )
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the page is there: 31 values, all checked'
        }
    )
}
