# Step 7 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 7
    Title = 'Check the requirements'
    Runs = 'the loaner'
    Kind = 'It reads, and writes one page. Its first task installs the tools for the reads on this server, after your yes.'
    Lead = @(
        'The first thing of chapter 2, before anything is planned or changed. Is the Azure',
        'subscription ready, and may the person who will do the work do all of it, with the account',
        'in Azure and with the account in Active Directory? Every right and every requirement is one',
        'line, OK or MISSING, and a missing one says what gives it and who can give it.'
    )
    Back = @(
        'Nothing was changed.'
    )
    Tasks = @(
        @{
            Id = '7.1'; Name = 'The tools of this server'
            Marks = @(
                'CHANGES THIS SERVER'
            )
            What = @(
                'reads which tools for Azure and for Active Directory are on this server: the PowerShell',
                'modules Az.Accounts, Az.Resources, Az.KeyVault and Az.Storage, Microsoft''s own readiness',
                'checker for Azure Local and its tool that prepares Active Directory for a deployment, and',
                'the Windows features with the commands for Active Directory, DNS and Group Policy (that tool',
                'needs the last one to make the unit block the policies from above). With Hyper-V, which',
                'chapter 1 sets up, these are all the tools that a later step needs on this server: what a',
                'later step runs on a node or on the new server comes with the system there. When one is',
                'missing it says which, asks once, and installs the missing ones: the modules from the',
                'PowerShell Gallery, the features from Windows itself. Then it reads that each module carries',
                'a valid signature of Microsoft.'
            )
            Why = @(
                'the reads of this step sign in to Azure and read Active Directory. A plain Windows Server',
                'has none of these tools: without them every later line could only say NOT CHECKED.'
            )
            Risk = @(
                'it adds PowerShell modules for all users of this server, and Windows features that bring',
                'commands only: no role, no service, no restart. To take them away again: Uninstall-Module',
                'and Remove-WindowsFeature with the names shown.'
            )
            Command = 'Install-PackageProvider; Install-Module <missing>; Install-WindowsFeature <missing>'
            Shows = @()
            Ask = 'Install the 9 missing tool(s) on this server?'
            Word = ''
            Hint = ''
            Reads = 'the 6 modules (each signed by Microsoft) and the 3 Windows features are on this server'
        },
        @{
            Id = '7.2'; Name = 'Who and where'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'you sign in to Azure with a code that is shown here: you open the page it names in a browser',
                'on any device and type the code. The sign-in is for this PowerShell window only: nothing of',
                'it is kept on this server. Then you choose, each from a list that is read: the subscription,',
                'the resource group in the region (or a new one, with its name), and an OU in Active',
                'Directory. You say what that OU is: the place in which step 15 makes the unit of the new',
                'cluster, or the OU that was made for the new cluster beforehand. An OU made beforehand must',
                'hold no computer and no OU of its own, and is read for that at once. This version works',
                'in one region, East US: it is told, not asked. Two people take part in the work: an',
                'administrator, who gives the rights, and the person who does the work, on an account that is',
                'no administrator. You say which of the two you are, or that you are both, with this one',
                'account. An administrator names the two accounts of the other person, in Active Directory',
                'and in Azure (one sign-in name, or two: a consultant often has a guest account in Azure),',
                'and each is read: it is there and it is enabled. The answers go into the parameters file:',
                'later steps do not ask them again.'
            )
            Why = @(
                'a right is the right of one account at one place: the check needs to know both. As a rule',
                'the rights are given by one account and used by another: the wizard must know which of them',
                'sits here. A choice from a list that was read cannot be mistyped.'
            )
            Risk = @()
            Command = 'Connect-AzAccount; Get-AzSubscription; Get-AzResourceGroup; Get-AzADUser; Get-AD* (reads)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the parameters file holds both people, the subscription Production, the group rg-azl-new (new) in East US, and the place of the unit'
        },
        @{
            Id = '7.3'; Name = 'The Azure subscription'
            Marks = @()
            What = @(
                'reads the subscription that task 7.2 chose, with its sign-in. Six lines, each OK, MISSING or',
                'NOT CHECKED: the subscription is enabled; the 13 resource providers that Microsoft names are',
                'registered; East US takes Azure Local (read from the list of Azure itself); the resource',
                'group is there, or its name is free; no policy refuses the kinds of resource that a',
                'deployment makes (Azure itself is asked: the wizard judges no policy); no lock refuses new',
                'resources. A line that is not OK says what gives it, and who can. The step reads on after',
                'such a line: this task then reads GAPS in the table, never OK.'
            )
            Why = @(
                'a subscription that is not ready stops the work at its first task in Azure, after a server',
                'has already been erased.'
            )
            Risk = @()
            Command = 'Get-AzSubscription; Get-AzResourceProvider; Get-AzResourceGroup; Get-AzResourceLock'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '6 of 6 lines are OK'
        },
        @{
            Id = '7.4'; Name = 'The rights of the Azure account'
            Marks = @()
            What = @(
                'reads the roles that hold for the account in Azure of the person who does the work: its own,',
                'those of the groups it is in, and those that come down from the subscription. Eight lines,',
                'one per role that Microsoft names for a deployment, on the resource group of the new',
                'cluster: Azure Stack HCI Administrator, Reader, Key Vault Data Access Administrator, Key',
                'Vault Secrets Officer, Key Vault Contributor, Storage Account Contributor, Azure Connected',
                'Machine Onboarding and Azure Connected Machine Resource Administrator. A role is held when',
                'it is given, or when the roles that are given cover every right of it: an owner holds most',
                'of them without their names, but not the rights on the data of the vault. While the resource',
                'group is not made yet, the roles are read at the subscription. Step 8 gives what is missing.',
                'The rights in Azure for the take-down of the old cluster are not read in this version.'
            )
            Why = @(
                'a missing role shows itself hours into the work otherwise, as an error of Azure that names',
                'no role.'
            )
            Risk = @()
            Command = 'Invoke-AzRestMethod GET: roleAssignments, roleDefinitions (reads)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '8 of 8 lines are OK'
        },
        @{
            Id = '7.5'; Name = 'The rights of the Active Directory account'
            Marks = @()
            What = @(
                'reads, from the access list of the place that you named in task 7.2, whether the Active',
                'Directory account of the person who does the work may make units there: the right in the',
                'directory that step 8 gives in this version. A right counts when the access list gives it to',
                'the account itself; an administrator of the domain who sits at this console holds it through',
                'its group. The rights on the old cluster (to delete its own account, the accounts of its',
                'roles and of its nodes, and their DNS records) and what the link of chapter 1 needs (the',
                'delegation of computer accounts) are not read in this version.'
            )
            Why = @(
                'Active Directory says nothing until the task that needs the right. This was the trouble of',
                'chapter 1: it must not come back.'
            )
            Risk = @()
            Command = '(reads the access list of that place: reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '1 of 1 lines are OK'
        },
        @{
            Id = '7.6'; Name = 'Its rights on the servers'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'asks which cluster is the old one, and keeps that answer in the parameters file. Then it',
                'reads that the Active Directory account is an administrator of this server and of every node',
                'of the old cluster, and may manage the cluster: pause a node, take the cluster down. An',
                'account counts when it is in the group Administrators of a server itself, or through one of',
                'its groups of the directory. A server or a cluster that cannot be read is NOT CHECKED, never',
                'OK, and the step reads on. A right that is missing is named with who gives it.'
            )
            Why = @(
                'the first steps that change something act on the old cluster.'
            )
            Risk = @()
            Command = 'Get-ClusterAccess; the members of the group Administrators on each server (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'administrator of HV-NODE-01 and of 3 of 3 nodes; full control of the cluster AZL-OLD'
        },
        @{
            Id = '7.7'; Name = 'Other requirements'
            Marks = @()
            What = @(
                'reads what this server needs for the work, and changes nothing: that the tools of the work',
                'are there (task 7.1 installs them); that it reaches every node of the old cluster on port',
                '5985, the iDRAC of every server of the plan on its port (443 unless the plan names another)',
                'and the addresses of Microsoft''s list for the region that can be tried by address and port',
                '(behind a proxy none: task 13.4 reads the way through it); that its clock agrees with the',
                'first time server of the plan that answers; and that the install image of the plan is there,',
                'named as Microsoft''s deployment media and big enough for one. What is not named yet (the old',
                'cluster before task 7.6, the plan before step 9) reads NOT CHECKED until it is.'
            )
            Why = @(
                'everything that is not a right, and still stops the work.'
            )
            Risk = @()
            Command =
    'Get-WindowsFeature; Get-Module; a connect to each node (5985), iDRAC (its port) and address of the list; w32tm /stripchart (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads =
    'the tools are there; 2 of 2 nodes and 2 of 2 iDRACs answer; 73 of 73 addresses answer; the clock is 0.2 s off; the image is deployment media'
        },
        @{
            Id = '7.8'; Name = 'The result'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'writes HyperV-Node.rights.html next to the script: what the tasks of this step read in this',
                'run, every right and requirement as one line, OK, MISSING or NOT CHECKED. A line that is not',
                'OK says what sets it right. A task of this step that did not read in this run, or that is',
                'still a dry run in this version, stands in the page as NOT CHECKED: the page never reads as',
                'ready on less than the step. Every later step of chapter 2 reads the rights it needs again',
                'before its first change.'
            )
            Why = @(
                'one page to hand to the people who grant rights, before the work starts and not in the',
                'middle of it.'
            )
            Risk = @()
            Command = '(writes one HTML file; no server is touched)'
            Shows = @(
    '  Right or requirement                                    Account                      Where                            Result',
    '  --------------------                                    -------                      -----                            ------',
    '  Azure Stack HCI Administrator                           consultant@partner.example   resource group rg-azl-new        OK',
    '  Reader                                                  consultant@partner.example   resource group rg-azl-new        OK',
    '  ... 6 more roles of Microsoft''s list                    consultant@partner.example   resource group rg-azl-new        OK',
    '  Remove the old cluster''s records and its group          consultant@partner.example   resource group rg-azl-old        OK',
    '  Remove the two registration apps of the old cluster     consultant@partner.example   Entra ID                         OK',
    '  13 resource providers registered                        (the subscription)           subscription Production          OK',
    '  Make a unit and an account, set their rights            consultant@corp.example      OU=Servers,DC=corp,DC=example    OK',
    '  Delete the accounts of the old cluster and its nodes    consultant@corp.example      5 accounts, each named           OK',
    '  Delete the DNS records of the old cluster               consultant@corp.example      5 records, each named            OK',
    '  Administrator of this server and of the 3 nodes         consultant@corp.example      HV-NODE-01, AZL-N1 to AZL-N3     OK',
    '  ... 26 more lines'
            )
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the page is there: 37 lines, 37 OK, 0 MISSING'
        }
    )
}
