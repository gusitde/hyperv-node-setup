# Step 9 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 9
    Title = 'Set the parameters'
    Runs = 'the loaner'
    Kind = 'It asks and checks, and writes one file and one page. No server is changed.'
    Lead = @(
        'Everything the new cluster is made of is asked once and kept in one file next to the script:',
        'the names, the addresses, the unit in Active Directory, where it lives in Azure. Every later',
        'step reads this file and shows the values it uses. No password is ever in it.'
    )
    Back = @(
        'Run it again: every value can be shown and asked again, as step 9 does for chapter 1. The',
        'file can also be written beforehand and read in.'
    )
    Tasks = @(
        @{
            Id = '9.1'; Name = 'What is known already'
            Marks = @()
            What = @(
                'reads what the new cluster keeps, so that it is not typed: from this server the domain, the',
                'gateway and the size of its network, its DNS servers and its time zone; from the directory',
                'of the domain its clocks (the domain controllers, the one with the PDC emulator role first);',
                'from the parameters file where the cluster lives in Azure and the place of its unit (task',
                '7.2), and the answers of an earlier run of this step. They become the proposals of the',
                'questions. In this version nothing is read from the old cluster.'
            )
            Why = @(
                'a value that is read is not typed wrong.'
            )
            Risk = @()
            Command = 'Get-NetRoute; Get-NetIPAddress; Get-DnsClientServerAddress; Get-TimeZone; the directory of the domain (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'known: 5 value(s) of this server, 3 of task 7.2, 0 of an earlier run of this step'
        },
        @{
            Id = '9.2'; Name = 'The questions'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'asks each value once. A question shows a value in [ ] when there is one to keep: one that',
                'task 9.1 read, or the answer of an earlier run; Enter keeps it. A value that cannot be used',
                'is said with the reason and asked again. The cluster: with how many servers it starts (one',
                'or two), how many it has in the end, its name. The management network: gateway, size, DNS',
                'servers, and the time servers (the clocks of the domain are proposed; others can be typed).',
                'The servers, in the order they join: the computer name, the service tag, the iDRAC address',
                'and the address each one gets. Six free addresses in a row for the cluster''s own services;',
                'for two servers or more, storage with or without switches and its two VLANs. Active',
                'Directory: the unit of the new cluster and its deployment account, each one that is there',
                'already, chosen from a list, or a new one, typed; the typed name of a unit that is there',
                'takes that unit, or is refused when it holds computers or units. Azure: the names of the',
                'vault and of the witness; subscription, resource group and region are the answers of task',
                '7.2. The install image and the time zone. In this version the ports of the servers are not',
                'asked: they are chosen from what a server shows once it is installed.'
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
            Id = '9.3'; Name = 'Check the values'
            Marks = @()
            What = @(
                'reads every parameter against what is there today, as lines that read OK, MISSING or NOT',
                'CHECKED. Every value goes through its rule once more: the file can be written by hand. The',
                'name of the cluster and each computer name are free in Active Directory and in DNS. The six',
                'addresses answer nobody (a ping, and the neighbour table of this server for a machine that',
                'answers no ping) and stand in no DNS record; silence in another network than the one of this',
                'server reads NOT CHECKED. The address of a server that answers reads NOT CHECKED: the',
                'machine there may be the server itself, before its install. The place of the unit is there',
                'and the unit is not there yet; the name of the deployment account is free. A unit that is',
                'there already is read as Microsoft''s tool prepares one. What your account may not see in',
                'Active Directory reads NOT CHECKED, never free. The names of the vault and of the witness',
                'are free in Azure, or are there already in the resource group of the new cluster and can be',
                'used: Azure is asked with the sign-in of this window. The install image is there. Every time',
                'server answers a time query from this server (a silent one reads NOT CHECKED). The gateway',
                'answers (a ping, or the neighbour table; one that refuses pings reads NOT CHECKED). Every',
                'DNS server answers and knows the domain controllers of the domain. Every iDRAC answers on',
                'its port. The service tags are not read here: task 13.1 reads the tag of a server from its',
                'BIOS, through a remote session to its Windows.'
            )
            Why = @(
                'a name or an address that is taken stops Azure''s deployment after an hour. Here it costs a',
                'minute.'
            )
            Risk = @()
            Command =
    'Get-ADComputer; Get-ADObject; Resolve-DnsName; a ping; Get-NetNeighbor; w32tm /stripchart; TCP to each iDRAC; a name asked of Azure (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '14 of 14 lines are OK'
        },
        @{
            Id = '9.4'; Name = 'The parameters page'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes HyperV-Node.newcluster.html next to the script, for the people who own the addresses',
                'and the names: every value of the new cluster that the parameters file holds, as task 9.2',
                'shows them, and what task 9.3 checked of them in this run, each line OK, MISSING or NOT',
                'CHECKED with what sets it right. When task 9.3 did not check in this run, the page says so',
                'in a line that reads NOT CHECKED: it never reads as ready on values that were not checked.',
                'It reads no server and changes none.'
            )
            Why = @(
                'the people who own the addresses and the names agree on one page before a server is erased.'
            )
            Risk = @()
            Command = '(writes one HTML file; no server is touched)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the page is there: 17 rows of values; 11 lines, 11 OK, 0 MISSING, 0 NOT CHECKED'
        }
    )
}
