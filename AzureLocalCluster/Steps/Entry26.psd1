# Entry 26 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 26
    Title = 'Prepare a server for the new cluster'
    Page = 'Prepare a server for the new cluster (its readiness; its data drives are cleared after the typed word)'
    Runs = 'the loaner, through a remote session to the server that becomes a node'
    Kind = 'It changes that server: what an earlier use left on its data drives is erased.'
    Lead = @(
        'Is the server ready to become a node of the new cluster? From the loaner, through a remote',
        'session: it reads the server, lets Microsoft''s own checker judge the hardware, tests the way',
        'to Azure, reads the cables, and at the end, after the typed word, clears the data drives of',
        'a server that is in no cluster. A node that this wizard paused (entry 24) is read as it is,',
        'and its data drives are not cleared here.'
    )
    Back = @(
        'None for the erase. Everything else only reads.'
    )
    Steps = @(
        @{
            Id = '26.1'; Name = 'Server'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'asks which server of the parameters file is prepared, and under which name that server is',
                'reached today (AZL-N1): the name of its Windows now, which is often not the name it gets in',
                'the new cluster. It reads the server through a remote session with your account: the model,',
                'the service tag, the Windows that runs, whether its cluster service runs, and its VMs. The',
                'service tag must be the one the parameters file names for this server. The name of today is',
                'kept in the parameters file, so that it is asked once.'
            )
            Why = @(
                'a node of a running cluster is prepared only when this wizard paused and emptied it (entry',
                '24), and a server that still has VMs never: the entry ends here for them. And the service',
                'tag proves that the session reached the server that was meant.'
            )
            Risk = @()
            Command = 'Invoke-Command AZL-N1: Get-CimInstance Win32_BIOS, Win32_ComputerSystem, Msvm_ComputerSystem; Get-Service ClusSvc (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 (tag ABC1234) is server 1 of the parameters; in no running cluster, no VM'
        },
        @{
            Id = '26.2'; Name = 'Hardware'
            Marks = @()
            What = @(
                'reads on AZL-N1 what a node needs, and judges four lines: UEFI, Secure Boot on, a TPM 2.0',
                'that is ready, virtualization on. Memory, processors and the network ports with their speed',
                'are shown as they are read: Microsoft''s own checker judges them in step 26.3. In this',
                'version what a port is cabled to is not read.'
            )
            Why = @(
                'what is wrong here is cheap to fix today and costs a day after the install.'
            )
            Risk = @()
            Command = 'Invoke-Command AZL-N1: Confirm-SecureBootUEFI; Get-Tpm; Get-NetAdapter -Physical (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '4 of 4 lines are OK; 256 GB, 2 processor(s), 4 of 6 port(s) up'
        },
        @{
            Id = '26.3'; Name = 'Readiness check'
            Marks = @()
            What = @(
                'runs Microsoft''s own checker for the hardware against AZL-N1, from this server, through a',
                'remote session, and shows every check that did not pass. The servers that start the cluster',
                'together are judged together when this entry knows their names of today: the checker is',
                'stricter with a server alone. A critical finding makes the line MISSING and the row GAPS; a',
                'warning is shown and counted. The checker keeps its own log and report on this server, in',
                'the folder HyperV-Node.checker next to the script.'
            )
            Why = @(
                'Azure runs the same checks before it forms the cluster. Here their answer comes hours',
                'earlier.'
            )
            Risk = @()
            Command = 'Invoke-AzStackHciHardwareValidation -PsSession <the sessions> -PassThru -OutputPath <the folder> (it reads)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '1 of 1 lines are OK'
        },
        @{
            Id = '26.4'; Name = 'Way to Azure'
            Marks = @()
            What = @(
                'the firewall test of AZL-N1, run on that server through a remote session, by Microsoft''s',
                'page on the firewall requirements. Seven lines: Microsoft''s own checker, asked for the',
                'region, reaches Azure, and nothing on the way opens the encrypted traffic; every address of',
                'Microsoft''s list for the region answers on its port (80 or 443); every address of the list',
                'of the maker of the server does; the names of Azure Arc resolve to public addresses; the',
                'time source answers; the proxy, when there is one, is of a kind that Azure Local takes; the',
                'other servers of the start answer on the ports that nodes use. The two lists are in the kit',
                'with the dates they name. A row with a star cannot be tried by name: it is counted and said.',
                'Nothing is changed: the step only tries to connect. This version tests the direct way and a',
                'plain proxy; a deployment through an Arc gateway needs fewer addresses and is not told',
                'apart.'
            )
            Why = @(
                'a closed firewall port is the most common reason a deployment stops, and it is found in two',
                'minutes here.'
            )
            Risk = @()
            Command =
    'Invoke-AzStackHciConnectivityValidation -PsSession <the session> -RegionName EastUS -PassThru; a connect to each address of the lists (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '7 of 7 lines are OK'
        },
        @{
            Id = '26.5'; Name = 'Cables and switch'
            Marks = @(
                'SWITCHES LLDP ON, AND OFF AGAIN'
            )
            What = @(
                'reads what every network port of AZL-N1 hears by LLDP: the switch, or the server, at the',
                'other end of each cable, and on which of its ports the cable ends. Windows hears nothing',
                'until its LLDP agent is on, so after your yes the agent is switched on for the ports that',
                'are up, for a minute at most, and switched off again where it was off. It judges: every port',
                'hears a device; the storage ports are cabled as the parameters say (to the other server of',
                'the start, or to switches); the other ports hear a switch; and, for storage through',
                'switches, the switch says a frame size of 9216 or more and priority flow control on priority',
                '3. A setting that a switch does not say by LLDP is NOT CHECKED, with what must hold on the',
                'switch. No switch is signed in to.'
            )
            Why = @(
                'a cable in the wrong port, and a switch port without the settings for RDMA, show themselves',
                'only when the cluster forms, or as slow storage weeks later.'
            )
            Risk = @(
                'while LLDP is on, the server sends its own LLDP messages on these ports. A switch only',
                'receives them.'
            )
            Command = 'Enable-NetLldpAgent; Get-NetLldpAgent; Disable-NetLldpAgent (on AZL-N1, each port that is up)'
            Shows = @()
            Ask = 'Switch LLDP on for the network ports of this server for a minute, and off again after the read?'
            Word = ''
            Hint = ''
            Reads = '3 of 3 lines are OK; LLDP is off again where it was off'
        },
        @{
            Id = '26.6'; Name = 'Data drives'
            Marks = @(
                'CHANGES THE SERVER AZL-N1',
                'ERASES 6 DRIVES'
            )
            What = @(
                'the last step of the entry, after every check. What an earlier use left on the data drives',
                'of AZL-N1 is removed (a pool, its volumes, a share on them), and the 6 drives of the list',
                'are CLEARED: every partition on them is deleted. The boot drive of its Windows is not',
                'touched. It is for a server that is in no cluster. The data drives of a node that this',
                'wizard paused are NOT cleared here: while its old system runs they belong to the pool of its',
                'old cluster. They are cleared after the install.'
            )
            Why = @(
                'a new Azure Local system takes only empty drives. Its own readiness check fails on a drive',
                'that is in a pool or holds a partition, and it cannot judge the drives until they are empty.'
            )
            Risk = @(
                'what is on these drives is gone for good. This step has no way back.'
            )
            Command = 'Remove-SmbShare; Remove-VirtualDisk; Remove-StoragePool; Clear-Disk -RemoveData -RemoveOEM (on AZL-N1, each drive by its id)'
            Shows = @(
    '  Drive Size    Type Now                                       What happens',
    '  ----- ----    ---- ---                                       ------------',
    '  0-5   1.46 TB SSD  were in the pool of the old cluster       CLEARED: each becomes an empty drive',
    '  6     224 GB  SSD  the boot drive of Windows (DELLBOSS VD)   never touched',
    '  The wizard cannot see what is on drives 0 to 5: their pool belonged to the old cluster.'
            )
            Ask = 'Erase the 6 data drives of AZL-N1 (service tag ABC1234)?'
            Word = 'ABC1234'
            Hint = 'the service tag of the server (ABC1234)'
            Reads = 'no pool and no volume on the data drives of AZL-N1; 6 drives are empty and can be pooled; its boot drive is as before'
        }
    )
}
