# The catch-up (letter C of the first page): what the wizard shows for it and for each of its tasks.
# Does: the few words of a task in the list before the tasks. The other keys are those of a step (Steps/Step7.psd1 to Step18.psd1).
@{
    Key = 'C'
    Title = 'Catch up with a cluster that was built without this wizard'
    Runs = 'this server, which asks the clusters from here'
    Kind = 'It changes no server. It writes files of its own: one page, and after your yes the parameters.'
    Lead = @(
        'The new cluster was built without this wizard, in the portal of Azure for example. The',
        'wizard then knows only what was planned. This part reads what is there now: the new',
        'cluster, the old cluster and this server. It takes the real names and addresses over',
        'into the parameters file, and shows what is left to do, in the order of the work. The',
        'steps after it then work as if the wizard had built the cluster. It can be run again at',
        'any time.'
    )
    Back = @(
        'the files as they were are kept next to the script, with "before-catchup" in their',
        'names. Put them back in their place to undo it.'
    )
    Tasks = @(
        @{
            Id = 'CU.1'; Name = 'What this wizard knows'
            Does = 'it reads its own files, and asks no server'
            Marks = @()
            What = @(
                'reads the files next to the script: the settings, the record of the server that step 11',
                'took out of the old cluster, the parameters of the new cluster, the marks of the steps,',
                'and the records of the VMs that were moved.'
            )
            Why = @(
                'nothing is asked twice: what is noted here is proposed in the tasks after it. A file',
                'that cannot be read is named, and never taken for an empty one.'
            )
            Command = 'Get-Content HyperV-Node.*.json (reads only)'
            Ask = ''
        },
        @{
            Id = 'CU.2'; Name = 'The new cluster'
            Does = 'it asks which one it is, and reads it'
            Marks = @()
            What = @(
                'asks which cluster is the new one, from the clusters that Active Directory knows, finds',
                'one of its servers, and reads the cluster through a remote session to it: its servers',
                'with their service tags, the version of its system, where it lives in Azure, its',
                'networks, its storage, its witness and its time servers. A cluster that is no Azure',
                'Local system is refused.'
            )
            Why = @(
                'read from the cluster itself these values are right; typed from memory they are a guess.',
                'Its servers are known by their service tags from then on, so that no later step',
                'installs one of them again.'
            )
            Command = 'Get-ClusterNode; Get-StampInformation; Get-AzureStackHCI; Get-NetIntent (reads only)'
            Ask = ''
        },
        @{
            Id = 'CU.3'; Name = 'The old cluster'
            Does = 'it asks which one it is, and reads its servers and their VMs'
            Marks = @()
            What = @(
                'asks which cluster is the old one, and reads each of its servers and every VM on them:',
                'its memory, its disks, its state. When there is no old cluster any more, that is an',
                'answer too.'
            )
            Why = @(
                'what is left to move is what is there now, not what a list of last week says. A server',
                'that cannot be read is named: its VMs count as not known, and never as none.'
            )
            Command = 'Get-ClusterNode; Get-VM -ComputerName <each server> (reads only)'
            Ask = ''
        },
        @{
            Id = 'CU.4'; Name = 'This server'
            Does = 'it reads the VMs on this server, and where each came from'
            Marks = @()
            What = @(
                'reads the VMs on this server, and from the record of step 5 which of them came from a',
                'cluster. The test VM of step 1 is not counted.'
            )
            Why = @(
                'a VM that came from the old cluster waits here for the new one. A VM that this wizard',
                'did not bring is named, and stays yours to decide.'
            )
            Command = 'Get-VM (reads only)'
            Ask = ''
        },
        @{
            Id = 'CU.5'; Name = 'Take over what is there'
            Does = 'it shows what was planned next to what was read, asks, and writes the parameters'
            Marks = @(
                'WRITES FILES'
            )
            What = @(
                'shows every value of the plan that differs from what was read, and asks. After your yes',
                'the parameters file holds the real names, service tags, addresses and places in Azure,',
                'it is noted that the new cluster is formed, and the steps that led to it (7 to 10 and 12',
                'to 15) are marked as done without this wizard; step 9 only when the file lacks nothing.',
                'The servers that join later stay as they were planned. A value that',
                'was not read is not written: the task names those that stay as planned. When there is no',
                'old cluster any more, its end is noted in the record of step 11 and in the list of step',
                '17 too: steps 13 and 14 do not hold its servers back after that.'
            )
            Why = @(
                'the later steps go by this file. With the names of the plan they would look for servers',
                'that do not exist, and step 14 would not know which servers carry the new cluster.'
            )
            Command = 'HyperV-Node.newcluster.json, HyperV-Node.phases.json (the files as they were are kept)'
            Ask = 'Write what was read into the parameters file?'
        },
        @{
            Id = 'CU.6'; Name = 'What is left'
            Does = 'it lists the work that is left, and writes the list as one page'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'adds up what the VMs need and what the new cluster has free, and lists the work that is',
                'left in its order: the VMs of the old cluster, the VMs of this server, the old cluster',
                'itself, and each of its servers on its way into the new one. The list and every line of',
                'this run are written as one page.'
            )
            Why = @(
                'the work goes on at the right place, and a cluster that is too small for all the VMs is',
                'found before the first of them moves.'
            )
            Command = 'HyperV-Node.catchup.html (one page, written next to the script)'
            Ask = ''
        }
    )
}
