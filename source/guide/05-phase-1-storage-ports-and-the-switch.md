## Phase 1: the place for the VMs, the ports and the switch

### Where the VMs go (steps 1.2 and question 2)

While the data volume does not exist, phase 1 prints a **STORAGE** list. Each line is a place with a key. You mark one line. The place you mark gets the drive letter of question 1 (V: by default). Hyper-V's default folders then go to `V:\Hyper-V` and the ISO is copied to `V:\ISO`.

| Key in the STORAGE list | What it is | What the wizard does |
|-------------------------|------------|----------------------|
| D: (or Disk1Part3 when it has no letter) | An existing NTFS or ReFS volume | It gets the drive letter of question 1 (D: becomes V:). Nothing on it is erased. |
| keep D: | The same volume, used as it is | It keeps its letter and the VMs go on it: `D:\Hyper-V`. Nothing on it changes. Every volume with a letter has this line. |
| keep E: (shown as "in use, keeps the letter E:") | A volume that something uses by its letter: a share, a service, AD DS or SYSVOL, SQL Server, DHCP, WSUS, IIS, DFS Replication, the search index, a page file, the crash dump, a VM, or this wizard with its log and TEMP | Only the "keep" line is offered, because a new letter would break those. The VMs go on it as it is. |
| Disk0Free | The free space on a GPT disk, also on the disk of C: | A new volume (NTFS, 64 KB clusters) is made there. The other partitions stay as they are. |
| Disk2 | A RAW disk: Windows reads no partitions on it | It is ERASED and becomes a GPT disk with one NTFS volume. Make sure no other system uses it. |

- **Never listed:**
  - C:, and the Windows, boot, system, EFI, reserved, recovery and hidden partitions
  - USB, SD, virtual, iSCSI and Fibre Channel disks (Storage Spaces disks are listed). A drive letter that is on such a disk is refused too, with the reason
  - clustered disks, offline disks and read-only disks
  - places under 100 GB
- **Why is a disk not listed?** Under the list, lines "Not listed: ..." name every disk or partition of 100 GB or more that gives no place. Each says why and what to do, for example the command that brings an offline disk online.
- **Nothing is listed?** Read the "Not listed" lines. If C: fills a GPT disk, shrink C: first (Disk Management: right-click C: > Shrink Volume): the freed space is then listed. On an MBR disk the free space is not used: make a second virtual disk in the PERC (iDRAC: Storage > Virtual Disks).
- **A volume that changes letter:** if you mark D: and the letter is V:, the dry run says that D: becomes V:. The wizard has looked for shares, service programs, AD DS, SQL Server, DHCP, WSUS, IIS, DFS Replication, the search index, page file and crash dump settings and VMs on D: (any of them makes D: "in use"). It has not looked for the data of other programs: change their paths to V:. If the ISO of question 15 is on D:, the wizard reads it from V: afterwards and keeps that path in the saved answers.
- **The safety check:** the place you mark is saved with its identity (the disk's unique ID and the position of the partition), so a later run finds it even when the disk numbers change, and refuses it when it is no longer the same place. If a saved key and the saved identity name different places, the place is never guessed: the questions mark it again, and a settings file stops the run. Right before the change the wizard checks again that the place is still the one of the plan: same disk (unique ID and serial number), same partition, the same free space. If not, it stops with "Nothing was changed". Read the name of the disk, its size and its serial number in the step before you answer.
- **Little free space:** if the place has less free space than the VM disk plus 20 GB, the dry run shows a WARN.

### The network ports (step 1.1)

Every physical port is renamed Port1, Port2 and so on, in hardware order. Then no name has a space and you choose ports by number.

- A port that already has a PortN name keeps it, so the numbers stay the same in every run.
- The old and new names are kept in `HyperV-Node.port-names.json` next to the script. An old name still works in a settings file.
- A port whose new name is held by another adapter keeps its old name, and the dry run says so. To free the name: Device Manager > View > Show hidden devices, then uninstall the greyed-out adapter.

### The virtual switch (step 1.6)

The name of the switch MUST be the name of the switch on the cluster nodes. A VM that moves is connected again by that name.

- **Which ports:** at most 2. Two marked ports always make one teamed switch (Switch Embedded Teaming, SET). Both physical switch ports must carry the same VLANs. Two ports of different card models or speeds give a warning: Microsoft supports a SET team only on identical ports.
- **A port in an old Windows NIC team (LBFO)** is refused, because a Hyper-V switch cannot use one on Windows Server 2022. Remove that team first, from the iDRAC console (the message names the command, `Remove-NetLbfoTeam -Name '<team>'`), give its address back to one of its ports, then choose phase 1 again. The switch then makes its own team (SET) of the two ports.
- **The host's own network:** the host gets a virtual card on the switch only when the marked ports carry its address (a self-assigned 169.254.x.x address does not count). If it does, the dry run says so and lists what moves: the VLAN of the host, the driver VLANs of the ports, and a second address that gets its own host card, for example `vEthernet (Port2)`.
- **The network drops for some seconds.** Run the wizard from the iDRAC virtual console or at the server. When the host's own network moves to the switch, the wizard refuses to run the step over RDP or PowerShell remoting.
- **If the network does not come back:** after the switch is made, the wizard waits up to 120 seconds for the host's address and the default gateway to answer. If they do not, the wizard removes the switch again, gives each port its VLAN back, and puts the saved addresses, gateway and DNS back on their ports. It stops with a sentence that says exactly what came back. Then check that the physical switch ports carry those VLANs tagged. Only the IPv4 settings are saved and restored: put a static IPv6 setting back by hand if the port had one.
- **Ctrl+C during the step:** the wizard undoes the step as it does after a failed proof. It prints "The switch step was stopped: it is undone now. Wait for the next line (up to a minute); do not press Ctrl+C again." and then "The switch step was stopped before the host's network was proven." with what was undone. See the chapter on the first page.
- **A switch of this name already exists:** if it is an External switch, it is kept. If it exists but is not External, phase 1 stops with a FAIL. If an earlier run left the move of a VLAN half done, step 1.6 finishes it.
- **The VM's VLAN:** question 13 gives the test VM's own network card a VLAN ID. Its default is the VLAN of the port that carries the host's address, else the VLAN of the marked ports, because their driver tagged the traffic of the VMs too. The switch on the cluster nodes must carry that VLAN. The readiness list (check 7) shows the switch name and the VLAN.
