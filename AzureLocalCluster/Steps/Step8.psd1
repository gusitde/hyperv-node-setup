# Step 8 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 8
    Title = 'Give the rights'
    Runs = 'the loaner, by an administrator of the customer: a domain administrator who is owner or user access administrator of the subscription'
    Kind = 'It changes Active Directory, Azure and the servers of the work: rights are given to named accounts, and to no group.'
    Lead = @(
        'For the administrator who gives the rights. As a rule the person who does the work has',
        'another account, which is no administrator; a person who is both said so in task 7.2, and',
        'the step then gives that one account what it still lacks in Azure, and no right in Active',
        'Directory or on the servers: an administrator gives that. The step takes the accounts from',
        'task 7.2. First it tests that you can give every right. Before anything is given, it',
        'explains every right in plain words: what it lets the account do, where, which part of the',
        'work needs it, and what is not given. Then it gives exactly these rights, validates each one',
        'by reading it back, and records them, so that they can be taken back when the work is done.'
    )
    Back = @(
        'In this version the wizard does not take a right back itself. Everything it made or gave is',
        'noted at once in HyperV-Node.rights-given.json, each with the id that Azure gave it or its',
        'entry in the access list: an administrator removes it by that record. Task 8.8 shows the',
        'record and reads every right in Azure and in Active Directory again; task 8.7 reads its own',
        'back.'
    )
    Tasks = @(
        @{
            Id = '8.1'; Name = 'The two accounts'
            Marks = @()
            What = @(
                'takes the two accounts of the person who does the work from the parameters file, as you',
                'named them in task 7.2. It signs in to Azure for this window, or goes on with the sign-in',
                'that is there, and reads both accounts again: each is there and enabled; as a rule neither',
                'is your own, and the one in Active Directory is no administrator of the directory (not a',
                'protected account). It stops when task 7.2 was answered by the person who does the work:',
                'this step is the administrator''s. When you said in task 7.2 that you are both, the account',
                'that gives is the account that receives: the task reads that this window runs, and is signed',
                'in, as that one account.'
            )
            Why = @(
                'rights go to named accounts of one person, not to a group that everybody is in. As a rule',
                'they never go to the account that gives them: one account for both is the choice of the',
                'person who said so in task 7.2.'
            )
            Risk = @()
            Command = 'Connect-AzAccount; Set-AzContext; Get-ADUser; Get-AzADUser (reads)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the rights go from you to consultant@corp.example (in Azure consultant@partner.example)'
        },
        @{
            Id = '8.2'; Name = 'Your own rights'
            Marks = @()
            What = @(
                'reads what you yourself may do, before anything is given. Five lines, each OK, MISSING or',
                'NOT CHECKED. In Azure, asked of Azure for the account that signed in: you may give roles (on',
                'the resource group, or on the subscription while the group is not made); you may make the',
                'resource group, when it is not there; you may register the resource providers that are not',
                'registered. In Active Directory: you are an administrator of the domain; for any other',
                'account the wizard cannot read it without trying, and says so. On this server: this session',
                'runs as an administrator. What you cannot give is named, with who can. The rights on the old',
                'cluster and on its apps are not read in this version.'
            )
            Why = @(
                'a step that gives half of the rights leaves the work stuck in the middle, and nobody knows',
                'which half.'
            )
            Risk = @()
            Command = 'Invoke-AzRestMethod GET: permissions; Get-AzResourceProvider (reads)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'you may give all of it: 5 of 5 lines are OK'
        },
        @{
            Id = '8.3'; Name = 'What you are about to give'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'runs the reads of step 7 for the two accounts. What they find missing is the list of what',
                'this step gives: no more than that. The list is shown in plain words and written to',
                'HyperV-Node.rights-to-give.html: every right, where it holds, what it lets the account do,',
                'which step of the work needs it, and what is NOT given. Read it, or hand it to your security',
                'people, before you go on. When one account gives the rights and does the work, a right in',
                'Active Directory that is missing is named and not given: an administrator of the domain',
                'gives it. When a right cannot be read, the step ends here: no right is given on a list that',
                'is not whole.'
            )
            Why = @(
                'you give rights in your own systems to an outside person. You must know each one before you',
                'say yes.'
            )
            Risk = @()
            Command = '(the reads of step 7, for the two accounts; writes one HTML file)'
            Shows = @(
    '  IN AZURE, to consultant@partner.example',
    '  Right                                            Where        What it lets the account do                             Needed for',
    '  -----                                            -----        ---------------------------                             ----------',
    '  Azure Stack HCI Administrator                    rg-azl-new   deploy and manage the Azure Local system of this group  steps 15, 16',
    '  Reader                                           rg-azl-new   see what is in this group, change nothing               every step',
    '  Key Vault Contributor                            rg-azl-new   make the vault for the secrets of the deployment        step 15',
    '  Key Vault Secrets Officer                        rg-azl-new   write and read the secrets in that vault                step 15',
    '  Key Vault Data Access Administrator              rg-azl-new   let the cluster''s own identity read that vault          step 15',
    '  Storage Account Contributor                      rg-azl-new   make the storage account of the witness                 steps 15, 16',
    '  Azure Connected Machine Onboarding               rg-azl-new   register a server with Azure Arc                        step 14',
    '  Azure Connected Machine Resource Administrator   rg-azl-new   manage the registered servers and their extensions      steps 14, 15',
    '  Contributor                                      rg-azl-old   remove the old cluster''s records, and this group        steps 12, 17',
    '  Owner of the apps AZL-OLD and AZL-OLD.arc        Entra ID     remove the old cluster''s two registration apps          step 17',
    '  NOT given in Azure: any right on the subscription, on any other resource group, or in Entra ID beyond these two apps.',
    '',
    '  IN ACTIVE DIRECTORY, to consultant@corp.example',
    '  Right                                            On                              What it lets the account do                  Needed for',
    '  -----                                            --                              ---------------------------                  ----------',
    '  Create units, this object only                   OU=Servers,DC=corp,DC=example   make OU=AZL-NEW, not the account in it       step 15',
    '  Delete this computer account                     AZL-OLD$, CAU-AZL-OLD$          delete the old cluster''s own two accounts    step 17',
    '  Delete this computer account                     AZL-N1$, AZL-N2$, AZL-N3$       delete the accounts of its three servers     steps 12, 17',
    '  Delete this DNS record                           5 records, zone corp.example    delete the records of those five names       steps 12, 17',
    '  Write the delegation of this computer account    HV-NODE-01$ and the 3 nodes     the link of chapter 1 (step 2)              chapter 1',
    '  NOT given in Active Directory: membership of Domain Admins or of any other group; no right on any other account, unit or record.',
    '',
    '  ON THE SERVERS, to consultant@corp.example',
    '  Administrator, and full control of the cluster   HV-NODE-01, AZL-N1 to AZL-N3    manage these four servers and the cluster    steps 11, 12, 17'
            )
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'to give: 10 rights in Azure, 5 in the directory, administrator on 4 servers; the page HyperV-Node.rights-to-give.html is there'
        },
        @{
            Id = '8.4'; Name = 'The subscription'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'registers the resource providers that are not registered, and makes the resource group for',
                'the new cluster when it is not there. It reads first what is there, and its question names',
                'exactly what it will do. With nothing to do it asks nothing and changes nothing. Each thing',
                'it does is noted at once in HyperV-Node.rights-given.json. You do this once yourself, so',
                'that the person who does the work needs no right on the whole subscription.'
            )
            Why = @(
                'Microsoft: "To register, you must be an owner or contributor on your subscription. You can',
                'also ask an administrator to register."'
            )
            Risk = @()
            Command = 'Register-AzResourceProvider (each one that is missing); New-AzResourceGroup -Name <the group> -Location <the region>'
            Shows = @()
            Ask = 'Register 2 resource provider(s) and make the resource group rg-azl-new?'
            Word = ''
            Hint = ''
            Reads = 'rg-azl-new is there, in East US'
        },
        @{
            Id = '8.5'; Name = 'Rights in Azure'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'gives the account in Azure of the person who does the work the roles of a deployment that it',
                'does not hold yet: up to eight, on the resource group of the new cluster, and nowhere else.',
                'It reads the roles first, as task 7.4 does. The roles to give are listed right above the',
                'question, each with what it lets the account do. Each role is noted at once in',
                'HyperV-Node.rights-given.json, so that it can be taken back. Then every role is read back:',
                'the giving is validated by a read, not taken on trust. The rights on the old cluster (its',
                'resource group and its two registration apps) are not given in this version.'
            )
            Why = @(
                'these are the rights the deployment needs, each at the smallest place where it works.'
            )
            Risk = @(
                'the account can then deploy and delete in this one resource group, and nowhere else.'
            )
            Command = 'New-AzRoleAssignment -RoleDefinitionName <each> -ResourceGroupName <the group>'
            Shows = @()
            Ask = 'Give these 8 role(s) to consultant@partner.example?'
            Word = 'consultant@partner.example'
            Hint = 'the account''s sign-in name (consultant@partner.example)'
            Reads = '8 role(s) given now; the account holds every role: 8 of 8 lines are OK'
        },
        @{
            Id = '8.6'; Name = 'Rights in Active Directory'
            Marks = @(
                'CHANGES ACTIVE DIRECTORY'
            )
            What = @(
                'gives the account in Active Directory of the person who does the work the rights of the work',
                'that it does not hold yet, each on the one object it names, and nothing else. In this',
                'version that is one right: to make units in the place that you named in task 7.2, so that',
                'the account can make the unit of the new cluster there. The rights are read first. The ones',
                'to give are listed right above the question, each with its object and what it lets the',
                'account do. Each right is one entry in the access list of that object, for that object only:',
                'it is not handed down to the units below. It is noted at once in',
                'HyperV-Node.rights-given.json. Then every right is read back from the access list of its',
                'object, and the task fails when an entry reads wider than it was given. The rights on the',
                'old cluster (its accounts and its DNS records) and the delegation of chapter 1 are not given',
                'in this version.'
            )
            Why = @(
                'the directory rights of the work, on the objects of the work only. The account does not',
                'become a domain administrator, and joins no group.'
            )
            Risk = @(
                'the account can then make units in the named place. It gets no right on a unit, an account',
                'or a record that is there today.'
            )
            Command = 'access list of the place: allow CORP\consultant to create units, this object only'
            Shows = @()
            Ask = 'Give these 1 right(s) in Active Directory to consultant@corp.example?'
            Word = 'consultant@corp.example'
            Hint = 'the account''s sign-in name (consultant@corp.example)'
            Reads = '1 right(s) given, each for its object only; all are held: 1 of 1 lines are OK'
        },
        @{
            Id = '8.7'; Name = 'Administrator on the servers'
            Marks = @(
                'CHANGES THE OLD CLUSTER''S NODES'
            )
            What = @(
                'makes the account in Active Directory of the person who does the work a member of the group',
                'Administrators of this server and of each node of the old cluster that task 7.6 named, where',
                'it is not one yet, and gives it full control of that cluster when no entry of the cluster',
                'gives it that. A cluster gives the administrators of its nodes full control unless that',
                'entry was taken away: then the account gets no entry of its own. The rights are read first,',
                'as task 7.6 reads them, and only what is missing is given; it is listed right above the',
                'question, server by server. Each change is noted at once in HyperV-Node.rights-given.json.',
                'Then every right is read back from the servers and the cluster themselves.'
            )
            Why = @(
                'pausing a node, taking it out and destroying the cluster are the work of an administrator of',
                'the cluster and of its nodes.'
            )
            Risk = @(
                'the account can then do anything on these servers and on the old cluster.'
            )
            Command = 'Add-LocalGroupMember -SID S-1-5-32-544 -Member CORP\helper'
            Shows = @()
            Ask = 'Give these 4 right(s) on the servers to helper@corp.example?'
            Word = 'helper@corp.example'
            Hint = 'the account''s sign-in name (helper@corp.example)'
            Reads = '4 right(s) given; all are held: 3 of 3 lines are OK'
        },
        @{
            Id = '8.8'; Name = 'Record and verify'
            Marks = @()
            What = @(
                'shows HyperV-Node.rights-given.json, the record that the tasks before it wrote as they went:',
                'every thing that was made or given, where it holds, to which account it went and when. Then',
                'it reads every right of the person who does the work again, in Azure and in Active',
                'Directory: from the systems themselves, not from the record.'
            )
            Why = @(
                'what was given for the work is taken back after the work, and the record names exactly that.',
                'In this version an administrator removes it by the record: the wizard does not do it yet.'
            )
            Risk = @()
            Command = '(reads the record, the roles in Azure and the access list of the directory)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '9 of 9 lines are OK; the record names 10 thing(s)'
        }
    )
}
