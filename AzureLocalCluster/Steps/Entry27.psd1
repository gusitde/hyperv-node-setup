# Entry 27 of chapter 2: what the wizard shows for it and for each of its steps. The approved steps of 16 Dec 2026.
# The names, addresses and figures in the texts are examples: the dry run shows them as they stand here.
# Word: how a question is answered: empty for y or n, yes for the typed word yes, or the exact word to type (Hint names it).
@{
    Key = 27
    Title = 'Install a server through its iDRAC and register it with Azure Arc'
    Page = 'Install a server through its iDRAC and register it with Azure Arc'
    Runs = 'the loaner, through the iDRAC of the server and then the new system on it'
    Kind = 'It erases every drive of that server and installs it anew.'
    Lead = @(
        'The server gets the Azure Local system. Nobody stands at the server: the loaner speaks to',
        'its iDRAC, offers the install image, waits for Windows Setup without touching it, and',
        'registers the new system with Azure. Name, address and iDRAC come from the parameters file.'
    )
    Back = @(
        'None for the erase. A failed install is started again from step 27.4.'
    )
    Steps = @(
        @{
            Id = '27.1'; Name = 'iDRAC'
            Marks = @()
            What = @(
                'asks which server of the parameters file is installed, takes the address of its iDRAC from',
                'that file, shows the fingerprint of the certificate that the iDRAC carries and asks whether',
                'to go on with it. Before a password is typed, the iDRAC must name the service tag that the',
                'parameters file names for this server. Then it asks for the user name and the password (not',
                'shown, not logged, not saved) and reads model, service tag, health and power from the',
                'server''s own page. The entry signs out of the iDRAC when it ends.'
            )
            Why = @(
                'every later step acts on this server through its iDRAC. A wrong address would erase the',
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
            Id = '27.2'; Name = 'Settings of the server'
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
            Id = '27.3'; Name = 'Erase every drive'
            Marks = @(
                'ERASES EVERY DRIVE OF THE SERVER',
                'NO WAY BACK'
            )
            What = @(
                'the iDRAC overwrites every drive of the server, the boot drive too. That takes about an',
                'hour; the server switches itself off when it is done. The old 22H2 system of the server goes',
                'with it.'
            )
            Why = @(
                'Windows Setup stops with a question that no script can answer when the install drive already',
                'holds a system. And nothing of the old cluster stays readable on a server that starts a new',
                'one.'
            )
            Risk = @(
                'everything on this server is gone for good. It has no system until step 27.5 has run.'
            )
            Command = 'iDRAC: SystemErase with OverwritePD (by Redfish), then one start into the Lifecycle Controller'
            Shows = @()
            Ask = 'Erase every drive of the server with the service tag ABC1234?'
            Word = 'ABC1234'
            Hint = 'the service tag of the server (ABC1234)'
            Reads = 'the iDRAC reports the erase as completed; the server is off'
        },
        @{
            Id = '27.4'; Name = 'Install media'
            Marks = @(
                'WRITES FILES ON THIS SERVER',
                'OPENS ONE PORT ON THIS SERVER'
            )
            What = @(
                'the Azure Local image of the parameters file is joined with an answer file for this server',
                '(its new name AZN-01, its address, the install drive chosen by its model, and the',
                'administrator''s password, asked twice and never shown) and is offered to the iDRAC as a',
                'virtual drive, from this server over HTTP.'
            )
            Why = @(
                'the install then needs no hand at the console. The image must be deployment media of the',
                'version the cluster runs: Azure refuses a server that was installed from update media.'
            )
            Risk = @(
                'the answer file holds the administrator''s password of the new server until the install has',
                'read it. It is deleted in step 27.5.'
            )
            Command = '(the image and its answer file are written on this server); iDRAC: VirtualMedia.InsertMedia'
            Shows = @()
            Ask = 'Make the install media for AZN-01 and offer it to its iDRAC?'
            Word = ''
            Hint = ''
            Reads = 'the iDRAC holds the image as a virtual drive and has read its first bytes from this server'
        },
        @{
            Id = '27.5'; Name = 'Install'
            Marks = @(
                'INSTALLS THE SYSTEM'
            )
            What = @(
                'the server starts once from the virtual drive and installs by itself, about 40 minutes with',
                'its own restarts. The wizard does not touch it meanwhile: once a minute it takes a picture',
                'of the server''s screen through the iDRAC and names the file.'
            )
            Why = @(
                'Windows Setup must not be interrupted. A restart from outside in the middle leaves a drive',
                'that does not start.'
            )
            Risk = @()
            Command = 'iDRAC: start once from the virtual drive; ComputerSystem.Reset'
            Shows = @()
            Ask = 'Start the install of AZN-01?'
            Word = ''
            Hint = ''
            Reads = 'the server answers as AZN-01 with the build of the image, from the boot mirror; the virtual drive is removed, the answer file deleted'
        },
        @{
            Id = '27.6'; Name = 'First settings'
            Marks = @(
                'CHANGES THE NEW SERVER'
            )
            What = @(
                'names the network ports by their slot, sets the time zone of the parameters file and the',
                'time source, and installs the maker''s drivers.'
            )
            Why = @(
                'Azure''s deployment names the ports in its plan, and refuses a server whose clock is off.'
            )
            Risk = @()
            Command = 'Rename-NetAdapter; Set-TimeZone; w32tm /config; the maker''s driver package'
            Shows = @()
            Ask = 'Apply the first settings on AZN-01?'
            Word = ''
            Hint = ''
            Reads = 'the ports are named NIC1, NIC2, SLOT 1 Port 1, SLOT 1 Port 2; the clock is right to the second'
        },
        @{
            Id = '27.7'; Name = 'Verify'
            Marks = @()
            What = @(
                'reads the new system: its build, that it started from the boot mirror and not from a data',
                'drive, that every data drive is empty and can be pooled, that the ports are up as the',
                'parameters say.'
            )
            Why = @(
                'a server that answers is not yet a server that is right: an install on a data drive answers',
                'too.'
            )
            Risk = @()
            Command = 'Get-Disk; Get-PhysicalDisk; Get-NetAdapter (reads only)'
            Shows = @()
            Ask = ''
            Word = ''
            Hint = ''
            Reads = 'the build of the image; boot drive DELLBOSS VD; 6 data drives empty; 4 ports up'
        },
        @{
            Id = '27.8'; Name = 'Register with Azure Arc'
            Marks = @(
                'CHANGES AZURE'
            )
            What = @(
                'you sign in to Azure with a code that is shown here and typed at microsoft.com/devicelogin',
                'on any computer. Then the server registers itself in the subscription, the resource group',
                'and the region of the parameters file. The step waits until Azure has installed its',
                'extensions on the server, which can take 30 minutes.'
            )
            Why = @(
                'Azure forms the cluster only from servers it knows.'
            )
            Risk = @()
            Command = 'Invoke-AzStackHciArcInitialization (on the new server)'
            Shows = @()
            Ask = 'Register AZN-01 with Azure Arc in the resource group rg-azl-new?'
            Word = ''
            Hint = ''
            Reads = 'Azure lists the machine AZN-01 as Connected, with its 4 extensions installed'
        }
    )
}
