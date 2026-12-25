# Step 14 of chapter 2: what the wizard shows for it and for each of its tasks.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 14
    Title = 'Install a server'
    Runs = 'the loaner, through the iDRAC of the server and then the new system on it'
    Kind = 'It installs that server anew: the system on its boot mirror is replaced, and its data drives are cleared.'
    Lead = @(
        'The server gets the Azure Local system. Nobody stands at the server: the loaner speaks to',
        'its iDRAC, offers the install image, waits for Windows Setup without touching it, and',
        'registers the new system with Azure. Name, address and iDRAC come from the parameters file.',
        'Before each task that changes the server, the wizard asks whether it may be taken, also when',
        'it is switched off: a node of the new cluster is never installed again from here.'
    )
    Back = @(
        'None once Windows Setup has begun: the old system of the server is gone then. A failed',
        'install is started again by choosing this step again.'
    )
    Tasks = @(
        @{
            Id = '14.1'; Name = 'iDRAC'
            Marks = @()
            What = @(
                'asks which server of the parameters file is installed. A node of the new cluster, and a node',
                'of an old cluster that neither step 11 paused nor step 17 released, end the step here. Then',
                'it takes the address of its iDRAC from that file, shows the fingerprint of the certificate',
                'that the iDRAC carries and asks whether to go on with it. Before a password is typed, the',
                'iDRAC must name the service tag that the parameters file names for this server. Then it asks',
                'for the user name and the password (not shown, not logged, not saved) and reads model,',
                'service tag, health and power from the server''s own page. The step signs out of the iDRAC',
                'when it ends.'
            )
            Why = @(
                'every later task acts on this server through its iDRAC. A wrong address would install the',
                'wrong server.'
            )
            Risk = @()
            Command = 'GET /redfish/v1; POST the sign-in; GET /redfish/v1/Systems/System.Embedded.1 (it changes nothing on the server)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the iDRAC at 10.10.60.11 is that of server 1: tag ABC1234, power On, health OK'
        },
        @{
            Id = '14.2'; Name = 'Settings of the server'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'reads through the iDRAC what the system needs in the server''s own settings: UEFI, Secure',
                'Boot, a TPM 2.0 that is on, virtualization, and the drive that the system is installed on.',
                'That drive is the virtual disk of the boot card (BOSS, of any kind): the card must hold two',
                'healthy drives, and its virtual disk must be a mirror (RAID 1) of both, and whole. A card',
                'with one drive alone, with no virtual disk, or with a mirror that runs on one drive is',
                'MISSING. It also reads the firmware of every part of the server (BIOS, iDRAC, boot card,',
                'network ports, storage controller, drives) and keeps the list in a file next to the script;',
                'for a cluster that starts with two servers, a part that carries another firmware on the two',
                'servers is MISSING, with both versions. In this version nothing is set or updated on the',
                'server: a line that is not OK says where it is set.'
            )
            Why = @(
                'Azure Local does not install without these settings, and says so only late. Windows shows',
                'one disk for the boot card whatever is behind it: only the iDRAC tells a mirror from one',
                'drive alone. And a network adapter whose firmware is older than its twin''s, or does not fit',
                'the driver, can leave a new node without a network port.'
            )
            Risk = @()
            Command = 'GET .../Bios; GET .../Storage (the BOSS controller, its drives, its volume); GET /redfish/v1/UpdateService/FirmwareInventory'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '8 of 8 lines are OK'
        },
        @{
            Id = '14.3'; Name = 'Shut down the old system'
            Marks = @(
                'SWITCHES THE SERVER OFF'
            )
            What = @(
                'the server is switched off through its iDRAC, after its service tag was typed. Before',
                'the question the server is read once more, under the name it had when step 13 read it,',
                'or else under the name that its iDRAC gives the system: somebody can have put another',
                'one on it since then, and what step 11 or step 17 did for the old one does not count for',
                'that. A server that still has VMs, a node of the new cluster, and a node of an old',
                'cluster that is neither paused (step 11) nor released (step 17), are never switched off',
                'from here; a name that now reaches another server fails the task. A system that answers',
                'is asked to shut down, and the task waits, ten minutes at most. When it is still on then',
                '(a person signed in to it can hold the request), its service tag is asked again, and',
                'Windows is told from inside to close its programs, sign out who is signed in and shut',
                'down, as from its own menu: no power cut; without that tag it is left running. Just',
                'before, the server proves once more that it has that service tag and no VM; one that',
                'does not is not shut down, and the task fails. A remote session that breaks as Windows',
                'goes down is no failure: the power of the server decides. The same read tells which of',
                'the disks of the server is the boot mirror, and the number is kept: the install goes to',
                'that disk. A system that does not answer cannot be read: the task shows a picture of its',
                'screen, says that nobody read it, and asks it to shut down all the same; it is not',
                'forced either, because it may still carry VMs. One case alone ends in a hard switch-off,',
                'two minutes after the server was asked: within the last day an install of this wizard',
                'began on the server and has not ended. It began when Windows Setup read the system',
                'image, which it does only after the old system was cleaned from the boot mirror: what',
                'runs there is the installer. A server that is off is left as it is; when its iDRAC names',
                'another system than step 13 read, its service tag is asked all the same, for the tasks',
                'after this one erase that system.'
            )
            Why = @(
                'the install starts the server from the install image, and that is done from a server',
                'that is off. From here on a node that step 11 paused is down in its old cluster. It',
                'stays a member of it: Azure Local takes no node out of a system.'
            )
            Risk = @(
                'the server is off until task 14.5 has installed it. Until then its old system is still',
                'on its boot mirror, and starts again when the server is switched on. For a system that',
                'does not answer, look at the picture of its screen before you type its service tag:',
                'nobody read what it carries. The shutdown from inside closes the programs of the server',
                'without saving what is open in them (shutdown /f), and signs out who is signed in.'
            )
            Command = 'iDRAC: ComputerSystem.Reset (GracefulShutdown); GET power until Off; else shutdown /s /f'
            Shows = @()
            Ask = 'Shut down the system that runs on AZN-01 (service tag ABC1234) now?'
            Word = 'ABC1234'
            Hint = 'the service tag of the server (ABC1234)'
            Reads = 'AZN-01 is switched off'
        },
        @{
            Id = '14.4'; Name = 'Install media'
            Marks = @(
                'WRITES FILES ON THIS SERVER',
                'OPENS ONE PORT ON THIS SERVER'
            )
            What = @(
                'asks which port of the server is cabled to the management network (from the list of the',
                'iDRAC; the one port with a link is proposed), which address of this server the iDRAC',
                'reaches, the Azure Local image when the parameters do not name it, and the password of the',
                'local administrator of the new system, twice, never shown. The disk that the system goes on',
                'is the boot mirror, by the number that the old system of the server gave it (task 14.3 read',
                'it; it is asked when nobody could read it). Before anything is built, the iDRAC is offered a',
                'file of this run that is not there: this server sees the request, which proves in seconds',
                'that the network lets the iDRAC reach it on the port. Without that request the task fails',
                'and builds nothing: it says which address and port the iDRAC must reach when the iDRAC gave',
                'no answer in time, and shows the iDRAC''s own words when it refused the offer itself (virtual',
                'media without its licence, a drive in use). Then it builds the install image of this server:',
                'the Azure Local image, with an answer file (the new name, the time zone, the password',
                'in the form that Setup reads, and that one disk) and two scripts. One is put into the',
                'installer and runs before Windows Setup: it proves by the model of the disk (DELLBOSS) that',
                'the number is the boot mirror, cleans that disk and no other, and starts Windows Setup. A',
                'disk that is not the mirror is refused: nothing is changed, and the screen names the disk',
                'that is. The other runs at the first start of the new system: it sets the address of the',
                'parameters file on the chosen port, opens remote management, and calls this server. The',
                'image is offered to the iDRAC as its virtual drive, from this server over HTTP, on a port',
                'opened for the iDRAC and the new address alone, under a path made for this run. An image',
                'that is in the virtual drive already is taken out first. The server is not started here.',
                'The SHA-256 of the Azure Local image is read too: once the install has begun, task 14.5',
                'notes it for this server with the name and the size of the file, and step 18 compares it',
                'before the server joins a cluster.'
            )
            Why = @(
                'the install then needs no hand at the console. Windows Setup asks a question that no script',
                'can answer when its disk still holds a system, so the disk is cleaned before Setup starts.',
                'And on a server with an HBA the first disk that the installer sees is a data drive: the disk',
                'is named and proven, never guessed. The image must be of the version the cluster runs. A',
                'network that keeps the iDRAC from this server is found before the five minutes of the build,',
                'not after them.'
            )
            Risk = @(
                'the install image holds the password of the local administrator in the form that Setup reads',
                '(not encrypted). It lies in a folder that only administrators of this server can read, and',
                'is deleted when this step ends, however it ends. It travels to the iDRAC over HTTP: who can',
                'listen on the management network between this server and the iDRAC could read it. When the',
                'window is closed while the step runs, the image stays until this task runs again, which',
                'deletes it first.'
            )
            Command = 'New-NetFirewallRule; InsertMedia (probe); Mount-WindowsImage (the image); InsertMedia'
            Shows = @()
            Ask = 'Make the install media for AZN-01 and offer it to its iDRAC?'
            Word = ''
            Hint = ''
            Reads = 'the iDRAC holds the install image of AZN-01 (7 GB); port 47311 is open for it'
        },
        @{
            Id = '14.5'; Name = 'Install'
            Marks = @(
                'INSTALLS THE SYSTEM',
                'NO WAY BACK'
            )
            What = @(
                'after the typed service tag the wizard asks once more whether the server may be taken. Then',
                'it is told to start once from the virtual drive, and is switched on. Windows Setup then runs',
                'alone, about 40 minutes with its own restarts: it replaces what is on the boot mirror and',
                'touches no other drive. The wizard does not touch the server meanwhile. Once a minute it',
                'says how much of the image the server has read, and takes a picture of its screen through',
                'the iDRAC (the file is named). The task ends when the new system calls this server under its',
                'planned name, or after 150 minutes without that call; it gives up after 15 minutes when the',
                'iDRAC never read the image. However it ends, the server is told to start from its own disk',
                'again, and the image is taken out of the virtual drive.'
            )
            Why = @(
                'Windows Setup must not be interrupted: a restart from outside in the middle leaves a drive',
                'that does not start. And nobody can sign in to Windows Setup, so the picture of the screen',
                'is the one way to see what it shows.'
            )
            Risk = @(
                'the old system of the server is gone when Windows Setup has begun. There is no way back to',
                'it. For a server that step 17 released, the volumes of the old cluster most likely go',
                'offline for good with it.'
            )
            Command = 'iDRAC: start once from the virtual drive; ComputerSystem.Reset (On); then it watches'
            Shows = @()
            Ask = 'Install the new system on AZN-01 (service tag ABC1234) now? What is on its boot mirror is replaced.'
            Word = 'ABC1234'
            Hint = 'the service tag of the server (ABC1234)'
            Reads = 'AZN-01 runs its new system and answers at 10.10.50.21; the virtual drive is empty again'
        },
        @{
            Id = '14.6'; Name = 'First settings'
            Marks = @(
                'CHANGES THE NEW SERVER'
            )
            What = @(
                'works in the new system, over its remote management, as its local administrator (the',
                'password of task 14.4; a later run asks for it once). The system is proven first by its',
                'service tag. Then three things are set, in the order of Microsoft''s page for the install:',
                'Windows Update is locked; remote management refuses a sign-in with a plain password and a',
                'message that is not encrypted; and the system gets its time sources: the time servers that',
                'step 9 asked. Nothing is asked here then; only a parameters file of an earlier version,',
                'which names none, makes the task ask (the DNS servers are proposed). The task reads back',
                'what it set, and compares the clock of the new system with the clock of this server.'
            )
            Why = @(
                'the deployment of Azure Local installs the updates itself: an update that Windows installs',
                'before it makes the deployment fail. And Azure and Active Directory refuse a server whose',
                'clock is off.'
            )
            Risk = @()
            Command = 'Set-ItemProperty (the update lock); Set-Item WSMan:\localhost\Service\...; w32tm /config /update'
            Shows = @()
            Ask = 'Apply the first settings on the new system of AZN-01?'
            Word = ''
            Hint = ''
            Reads = 'AZN-01: updates locked; remote management encrypted only; time from 2 source(s)'
        },
        @{
            Id = '14.7'; Name = 'Data drives'
            Marks = @(
                'ERASES THE DATA DRIVES OF THE SERVER',
                'NO WAY BACK'
            )
            What = @(
                'clears every data drive of the server, in the new system: Microsoft''s page clears the drives',
                'after the install and before the registration. Never the disk that the system started from,',
                'never the mirror of the boot card, never a USB drive, never a virtual drive of the iDRAC and',
                'never a disk that another system lends to the server. What a cluster left on the drives (its',
                'pool, its virtual disks) is removed first: Windows does not list a drive that is still in a',
                'pool among its disks, so the table names it with its pool. A system that is more than a',
                'fresh install is refused: a node of a cluster, a member of a domain, a system that carries',
                'the database of a cluster. After the yes everything is read once more. For a server that was',
                'the paused node of an old cluster, the drives hold its share of that cluster''s storage: the',
                'task reads that cluster now, through another of its nodes, and clears nothing unless every',
                'volume of it is online there. For a server that step 17 released that cluster is not asked',
                'for its volumes: they were given up with the release. Drives that are empty already leave',
                'the task out.'
            )
            Why = @(
                'a new Azure Local system takes only empty drives. Its own readiness check fails on a drive',
                'that is in a pool or holds a partition.'
            )
            Risk = @(
                'what is on these drives is gone for good. For a paused node it was the copy that its old',
                'cluster held on this server: from here on that cluster has its data on its other nodes',
                'alone.'
            )
            Command = 'Remove-StoragePool; Reset-PhysicalDisk; Clear-Disk -RemoveData -RemoveOEM (on the server, each drive by its unique id)'
            Shows = @(
    '  Disk Size    Model               Bus Now',
    '  ---- ----    -----               --- ---',
    '  0    1490 GB EXAMPLE SSD 1600    SAS in the pool S2D on AZL-OLD',
    '  1    1490 GB EXAMPLE SSD 1600    SAS in the pool S2D on AZL-OLD'
            )
            Ask = 'Clear the 6 data drive(s) of AZN-01 (service tag ABC1234)? What is on them is gone for good.'
            Word = 'ABC1234'
            Hint = 'the service tag of the server (ABC1234)'
            Reads = '6 data drive(s) of AZN-01 are empty; 6 drive(s) can be pooled; the disk of its system is as before'
        },
        @{
            Id = '14.8'; Name = 'Verify'
            Marks = @(
                'WRITES ONE FILE'
            )
            What = @(
                'reads the new system and judges it in seven lines that are OK, MISSING or NOT CHECKED: the',
                'system started from the mirror of the boot card, and not from a data drive; every data drive',
                'is empty and can be pooled; no other disk holds a volume; the start script of Microsoft''s',
                'image has run, so the server can be registered; every device of the server has its driver;',
                'the management port carries the address of the parameters; no network adapter runs on the',
                'driver that came with Windows. It then shows every device in error by name, and the driver',
                'of every network adapter and of the Intel chipset, and writes them as the drivers report',
                'next to the script (HyperV-Node.drivers-<server>.html). A line that is not OK says what sets',
                'it right. This version installs no driver: it names what is missing and points to the',
                'maker''s page for Azure Local; the download and the install are done by hand, and the step is',
                'chosen again.'
            )
            Why = @(
                'a server that answers is not yet a server that is right: an install on a data drive answers',
                'too, and so does a server whose network adapter has no driver. And Azure Local takes no',
                'network adapter on the driver that came with Windows: its validation stops on one, hours',
                'later.'
            )
            Risk = @()
            Command = 'Get-Disk; Get-PhysicalDisk; Get-PnpDevice; Get-NetIPAddress; Get-CimInstance Win32_PnPSignedDriver (on the server; reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = '7 of 7 lines are OK'
        },
        @{
            Id = '14.9'; Name = 'Register with Azure Arc'
            Marks = @(
                'CHANGES AZURE',
                'NO WAY BACK BUT A NEW INSTALL'
            )
            What = @(
                'the new system registers itself with Azure Arc: in the subscription, the resource group and',
                'the region of the parameters file, with the sign-in to Azure that this window holds (no',
                'second sign-in is asked on the server). Microsoft''s own command does it, on the server; the',
                'task waits until that command says that it succeeded, which takes minutes, or 40 to 45',
                'minutes and a restart when it brings the system to the version of the deployment first. Then',
                'it reads in Azure that the machine is there and connected. The version that was chosen is',
                'noted in the parameters file: step 18 compares it before a server joins a cluster.'
            )
            Why = @(
                'Azure forms the cluster only from servers it knows.'
            )
            Risk = @(
                'Microsoft: "the only way to undo the registration is to install the operating system again',
                'on the machine."'
            )
            Command = 'Invoke-AzStackHciArcInitialization on the server; its two status reads; a read in Azure'
            Shows = @()
            Ask = 'Register AZN-01 with Azure Arc in the resource group rg-azl-new?'
            Word = ''
            Hint = ''
            Reads = 'Azure lists the machine AZN-01 in rg-azl-new as Connected'
        }
    )
}
