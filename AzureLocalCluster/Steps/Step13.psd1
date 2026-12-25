# Step 13 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 13
    Title = 'Check a server'
    Runs = 'the loaner, through a remote session to the server that becomes a node'
    Kind = 'It reads that server and erases nothing. Its last task, optional, can set two ports of your switches.'
    Lead = @(
        'Is the server ready to become a node of the new cluster? From the loaner, through a remote',
        'session: it reads the server, lets Microsoft''s own checker judge the hardware, tests the way',
        'to Azure, and reads the cables: for that, two of its tasks switch LLDP on for a minute. A',
        'node that is paused and empty (step 11) is read as it is. A node of the new cluster is',
        'refused. The data drives of the server are cleared after its install, in its new system',
        '(task 14.7).'
    )
    Back = @(
        'Nothing to undo on the server: the step reads it. What the optional task 13.7 sent to a switch is taken back with the',
        'lines in its file HyperV-Node.switch-<switch>-<address>-before-<time>.txt, next to the script.'
    )
    Tasks = @(
        @{
            Id = '13.1'; Name = 'Server'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'asks which server of the parameters file is prepared, and under which name that server is',
                'reached today: the name of its Windows now, which is often not the name it gets in the new',
                'cluster. It reads the server through a remote session with your account: the model, the',
                'service tag, the Windows that runs, whether its cluster service runs, and its VMs. The',
                'service tag must be the one the parameters file names for this server. By that tag the task',
                'then asks whether the server may be taken: the new cluster, once it is formed, and every old',
                'cluster that step 11 or step 17 knows are read for it. The name of today is kept in the',
                'parameters file, so that it is asked once.'
            )
            Why = @(
                'a node of an old cluster is prepared only when step 11 paused and emptied it, or found it',
                'paused and empty, or when step 17 released it. A node of the new cluster, and a server that',
                'still has VMs, never are: the step ends here for them. When a cluster cannot be read, nobody',
                'knows, and the step ends as well. And the service tag proves that the session reached the',
                'server that was meant.'
            )
            Risk = @()
            Command = 'Get-CimInstance Win32_BIOS, Win32_ComputerSystem, Msvm_ComputerSystem; Get-Service ClusSvc (on the server; reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'AZL-N1 (tag ABC1234) is server 1 of the parameters; in no running cluster, no VM'
        },
        @{
            Id = '13.2'; Name = 'Hardware'
            Marks = @()
            What = @(
                'reads on the server what a node needs, and judges four lines: UEFI, Secure Boot on, a TPM 2.0',
                'that is ready, virtualization on. Memory, processors and the network ports with their speed',
                'are shown as they are read: Microsoft''s own checker judges them in task 13.3. In this',
                'version what a port is cabled to is not read.'
            )
            Why = @(
                'what is wrong here is cheap to fix today and costs a day after the install.'
            )
            Risk = @()
            Command = 'Confirm-SecureBootUEFI; Get-Tpm; Get-NetAdapter -Physical (on the server; reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '4 of 4 lines are OK; 256 GB, 2 processor(s), 4 of 6 port(s) up'
        },
        @{
            Id = '13.3'; Name = 'Readiness check'
            Marks = @()
            What = @(
                'runs Microsoft''s own checker for the hardware against the server, from this one, through a',
                'remote session, and shows every check that did not pass. The servers that start the cluster',
                'together are judged together when this step knows their names of today: the checker is',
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
            Id = '13.4'; Name = 'Way to Azure'
            Marks = @()
            What = @(
                'the firewall test of the server, run on it through a remote session, by Microsoft''s',
                'page on the firewall requirements. Seven lines: Microsoft''s own checker, asked for the',
                'region, reaches Azure, and nothing on the way opens the encrypted traffic; every address of',
                'Microsoft''s list for the region answers on its port (80 or 443); every address of the list',
                'of the maker of the server does; the names of Azure Arc resolve to public addresses; the',
                'time source answers; the proxy, when there is one, is of a kind that Azure Local takes; the',
                'other servers of the start answer on the ports that nodes use. The two lists are in the kit',
                'with the dates they name. A row with a star cannot be tried by name: it is counted and said.',
                'Nothing is changed: the task only tries to connect. This version tests the direct way and a',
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
            Id = '13.5'; Name = 'Cables and switch'
            Marks = @(
                'SWITCHES LLDP ON, AND OFF AGAIN'
            )
            What = @(
                'reads what every network port of the server hears by LLDP: the switch, or a server, at the',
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
            Command = 'Enable-NetLldpAgent; Get-NetLldpAgent; Disable-NetLldpAgent (on the server, each port that is up)'
            Shows = @()
            Ask = 'Switch LLDP on for the network ports of this server for a minute, and off again after the read?'
            Word = ''
            Hint = ''
            Reads = '3 of 3 lines are OK; LLDP is off again where it was off'
        },
        @{
            Id = '13.6'; Name = 'The reports'
            Marks = @(
                'WRITES FILES'
            )
            What = @(
                'writes what the tasks of this step read in this run as pages next to the script, for the',
                'people who must act on it: the readiness report (the hardware and Microsoft''s own checker,',
                'every check with its result); the firewall report (the way to Azure, line by line, the rules',
                'that the firewall must allow for this cluster, and every address with its port and its',
                'answer); and the report on the cables and the switch (what every port hears, the settings',
                'that a top-of-rack switch must have for Azure Local with the VLANs of the plan, and each',
                'port held against them; it prints no command of a switch). Each line reads OK, MISSING or',
                'NOT CHECKED, with what was found and what sets it right. A page is written for what was',
                'read: the part about the switch is not mandatory, and a run that left it out gets no page',
                'about it. One page per server of the plan. It reads no server and changes none; where this',
                'server has a desktop, the pages open in the browser.'
            )
            Why = @(
                'the people of the firewall, of the network and of the hardware do not sit at this console:',
                'each gets a page.'
            )
            Risk = @()
            Command = '(writes HyperV-Node.readiness-, .firewall- and .switch-<server>.html; no server is touched)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '3 report page(s) written: HyperV-Node.readiness-AZN-01.html, HyperV-Node.firewall-AZN-01.html, HyperV-Node.switch-AZN-01.html'
        },
        @{
            Id = '13.7'; Name = 'Storage ports on the switches'
            Marks = @(
                'OPTIONAL',
                'SIGNS IN TO A SWITCH'
            )
            What = @(
                'optional, and only for storage through Dell switches with SmartFabric OS10. After your yes',
                'it asks which two ports of this server carry the storage (of the ports task 13.5 heard on a',
                'switch), and for each switch its address and the account that signs in. It starts the',
                'OpenSSH client of Windows: on the first contact ssh shows the fingerprint of the switch and',
                'you say whether it is the right one, and ssh asks the password itself. The wizard does not',
                'see the password and does not keep it. The switch must then name the identity that the',
                'storage port hears: another switch at a mistyped address is not read. The task reads, with',
                'show commands alone, the two ports, the VLANs and the policies for the traffic classes, and',
                'lists every setting of the switch report (task 13.6) for each port: OK, DIFFERENT, MISSING',
                'or NOT READ. Where only lines of a port or its storage VLAN are missing, or its frame size',
                'is too small, it shows the lines and sends them after the name of the switch was typed, in a',
                'second sign-in: what the switch showed is saved first, with the lines that take them back;',
                'each line is typed inside its own port; the switch is read again, and lines that did not',
                'hold are taken back. When the connection breaks in between, or you stop the task with',
                'Ctrl+C, it says that lines may be left on the switch, and names the file with the lines that',
                'take them back. A setting of the switch as a whole (a policy, a class, a map) is never sent,',
                'and neither is a line for a port that also serves something else: both are named in a file',
                'for the people of the network, and nothing is sent to that switch. Nothing is saved for the',
                'next start of a switch. The task is optional; once it runs, a setting that does not read OK',
                'marks step 13 as not complete on the first page. This task has not run against a real switch',
                'yet: its tests answer in place of one.'
            )
            Why = @(
                'the switch report names what a port needs, and LLDP says only a part of what a switch has:',
                'here the switch itself is read, and a port that lacks a line can get exactly that line.'
            )
            Risk = @(
                'a line that is sent changes a port of a switch that other systems may use too: only the two',
                'storage ports of this server and the storage VLAN are named in it. A port whose cable moved',
                'since task 13.5 gets nothing, and neither does a switch that changed since you saw its',
                'settings. While a port is set, its link can pause for a moment.'
            )
            Command = 'ssh <account>@<switch>: show commands (a read); lines of the two ports only after the typed name'
            Shows = @()
            Ask = 'Sign in to the switches of the storage ports and read what they have for those ports?'
            Word = ''
            Hint = ''
            Reads = '12 of 12 settings OK on 2 switch(es); nothing was sent'
        }
    )
}
