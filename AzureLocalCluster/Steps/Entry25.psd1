# Entry 25 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 25
    Title = 'Hand the paused node to the new cluster (it stays paused in the old one)'
    Page = 'Hand the paused node to the new cluster (it stays paused in the old one)'
    Runs = 'the loaner, through a remote session to a node of the old cluster'
    Kind = 'It reads the old cluster, and writes into the parameters file which server the paused node is.'
    Lead = @(
        'Microsoft takes no node out of an Azure Local system: "It isn''t possible to permanently',
        'remove a node from a system." So the node that entry 24 paused is not removed. It stays a',
        'member of the old cluster, paused, for the rest of the work, and its server is what the new',
        'cluster is made on. This entry reads that the old cluster holds without it, and names it as',
        'a server of the plan. Nothing of the node is deleted in the old cluster, in the directory or',
        'in Azure: that is the work of entry 30, when the old cluster is taken down.'
    )
    Back = @(
        'Nothing was changed on a server. Until entry 27 installs the server anew, entry 24 can',
        'resume the node.'
    )
    Steps = @(
        @{
            Id = '25.1'; Name = 'Check'
            Marks = @()
            What = @(
                'reads that AZL-N1 is the node this wizard paused (the record of entry 24), that it is still',
                'paused and owns nothing, that it is out of the VM placement, that the other nodes hold the',
                'cluster with the witness, and that every volume is online.'
            )
            Why = @(
                'the server is given to the new cluster only when the old cluster is seen to hold without it.'
            )
            Risk = @()
            Command = 'Get-ClusterNode; Get-ClusterGroup; Get-ClusterQuorum; Get-ClusterSharedVolume (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 is paused by this wizard and empty; AZL-N2 and AZL-N3 hold the cluster'
        },
        @{
            Id = '25.2'; Name = 'The server of the plan'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'reads the service tag of AZL-N1 and finds the server of the parameters file that carries it',
                '(AZN-01): the paused node is that server. It writes into the parameters file under which',
                'name that server is reached today, and that it is a paused node of AZL-OLD: entry 26 then',
                'reads it as it is, and never clears its data drives while its old system runs, because those',
                'drives still belong to the pool of the old cluster.'
            )
            Why = @(
                'from here on the wizard knows the server by its service tag, whatever its name is.'
            )
            Risk = @()
            Command = '(reads the service tag; writes the parameters file on this server)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 (service tag ABC1231) is server 1 of the plan: AZN-01'
        },
        @{
            Id = '25.3'; Name = 'What stays'
            Marks = @()
            What = @(
                'shows what stays in the old cluster for the rest of the work: the node AZL-N1, paused, and',
                'from the install on down; its computer account, its DNS record and its machine record in',
                'Azure; its drives in the pool, as missing. Every volume has one copy less until the old',
                'cluster is taken down. Entry 30 removes all of it with the cluster.'
            )
            Why = @(
                'nobody should take a paused node, or a volume that reads Warning, for a fault during these',
                'days.'
            )
            Risk = @()
            Command = '(reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the old cluster runs on AZL-N2 and AZL-N3; AZL-N1 stays its paused node until entry 30'
        }
    )
}
