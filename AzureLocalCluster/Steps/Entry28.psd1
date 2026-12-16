# Entry 28 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 28
    Title = 'Form the new cluster from one server'
    Page = 'Form the new cluster from one server'
    Runs = 'the loaner, signed in to Azure, and the new server'
    Kind = 'It changes Azure, Active Directory and the new server: the cluster is formed.'
    Lead = @(
        'The first server becomes the new Azure Local cluster. Every value comes from the parameters',
        'file. The entry makes what is still missing in Azure and in the directory, lets Azure',
        'validate the plan, and only then lets Azure form the cluster.'
    )
    Back = @(
        'Before step 28.4: remove what was made, each object is listed. After it: install the server',
        'again (entry 27) and form again.'
    )
    Steps = @(
        @{
            Id = '28.1'; Name = 'Azure'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'makes what the deployment needs and is not there yet: the vault for the secrets, and the',
                'rights of the server''s own identity on the resource group. Each is shown by name before the',
                'question.'
            )
            Why = @(
                'the identity of the server exists only since its registration, so its rights cannot be given',
                'earlier. A missing one makes Azure''s validation fail late.'
            )
            Risk = @()
            Command = 'New-AzKeyVault -Name azl-new-kv; New-AzRoleAssignment (the identity of AZN-01, 4 roles on rg-azl-new)'
            Shows = @()
            Ask = 'Make the vault azl-new-kv and give the identity of AZN-01 its 4 roles?'
            Word = ''
            Hint = ''
            Reads = 'the vault is there; the identity of AZN-01 holds its 4 roles on rg-azl-new'
        },
        @{
            Id = '28.2'; Name = 'Directory'
            Marks = @(
                'CHANGES ACTIVE DIRECTORY'
            )
            What = @(
                'makes the unit of the parameters file in Active Directory and the deployment account in it,',
                'with the password you type twice. When your account may not do that, the commands are saved',
                'as a file for a domain administrator, as phase 2 does.'
            )
            Why = @(
                'Azure Local joins its servers to the domain in a unit of its own, under an account that may',
                'do that and nothing else.'
            )
            Risk = @()
            Command = 'New-HciAdObjectsPreCreation (Microsoft''s preparation module): the unit OU=AZL-NEW and the account azl-new-deploy'
            Shows = @()
            Ask = 'Make the unit OU=AZL-NEW and its deployment account azl-new-deploy?'
            Word = ''
            Hint = ''
            Reads = 'the unit and the account are there; the account has its rights on the unit and no others'
        },
        @{
            Id = '28.3'; Name = 'Validate'
            Marks = @(
                'ASKS AZURE'
            )
            What = @(
                'Azure''s own validation runs on the server with the parameters, about 20 minutes. Every line',
                'of its answer is shown. A critical line stops the entry here; a warning is shown and asked.'
            )
            Why = @(
                'it is the last gate. What it refuses, the deployment would refuse two hours later.'
            )
            Risk = @()
            Command = 'the deployment settings are sent to Azure in validate mode'
            Shows = @()
            Ask = 'Let Azure validate the plan for AZL-NEW?'
            Word = ''
            Hint = ''
            Reads = 'Azure''s validation: 11 groups, all passed'
        },
        @{
            Id = '28.4'; Name = 'Deploy'
            Marks = @(
                'FORMS THE CLUSTER'
            )
            What = @(
                'Azure forms the cluster AZL-NEW from AZN-01: the pool on its drives, the system''s volumes,',
                'the cluster, and its services in Azure. About two to three hours. The step shows the part',
                'that runs. A part that fails is shown with Azure''s own words, and the deployment goes on',
                'from there once the cause is fixed.'
            )
            Why = @(
                'this is the new cluster.'
            )
            Risk = @(
                'the data drives of the server are taken into the pool. To start over, the server is',
                'installed again (entry 27).'
            )
            Command = 'the same deployment settings are sent to Azure in deploy mode'
            Shows = @()
            Ask = 'Form the cluster AZL-NEW now?'
            Word = 'AZL-NEW'
            Hint = 'the name of the cluster (AZL-NEW)'
            Reads = 'Azure reports the deployment as Succeeded'
        },
        @{
            Id = '28.5'; Name = 'Verify'
            Marks = @()
            What = @(
                'reads the cluster (one node, up), the pool (healthy), the system''s volumes, and Azure: the',
                'system is connected, its custom location and its resource bridge are there.'
            )
            Why = @(
                'a deployment that says Succeeded is proven by what the cluster and Azure show.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-StoragePool; Get-VirtualDisk; the system''s record in Azure (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-NEW: 1 node up, pool healthy, 2 volumes healthy; Azure shows it Connected'
        },
        @{
            Id = '28.6'; Name = 'Places for the VMs'
            Marks = @(
                'CHANGES THE NEW CLUSTER'
            )
            What = @(
                'makes one volume for the workloads, and records the switch for the VMs and the VLANs that',
                'the VMs of the old cluster use.'
            )
            Why = @(
                'phase 5 moves a VM only to a cluster that has a volume for it and a switch of the same name.'
            )
            Risk = @()
            Command = 'New-Volume -FriendlyName UserStorage_1 -FileSystem CSVFS_ReFS'
            Shows = @()
            Ask = 'Make the volume UserStorage_1 (2.9 TB) on AZL-NEW?'
            Word = ''
            Hint = ''
            Reads = 'the volume UserStorage_1 is there and healthy; the switch for the VMs has the name the old cluster uses'
        }
    )
}
