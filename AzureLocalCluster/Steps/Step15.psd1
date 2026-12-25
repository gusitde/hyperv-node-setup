# Step 15 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 15
    Title = 'Form the cluster'
    Runs = 'the loaner, signed in to Azure, and the new server'
    Kind = 'It changes Azure, Active Directory and the new server: the cluster is formed.'
    Lead = @(
        'The first server, or the first two, become the new Azure Local cluster: the parameters file',
        'says how many, and every other value too. The step makes what is still missing in Azure and',
        'in the directory, lets Azure validate the plan, and only then lets Azure form the cluster.'
    )
    Back = @(
        'Before task 15.4: remove what was made, each object is listed. After a deployment that stopped:',
        'remove the cluster in Azure, switch the server off at its iDRAC, install it again (step 14: it',
        'leaves a server that still answers as it is), and choose this step again. A cluster that was',
        'formed is not taken back: step 14 installs none of its nodes again.'
    )
    Tasks = @(
        @{
            Id = '15.1'; Name = 'Directory'
            Marks = @(
                'CHANGES ACTIVE DIRECTORY'
            )
            What = @(
                'makes the unit of the parameters file in Active Directory and the deployment account in it,',
                'with the password you type twice. Microsoft''s own tool does it: the unit blocks the policies',
                'from above, and the account gets its rights on the unit. The password is kept for this run',
                'alone: the next task puts it into the vault. When your account may not make both, the',
                'commands are saved as a file for a domain administrator, as step 2 does. A unit that is',
                'there already and whose own access list denies the account one of its rights stops the task',
                'before anything is made: Microsoft''s tool takes no such entry out, a person does.'
            )
            Why = @(
                'Azure Local joins its servers to the domain in a unit of its own, under an account that may',
                'do that and nothing else.'
            )
            Risk = @()
            Command = 'New-HciAdObjectsPreCreation (Microsoft''s preparation module): the unit and the account of the new cluster'
            Shows = @()
            Ask = 'Make the unit OU=AZL-NEW and its deployment account azl-new-deploy?'
            Word = ''
            Hint = ''
            Reads = 'the unit and the account are there; the account holds its rights on the unit; the directory takes its password'
        },
        @{
            Id = '15.2'; Name = 'Azure'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'makes what the deployment needs in Azure and is not there yet, as Microsoft''s own template',
                'does: the vault for the secrets, its two secrets (the local administrator of the server and',
                'the deployment account, each with the password that was typed and proven in this run), and',
                'four roles on the resource group: three for the server''s own identity, one for Azure Local''s',
                'own service. A start with two servers needs a witness too: its storage account, and the key of',
                'it as the third secret. Each is shown by name before the question, and all of it is read back.'
            )
            Why = @(
                'the identity of the server exists only since its registration, so its rights cannot be given',
                'earlier. A missing one makes Azure''s validation fail late.'
            )
            Risk = @()
            Command = 'the vault and its 2 secrets; New-AzRoleAssignment (4 roles on the resource group)'
            Shows = @()
            Ask = 'Make the vault azl-new-kv, write its two secrets and give the 4 roles on rg-azl-new?'
            Word = ''
            Hint = ''
            Reads = 'the vault is there with its 2 secrets; the identity of AZN-01 holds its 3 roles and the service its role'
        },
        @{
            Id = '15.3'; Name = 'Validate'
            Marks = @(
                'CHANGES AZURE',
                'CHANGES THE NEW SERVER'
            )
            What = @(
                'reads the ports of the server and asks which of them the cluster uses, and reads that what a',
                'deployment needs is there: the server registered in the resource group and connected, its',
                'roles, the two secrets (three with two servers); and, when this server stands in their',
                'network, that the six addresses are free. Then, as Microsoft''s create-cluster template does,',
                'it adds the server (its device record), waits until Azure has installed its four extensions',
                'there (minutes; Azure refuses a plan before) and, where servers have different versions of',
                'one, until Azure has raised the older. It makes the empty record of the cluster. Where an',
                'earlier test of Azure left its VLAN on a port for storage, the task sets it to 0, because Azure',
                'takes no such port: that port starts again, a few seconds. Then it sends the plan in validate',
                'mode: Azure runs its own validation on the server. On the way Azure joins the server to the',
                'domain, restarts it and tests once more: 20 to 45 minutes in all. Every look is shown with its',
                'time, each part as Azure reports it, and what Azure refuses in Azure''s own words. Do not run',
                'this task or task 15.4 in a second window meanwhile.'
            )
            Why = @(
                'it is the last gate. What it refuses, the deployment would refuse two hours later. It makes',
                'no cluster, no pool and no switch: the data drives of the server stay as they are.'
            )
            Risk = @()
            Command = 'the records of server and cluster in Azure; VLANID 0 on the ports for storage; the plan in validate mode'
            Shows = @()
            Ask = 'Let Azure validate the plan for AZL-NEW?'
            Word = ''
            Hint = ''
            Reads = 'Azure reports the validation of the plan as Succeeded'
        },
        @{
            Id = '15.4'; Name = 'Deploy'
            Marks = @(
                'FORMS THE CLUSTER'
            )
            What = @(
                'Azure forms the new cluster from its server, or from its two servers: it makes the pool on',
                'the data drives and the volumes of the system, forms the cluster and brings up its services',
                'in Azure. About two to three hours. The settings that Azure validated are sent unchanged: a',
                'value that you changed in step 9 since then is not in them. As long as no deployment has begun,',
                'task 15.3 validates it first. A deployment that stopped keeps the values it began with.',
                'With ports for storage the task first takes away the VLAN that Azure''s own test left on them,',
                'and asks for the password of the servers for that when this run does not know it: those ports',
                'start again, a few seconds each. The task shows each part as Azure reports it. This window may',
                'be closed: Azure goes on, and the task finds the deployment again. A part that fails is shown',
                'in Azure''s own words, and the deployment goes on from there when the cause is mended. Do not',
                'run this task in a second window meanwhile.'
            )
            Why = @(
                'this is the new cluster.'
            )
            Risk = @(
                'the data drives of the server are taken into the pool. To start over after a deployment that',
                'stopped, the cluster is removed in Azure, the server is switched off at its iDRAC and installed',
                'again (step 14), and this step is chosen again. A formed cluster is not taken back.'
            )
            Command = 'the settings that Azure validated are sent again, in deploy mode'
            Shows = @()
            Ask = 'Form the cluster AZL-NEW now? Its server and its data drives then belong to it.'
            Word = 'AZL-NEW'
            Hint = 'the name of the cluster (AZL-NEW)'
            Reads = 'Azure reports the deployment as Succeeded'
        },
        @{
            Id = '15.5'; Name = 'Verify'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'reads what the formed cluster shows, in seven lines. In Azure: the deployment says',
                'Succeeded, the cluster is connected, its place for VMs and its bridge to Azure are there. On',
                'the server: every node is up, the pool and every volume are healthy. With two servers an',
                'eighth line reads the witness. A line that cannot be read says so, and is never taken for a',
                'good one. When Azure says that the cluster is formed, the parameters file gets a note of it:',
                'from then on steps 13 and 14 refuse the servers of this cluster.'
            )
            Why = @(
                'a deployment that says Succeeded is proven by what the cluster and Azure show.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-StoragePool; Get-VirtualDisk; the cluster in Azure (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '7 of 7 lines are OK'
        },
        @{
            Id = '15.6'; Name = 'Places for the VMs'
            Marks = @()
            What = @(
                'reads the volume for the workloads that Azure made at the deployment, and the virtual switch',
                'for the VMs, and keeps both in the parameters file. It makes nothing on the cluster.'
            )
            Why = @(
                'a VM is moved only to a cluster that has a volume for it and a switch for its network: the',
                'move reads them here.'
            )
            Risk = @()
            Command = 'Get-ClusterSharedVolume; Get-VMSwitch (reads only); the parameters file'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '2 of 2 lines are OK'
        }
    )
}
