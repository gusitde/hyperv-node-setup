# Entry 21 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 21
    Title = 'Give the person who does the work the rights for it'
    Page = 'Give the person who does the work the rights for it (for an administrator)'
    Runs = 'the loaner, by an administrator of the customer: a domain administrator who is owner or user access administrator of the subscription'
    Kind = 'It changes Active Directory and Azure: rights are given to two named accounts.'
    Lead = @(
        'For the administrator who gives the rights, not for the person who does the work: they are',
        'never one account. The entry takes the two accounts of that person from step 20.2. First it',
        'tests that you can give every right. Before anything is given, it explains every right in',
        'plain words: what it lets the account do, where, which part of the work needs it, and what',
        'is not given. Then it gives exactly these rights, validates each one by reading it back, and',
        'records them, so that they can be taken back when the work is done.'
    )
    Back = @(
        'Entry 21 again offers "Take the rights back": everything the record names is removed, and',
        'read back.'
    )
    Steps = @(
        @{
            Id = '21.1'; Name = 'The two accounts'
            Marks = @()
            What = @(
                'takes the two accounts of the person who does the work from the parameters file, as you',
                'named them in step 20.2, for example consultant@corp.example and consultant@partner.example.',
                'It reads the first in Active Directory and the second in Entra ID again: each is there, is',
                'enabled, and is no administrator of the directory (not a protected account). It stops when',
                'step 20.2 was answered by the person who does the work: this entry is the administrator''s.'
            )
            Why = @(
                'rights go to named accounts of one person, not to a group that everybody is in, and never to',
                'the account that gives them.'
            )
            Risk = @()
            Command = 'Get-ADUser; Get-AzADUser (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'consultant@corp.example is there in Active Directory; consultant@partner.example is a guest of your tenant; both are enabled'
        },
        @{
            Id = '21.2'; Name = 'Your own rights'
            Marks = @()
            What = @(
                'reads what you yourself may do, before anything is given. In Azure: register resource',
                'providers and make a resource group on the subscription (owner or contributor), give roles',
                'on the two resource groups (owner or user access administrator), and add an owner to the old',
                'cluster''s two apps (their owner, or an application administrator in Entra ID). In Active',
                'Directory: change the rights on the place and on the objects of the list. On the servers:',
                'you are an administrator of each of the four. What you cannot give yourself is named, with',
                'who can, and its commands are saved as a file for that person.'
            )
            Why = @(
                'an entry that gives half of the rights leaves the work stuck in the middle, and nobody knows',
                'which half.'
            )
            Risk = @()
            Command =
    'Get-AzRoleAssignment (for you); Get-AzADApplication (owners); the access lists in the directory; the group Administrators (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads =
    'you may give all of it: owner of the subscription Production, application administrator, member of Domain Admins, administrator of 4 of 4 servers'
        },
        @{
            Id = '21.3'; Name = 'What you are about to give'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'runs the reads of entry 20 for the two accounts. What they find missing is the list of what',
                'this entry gives: no more than that. The list is shown in plain words and written to',
                'HyperV-Node.rights-to-give.html: every right, where it holds, what it lets the account do,',
                'which entry of the work needs it, and what is NOT given. Read it, or hand it to your',
                'security people, before you go on.'
            )
            Why = @(
                'you give rights in your own systems to an outside person. You must know each one before you',
                'say yes.'
            )
            Risk = @()
            Command = '(the reads of entry 20, for the two accounts; writes one HTML file)'
            Shows = @(
    '  IN AZURE, to consultant@partner.example',
    '  Right                                            Where        What it lets the account do                             Needed for',
    '  -----                                            -----        ---------------------------                             ----------',
    '  Azure Stack HCI Administrator                    rg-azl-new   deploy and manage the Azure Local system of this group  entries 28, 29',
    '  Reader                                           rg-azl-new   see what is in this group, change nothing               every entry',
    '  Key Vault Contributor                            rg-azl-new   make the vault for the secrets of the deployment        entry 28',
    '  Key Vault Secrets Officer                        rg-azl-new   write and read the secrets in that vault                entry 28',
    '  Key Vault Data Access Administrator              rg-azl-new   let the cluster''s own identity read that vault          entry 28',
    '  Storage Account Contributor                      rg-azl-new   make the storage account of the witness                 entries 28, 29',
    '  Azure Connected Machine Onboarding               rg-azl-new   register a server with Azure Arc                        entry 27',
    '  Azure Connected Machine Resource Administrator   rg-azl-new   manage the registered servers and their extensions      entries 27, 28',
    '  Contributor                                      rg-azl-old   remove the old cluster''s records, and this group        entries 25, 30',
    '  Owner of the apps AZL-OLD and AZL-OLD.arc        Entra ID     remove the old cluster''s two registration apps          entry 30',
    '  NOT given in Azure: any right on the subscription, on any other resource group, or in Entra ID beyond these two apps.',
    '',
    '  IN ACTIVE DIRECTORY, to consultant@corp.example',
    '  Right                                            On                              What it lets the account do                  Needed for',
    '  -----                                            --                              ---------------------------                  ----------',
    '  Create a unit, and full control of that unit     OU=Servers,DC=corp,DC=example   make OU=AZL-NEW and the account in it        entry 28',
    '  Delete this computer account                     AZL-OLD$, CAU-AZL-OLD$          delete the old cluster''s own two accounts    entry 30',
    '  Delete this computer account                     AZL-N1$, AZL-N2$, AZL-N3$       delete the accounts of its three servers     entries 25, 30',
    '  Delete this DNS record                           5 records, zone corp.example    delete the records of those five names       entries 25, 30',
    '  Write the delegation of this computer account    HV-NODE-01$ and the 3 nodes     the link of chapter 1 (phase 2)              chapter 1',
    '  NOT given in Active Directory: membership of Domain Admins or of any other group; no right on any other account, unit or record.',
    '',
    '  ON THE SERVERS, to consultant@corp.example',
    '  Administrator, and full control of the cluster   HV-NODE-01, AZL-N1 to AZL-N3    manage these four servers and the cluster    entries 24, 25, 30'
            )
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'to give: 10 rights in Azure, 5 in the directory, administrator on 4 servers; the page HyperV-Node.rights-to-give.html is there'
        },
        @{
            Id = '21.4'; Name = 'The subscription'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'registers the resource providers that are not registered, and makes the resource group for',
                'the new cluster when it is not there. You do this once yourself, so that the consultant',
                'needs no right on the whole subscription.'
            )
            Why = @(
                'Microsoft: "To register, you must be an owner or contributor on your subscription. You can',
                'also ask an administrator to register."'
            )
            Risk = @()
            Command = 'Register-AzResourceProvider (each one that is missing); New-AzResourceGroup -Name rg-azl-new -Location eastus'
            Shows = @()
            Ask = 'Register 2 resource providers and make the resource group rg-azl-new?'
            Word = ''
            Hint = ''
            Reads = '13 of 13 providers are registered; the resource group rg-azl-new is there'
        },
        @{
            Id = '21.5'; Name = 'Rights in Azure'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'gives consultant@partner.example the ten rights of the list "IN AZURE" above: eight roles on',
                'the resource group rg-azl-new, the role Contributor on the old cluster''s resource group',
                'rg-azl-old, and ownership of the old cluster''s two registration apps. The list is shown',
                'again, right above the question.'
            )
            Why = @(
                'these are the rights the deployment and the take-down need, each at the smallest place where',
                'it works.'
            )
            Risk = @(
                'the account can then deploy and delete in these two resource groups, and nowhere else.'
            )
            Command = 'New-AzRoleAssignment -SignInName consultant@partner.example -RoleDefinitionName <role> -ResourceGroupName <group>; Add-AzADAppOwner'
            Shows = @()
            Ask = 'Give consultant@partner.example these 10 rights in Azure?'
            Word = 'consultant@partner.example'
            Hint = 'the sign-in name of the account (consultant@partner.example)'
            Reads = 'Azure lists the 9 role assignments for consultant@partner.example, and the account as an owner of both apps'
        },
        @{
            Id = '21.6'; Name = 'Rights in Active Directory'
            Marks = @(
                'CHANGES ACTIVE DIRECTORY'
            )
            What = @(
                'gives consultant@corp.example the five rights of the list "IN ACTIVE DIRECTORY" above, each',
                'on the one object it names. Each is shown as the command a domain administrator would type,',
                'right above the question.'
            )
            Why = @(
                'the directory rights of the work, on the objects of the work only. The account does not',
                'become a domain administrator.'
            )
            Risk = @(
                'the account can then delete the five named computer accounts and the five named DNS records,',
                'and make one unit.'
            )
            Command = 'dsacls "<the object>" /G "CORP\consultant:<the right>" (one line per right, each shown)'
            Shows = @()
            Ask = 'Give consultant@corp.example these 5 rights in Active Directory?'
            Word = 'consultant@corp.example'
            Hint = 'the sign-in name of the account (consultant@corp.example)'
            Reads = 'the access lists show the 5 rights for consultant@corp.example, and no other change'
        },
        @{
            Id = '21.7'; Name = 'Administrator on the servers'
            Marks = @(
                'CHANGES THE OLD CLUSTER''S NODES'
            )
            What = @(
                'adds consultant@corp.example to the group Administrators of this server and of each node of',
                'the old cluster, and gives the account full control of the cluster AZL-OLD.'
            )
            Why = @(
                'pausing a node, taking it out and destroying the cluster are the work of an administrator of',
                'the cluster.'
            )
            Risk = @(
                'the account can then do anything on these four servers.'
            )
            Command = 'Add-LocalGroupMember -Group Administrators -Member CORP\consultant; Grant-ClusterAccess -User CORP\consultant -Full'
            Shows = @()
            Ask = 'Make consultant@corp.example an administrator of HV-NODE-01, AZL-N1, AZL-N2 and AZL-N3?'
            Word = ''
            Hint = ''
            Reads = 'the account is in the group Administrators on 4 of 4 servers, and has full control of the cluster'
        },
        @{
            Id = '21.8'; Name = 'Record and verify'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes HyperV-Node.rights-given.json: every right that was given, to which account, where,',
                'when and by whom. Then it runs the reads of entry 20 for the two accounts once more.'
            )
            Why = @(
                'what was given for the work is taken back after the work: "Take the rights back" removes',
                'exactly what this record names.'
            )
            Risk = @()
            Command = '(writes one file; then the reads of entry 20)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '37 of 37 lines OK for the two accounts; the record names 19 rights given'
        }
    )
}
