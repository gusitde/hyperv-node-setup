  // One row per question of the wizard, in the order the script asks them (Settings/Schema.ps1, Wizard/). prompt: the question line;
  // why: the line of reason under it; does, when, check, step: the explanation beside the console.
  var Q = [
    { n: 1, key: 'DriveLetter', group: 'Phase 1: storage', title: 'Drive letter of the data volume', short: 'V:',
      prompt: 'Drive letter of the data volume', def: 'V', type: 'letter', step: ['Phase 1, step 1.2 Storage', 'Phase 1, step 1.5 Host settings'],
      why: 'The place you mark next gets this letter, and Hyper-V keeps its VMs there. C: is never used.',
      does: 'The place you mark in question 2 gets this drive letter, and Hyper-V\'s default folders go there: the VM folders in V:\\Hyper-V and the ' +
          'ISO copy in V:\\ISO, so every file of the VM is on one local volume, as a shared-nothing move needs. If an NTFS or ReFS volume of 100 GB or ' +
              'more already has this letter, it is used as it is and questions 1 to 3 are not asked.',
      when: 'Until the data volume exists. Asked again (up to 3 times) when the letter is taken by a DVD drive, a network drive or a volume that ' +
          'cannot be used (the Windows volume, no NTFS or ReFS, under 100 GB).',
      check: 'One letter from D to Z (a typed "v:" is fine).' },
    { n: 2, key: 'DataTarget', group: 'Phase 1: storage', title: 'Where the VMs go', short: 'mark one place',
      prompt: 'Mark the ONE place for the VMs (window with check boxes)', def: '', required: true, type: 'store', why: '',
      step: ['Phase 1, step 1.2 Storage', 'Phase 1, step 1.5 Host settings'],
      does: 'The wizard lists every place the VMs can go, and you mark one. An existing volume (D:) gets the drive letter of question 1: nothing on it ' +
          'is erased, but programs or shares that use D: must then use V:. Every volume with a letter also has a "keep" line (keep D:): marked, it ' +
              'keeps its letter and the VMs go on it as it is. A volume in use (keep E:, a program uses it) has only its "keep" line. Free space ' +
                  '(Disk0Free) gets a new volume; the other partitions stay. A RAW disk (Disk1, no partitions Windows can read) is ERASED and set up ' +
                      'whole, after a typed yes in step 1.2. The place is saved with its identity (the disk\'s unique ID and the partition\'s ' +
                          'position), and right before the change the wizard checks again that it is the place of the plan.',
      when: 'While the data volume does not exist. A window with check boxes opens on a server with a desktop; without one, a check list in the ' +
          'console (press the line\'s key, then Enter). Nothing is typed: where neither can be shown, use DataTarget in a JSON file.',
      check: 'Exactly one place. Never listed: C:, the Windows, boot, system, EFI, recovery and hidden partitions, USB, SD, virtual, iSCSI and Fibre ' +
          'Channel disks, offline, read-only and clustered disks, places under 100 GB. Under the list, a line "Not listed: ..." names each disk or ' +
              'partition of 100 GB or more that is left out, with the reason and what to do.',
      pre: [['ask', '  ASK   Mark where the VMs go; Hyper-V\'s folders go there. A \'keep\' line keeps its own drive letter; any other place gets V:.']] },
    { n: 3, key: 'VolumeLabel', group: 'Phase 1: storage', title: 'Label of the data volume', short: 'label',
      prompt: 'Label of the data volume', def: 'HyperV-Data', type: 'label', step: ['Phase 1, step 1.2 Storage'],
      why: 'The name the new volume shows in Windows.',
      does: 'The name of the new NTFS volume, as Explorer and Disk Management show it. Only a name: it changes nothing else.',
      when: 'Only for a new volume: the free space or the empty disk marked in question 2. An existing volume keeps its own label.',
      check: 'Letters, digits, space, _ or -, at most 32.' },
    { n: 4, key: 'MigrationNetwork', group: 'Phase 1: live migration', title: 'Migration network', short: 'subnet',
      prompt: 'Subnet for the live-migration traffic, e.g. 10.10.50.0/24 (Enter = any network)', def: '', type: 'cidr',
      why: 'With a subnet, a move uses only the network cards in it. With Enter, Hyper-V takes any network that reaches the other host. ' +
          'A move sends the memory and the disks of a VM as they are (not encrypted, unless SMB encryption is on): name a network kept for it where you can.',
      step: ['Phase 1, step 1.5 Host settings'],
      does: 'Live migrations go only over this network (Add-VMMigrationNetwork, any-network off). Empty: Hyper-V may use any network of the host, and ' +
          'check 11 shows a WARN.',
      when: 'Always.',
      check: 'An IPv4 subnet. A host address is turned into its network: 10.10.50.17/24 becomes 10.10.50.0/24. Check 11 later tests that the host has ' +
          'an address in it.' },
    { n: 5, key: 'MaxMigrations', group: 'Phase 1: live migration', title: 'Live migrations at the same time', short: 'how many',
      prompt: 'Live migrations at the same time', def: '2', type: 'int', min: 1, max: 16, step: ['Phase 1, step 1.5 Host settings'],
      why: 'How many VMs this host sends or receives at once. 2 is what Windows uses by itself.',
      does: 'How many VMs this host moves at once (Set-VMHost -MaximumVirtualMachineMigrations). With one VM it matters only later.',
      when: 'Always.', check: 'A whole number from 1 to 16.' },
    { n: 6, key: 'SwitchName', group: 'Phase 1: network', title: 'Name of the virtual switch', short: 'switch name',
      prompt: 'Name of the virtual switch', def: '', required: true, type: 'switchname', step: ['Phase 1, step 1.6 Switch', 'check 7'],
      why: 'EXACTLY the switch name on the cluster nodes (Get-VMSwitch on a node shows it): a moved VM is connected again by that name.',
      does: 'Creates the external switch under this name and connects the VM to it. After the move the VM looks for a switch with the same name on the ' +
          'destination node: if the names differ, the move stops. Look it up there with Get-VMSwitch.',
      when: 'Always. No default: Enter cancels and nothing is changed.',
      check: '1 to 100 characters, none of \\ / : * ? " < > | [ ]. Matched exactly, never as a wildcard.' },
    { n: 7, key: 'NetAdapterName', group: 'Phase 1: network', title: 'Ports for the switch', short: 'by marking',
      prompt: 'Mark 1 or 2 ports (window with check boxes)', def: '', required: true, type: 'adapters', why: '',
      step: ['Phase 1, step 1.1 Ports', 'Phase 1, step 1.6 Switch'],
      does: 'Every physical port is renamed Port1, Port2 ... in hardware order (step 1.1), so no name has a space; you mark the ports in the list. Two ' +
          'make one teamed switch (SET, 2 at most); their driver VLANs may differ. A VLAN ID set in the ports\' drivers (the host\'s own network) ' +
              'moves to the host\'s virtual card on the switch, the driver VLAN goes to 0, and the wizard waits until the host\'s address is back. The ' +
                  'network drops for a few seconds: run the wizard from the iDRAC console.',
      when: 'When the switch must still be created. A window with check boxes opens on a server with a desktop; without one, a check list in the ' +
          'console (press the port number to mark it, Enter to take the ports). Nothing is typed. The iDRAC USB card is not listed.',
      check: 'At most 2 ports: a third check is refused. A port used by another switch or by an old NIC team (LBFO) is refused. Two ports with ' +
          'different driver VLANs are fine: the host\'s card gets the VLAN of the port with the host\'s address. If both ports carry an address, the ' +
              'second one moves to its own host card. Different card models or speeds give a warning. If the host\'s network does not come back after ' +
                  'the switch, the switch is removed again and each port gets its own VLAN and address back.',
      pre: [['ask', '  ASK   Mark the port(s) for the switch, at most 2 (two make a teamed switch). The network on them drops for a few seconds:']] },
    { n: 8, key: 'VMName', group: 'Phase 1: the test VM', title: 'Name of the test VM', short: 'VM name',
      prompt: 'Name of the test VM', def: 'VM01', type: 'vmname', step: ['Phase 1, step 1.8 Test VM', 'first page, 6: Prepare the test VM', 'first ' +
          'page, 5: Check the test VM'],
      why: 'One small VM is built here to try a move with. It is not one of the workloads.',
      does: 'The VM\'s name, its folder V:\\Hyper-V\\<name>\\ and its disk <name>.vhdx. If a VM of this name exists, it is kept as it is and the VM ' +
          'questions below are skipped.',
      when: 'Always.', check: 'Letters, digits, . _ -, starting with a letter or digit, at most 63.' },
    { n: 9, key: 'CpuCount', group: 'Phase 1: the test VM', title: 'Virtual processors', short: 'vCPU',
      prompt: 'Virtual processors of the test VM', def: '4', type: 'int', min: 1, max: 240, step: ['Phase 1, step 1.8 Test VM'],
      why: 'Not more than this host has logical processors.',
      does: 'The VM\'s virtual processors. Processor compatibility for migration is always switched on with them, so the VM can move to other CPU models.',
      when: 'When the VM does not exist yet.', check: '1 to 240, and not more than the logical processors of this host (asked again, up to 3 times).' },
    { n: 10, key: 'MemoryGB', group: 'Phase 1: the test VM', title: 'Memory in GB', short: 'memory',
      prompt: 'Memory of the test VM in GB', def: '8', type: 'int', min: 1, max: 4096, step: ['Phase 1, step 1.8 Test VM'],
      why: 'Fixed memory, taken from this host while the VM runs.',
      does: 'Static memory of the VM. The destination node needs this much free memory at the time of the move.',
      when: 'When the VM does not exist yet.', check: '1 to 4096, and less than the memory of this host (asked again, up to 3 times).' },
    { n: 11, key: 'DiskGB', group: 'Phase 1: the test VM', title: 'System disk of the test VM in GB', short: 'disk size',
      prompt: 'System disk of the test VM in GB', def: '127', type: 'int', min: 20, max: 65536, step: ['Phase 1, step 1.8 Test VM'],
      why: 'A dynamic disk: on the data volume it takes only the room that is written.',
      does: 'The size of the VM\'s system disk: a dynamic VHDX on V: that grows as it is used. The move copies its real size, not this maximum.',
      when: 'When the VM does not exist yet.', check: '20 to 65536.' },
    { n: 12, key: 'GuestOS', group: 'Phase 1: the test VM', title: 'Guest OS', short: 'Windows / Linux',
      prompt: 'Guest OS of the test VM: Windows or Linux', def: 'Windows', type: 'choice', choices: ['Windows', 'Linux'],
      why: 'It chooses the Secure Boot template; nothing is installed by this answer.', step: ['Phase 1, step 1.8 Test VM'],
      does: 'Picks the Secure Boot template: Microsoft Windows, or the Microsoft UEFI Certificate Authority for Linux. A wrong one makes the ISO ' +
          'refuse to boot.',
      when: 'When the VM does not exist yet.', check: 'Windows or Linux.' },
    { n: 13, key: 'VMVlanId', group: 'Phase 1: the test VM', title: 'VLAN of the VM', short: 'VLAN ID',
      prompt: 'VLAN ID for the network card of the test VM (0 = no VLAN, untagged)', def: '0', type: 'int', min: 0, max: 4094,
      why: 'The VLAN the VM talks in. A value in brackets is the VLAN that the marked ports carried.',
      step: ['Phase 1, step 1.8 Test VM', 'check 7'],
      does: 'Puts the VM\'s network card in this VLAN (access mode). The switch of the destination cluster nodes must carry the same VLAN, or the VM ' +
          'loses its network after the move. 0 leaves the card untagged.',
      when: 'When the VM does not exist yet.', check: 'A whole number from 0 to 4094. Check 7 later compares the VM\'s VLAN with it.' },
    { n: 14, key: 'TargetVersion', group: 'Phase 1: the test VM', title: 'Configuration version', short: 'config version',
      prompt: 'Configuration version of the test VM: 9.0 = Windows Server 2019, 10.0 = 2022, 12.0 = 2025', def: '10.0', type: 'version',
      why: 'The oldest system the VM must still be able to move to: a VM moves to the same or a newer version, never to an older one.',
      choices: ['8.0', '9.0', '10.0', '11.0', '12.0'], step: ['Phase 1, step 1.8 Test VM', 'check 1'],
      does: 'The VM\'s configuration version. The destination runs a VM only up to its own version, and a VM can never be downgraded: 10.0 for a ' +
          'Windows Server 2022 cluster.',
      when: 'When the VM does not exist yet.', check: 'One of 8.0, 9.0, 10.0, 11.0, 12.0 ("10,0" is fine), and not above what this host makes.' },
    { n: 15, key: 'IsoPath', group: 'Phase 1: the test VM', title: 'The installation ISO', short: 'ISO',
      prompt: 'Full path of the installation ISO (e.g. D:\\ISO\\WS2022.iso or ' +
          '\\\\server\\share\\WS2022.iso)', def: '', required: true, type: 'iso', why: 'The test VM starts from it to install its operating system.',
      step: ['Phase 1, step 1.7 ISO', 'first page, 7: Prepare the test VM, M.1'],
      does: 'Copied to V:\\ISO and put in the VM\'s DVD drive, so the VM starts the installation. After the OS is installed, entry 7 of the first ' +
          'page ("Prepare the test VM for a move") takes it out again: an attached ISO stops the move (0xC03A0014).',
      when: 'When the VM does not exist yet. A file window opens first if the server has a desktop; this typed question is the fallback (Server Core, ' +
          'remote session).',
      check: 'The file must exist, end in .iso and be at least 1 MB. Checked again in the dry run, only while the VM is still to be built.',
      pre: [['ask', '  ASK   Where is the installation ISO? A file window opens if this server has a desktop.']] },
    { n: 16, key: 'RestartIfNeeded', group: 'Phase 1: restart', title: 'Restart by itself?', short: 'y / n',
      prompt: 'Restart Windows by itself after the Hyper-V role is installed? (y/n)', def: 'n', type: 'bool',
      why: 'The role needs one restart. With n you restart the server yourself; then phase 1 is chosen again.',
      step: ['Phase 1, step 1.4 Hyper-V role'],
      does: 'y: Windows restarts by itself 15 seconds after the results table (step 1.4 says so before your yes). n: the phase ends with exit code ' +
          '10 and you restart. Either way, then start the wizard and choose 1 again: the saved answers are used and it goes on at step 1.5. ' +
          'When the role was installed earlier and only waits for its restart, y means: after the results table you are asked whether Windows ' +
          'restarts now, and only the typed word yes restarts it.',
      when: 'Only before Hyper-V is installed.', check: 'y or n (yes, ja, nein, true, false also work).' },
    { n: 17, key: 'ClusterName', group: 'Phase 2: the cluster', title: 'The Azure Local cluster', short: 'its name',
      prompt: 'Azure Local cluster to link this host with: its name, or the name of one of its nodes (Enter = none)', def: '', required: false,
      why: 'The name as Failover Cluster Manager shows it. The cluster is asked for its nodes; this answer changes nothing.', type: 'cluster',
      step: ['Phase 2, steps 2.1 to 2.6', 'check 10 and one check per node', 'Phase 3: the scan', 'Phase 4: the report'],
      does: 'Links this host with the Azure Local cluster for shared-nothing moves in both directions. The wizard asks the cluster for its nodes and ' +
          'shows them (state, TCP 6600 and 445, live-migration sign-in, delegation each way). Steps 2.3 and 2.4 then set constrained delegation in ' +
              'Active Directory: this host to every node, and every node to this host, for cifs and the Microsoft Virtual System Migration Service, ' +
                  'with "any authentication protocol". It never changes a cluster node. Phases 3 and 4 then scan both sides and write the sizing report.',
      when: 'At the start of phase 2, every time it is chosen: a saved name is not offered in brackets. Enter = none: phase 2 ends there, and phase 3 ' +
          'reads this host only.',
      check: 'A computer name: letters, digits, hyphens and dots. The cluster must answer and name its nodes; a name that does not is asked again, up ' +
          'to 3 times (type nocluster to see that). Steps 2.3 and 2.4 need a domain account that may set delegation (Domain Admins may); if Active ' +
              'Directory refuses, the commands for a domain administrator are saved next to the script.' }
  ];
  var PORTS = [
    { n: 1, t: 'Port1', short: 'NIC 1', now: 'Embedded NIC 1', st: 'Up', sp: '25 Gbps', vl: 20, ip: '10.10.20.11', card: 'Broadcom NetXtreme-E #1',
      loc: 'PCI 1:0:0' },
    { n: 2, t: 'Port2', short: 'NIC 2', now: 'Embedded NIC 2', st: 'Up', sp: '25 Gbps', vl: 20, ip: '', card: 'Broadcom NetXtreme-E #2', loc: 'PCI 1:0:1' },
    { n: 3, t: 'Port3', short: 'S3 P1', now: 'SLOT 3 Port 1', st: 'Up', sp: '25 Gbps', vl: 0, ip: '', card: 'Intel E810 #1', loc: 'PCI 3:0:0' },
    { n: 4, t: 'Port4', short: 'S3 P2', now: 'SLOT 3 Port 2', st: 'Disconnected', sp: '-', vl: 0, ip: '', card: 'Intel E810 #2', loc: 'PCI 3:0:1' }];
  var STORE = [
    { k: 'D:', id: 'volume:6D09466047E81C002E8B1B3A5C1F2D3E:500170752000', kind: 'volume', size: '6.00 TB', what: 'existing volume: gets the new ' +
        'letter, nothing is erased', now: "D: 'Data' NTFS, 5.92 TB free", where: 'disk 0 DELL PERC H755 (6.52 TB, RAID), with ' +
            'Windows', label: 'Data', disk: 'disk 0', letter: 'D' },
    { k: 'keep D:', id: '', kind: 'asis', size: '6.00 TB', what: 'keeps D:, the VMs go to D:\\Hyper-V; nothing changes', now: "D: 'Data' NTFS, 5.92 TB " +
        "free", where: 'disk 0 DELL PERC H755 (6.52 TB, RAID), with Windows', label: 'Data', disk: 'disk 0', letter: 'D' },
    { k: 'Disk0Free', id: 'free:6D09466047E81C002E8B1B3A5C1F2D3E:520000000000', kind: 'free', size: '520 GB', what: 'free space: a new volume there, ' +
        'the other partitions stay', now: '-', where: 'disk 0 DELL PERC H755 (6.52 TB, RAID), with Windows', disk: 'disk 0' },
    { k: 'Disk1', id: 'raw:6D09466047E81C002E8B1B4C7A9E0F15', kind: 'disk', size: '1.92 TB', what: 'RAW disk: ERASED and set up whole (GPT, NTFS 64 ' +
        'KB)', now: '-', where: 'disk 1 DELL PERC H755 (1.92 TB, RAID)', disk: 'disk 1' },
    { k: 'keep E:', id: '', kind: 'asis', size: '1.20 TB', what: 'in use, keeps the letter E: (the DHCP database)', now: "E: 'Backup' NTFS, 850 GB " +
        "free", where: 'disk 2 ParityDisk (1.20 TB, Spaces)', label: 'Backup', disk: 'disk 2', letter: 'E' }];
  function place() { var k = A.AsIs || A.DataTarget; return STORE.filter(function (r) { return r.k === k; })[0]; }
