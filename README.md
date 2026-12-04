# Hyper-V node setup

`Setup-HyperVNode.ps1` turns a Dell server (C: plus a PERC virtual disk of about 7 TB) into a
Hyper-V host with one Generation 2 VM that is ready for a shared-nothing live migration to a
Windows Server 2022 (or later) cluster. Constrained delegation is left for later, by design.

## Download

The latest release holds `HyperV-Node-Setup-<version>.zip` with everything below. Its SHA-256 is in
the release notes.

| File | What it is |
|---|---|
| `Setup-HyperVNode.ps1` | the script (Windows PowerShell 5.1, run as Administrator on the server) |
| `Setup-HyperVNode.ps1.txt` | the same script as text, for mail filters that block .ps1 |
| `HyperV-Node.example.json` | the settings file for way 2 |
| `GUIDE.html` | the step-by-step guide: open it in a browser first |
| `WIZARD-MOCKUP.html` | each of the 16 questions, what it does and what it changes |

## New in 1.3.2

- Two marked ports always make one teamed switch (Switch Embedded Teaming, SET). Their driver VLANs may differ: the host's card gets the VLAN of the port that carries the host's address, and both drivers go to VLAN 0. If both ports carry an address, the second one moves to its own host card on the switch (`vEthernet (Port5)` for example) with its VLAN, so nothing is lost.
- If the network does not come back, the undo gives each port its own VLAN and address back.
- Two ports of different card models or speeds give a warning in the plan (Microsoft supports SET only on identical ports). Ports in an old Windows NIC team (LBFO) are still refused, with the steps to remove the team.

## New in 1.3.1

- The confirmation takes yes in any case: YES, Yes or yes.
- Storage Spaces disks are listed. On the first real server the 7 TB is a Storage Spaces RAID 5 with the volume E:, which 1.3.0 left out of the list.
- Every volume with a letter has two lines: "E:" (it gets the new letter) and "keep E:" (it keeps its letter and the VMs go on it as it is). A volume in use has only its "keep" line.
- Under the list, "Not listed: ..." names every disk or partition of 100 GB or more that is left out, with the reason and what to do (an offline disk, an MBR disk, a volume without NTFS, C: filling its disk).
- A volume in use shows its label and free space in the list.

## New in 1.3.0

- The script lists every place the VMs can go: an existing NTFS or ReFS volume (it only gets the drive letter; nothing on it is erased), the free space on a GPT disk, also on the disk of C: (a new volume there), or a RAW disk (erased and set up). You mark one in a window, never type it; in a JSON file it is `DataTarget`. The place gets the drive letter (V: by default) and Hyper-V's default folders.
- A volume that something uses by its letter (a share, a service, AD DS, SQL Server, IIS, a page file, a VM ...) never gets a new letter: it is listed as "in use, keeps the letter", and marking it puts the VMs on it as it is.
- The marked place is saved with its identity (the disk's unique ID and the partition's position): a later run finds it when disk numbers change, and refuses it when it changed or when an edited key names another place.
- Saved answers of an earlier run are used by the dry run; with -Apply, only what they lack is asked.
- Fixes from the peer review of 1.2.0, and `Get-Help .\Setup-HyperVNode.ps1` shows the help again.

1.2.0 ran on the first real server and stopped safely, before any change, at storage: the 7 TB was not an empty disk. 1.3.0 is the answer to that run.

## New in 1.2.0

- Every physical network port is renamed Port1, Port2 ... in hardware order (no spaces); a port that already has a PortN name keeps it. Old and new names are kept in `HyperV-Node.port-names.json` next to the script.
- The ports for the switch are marked, never typed: a window with check boxes (or a console check list without a desktop), at most 2 ports.
- A VLAN ID set in the ports' drivers moves to the host's virtual card when the switch is built. If the host's address and gateway do not come back within 120 seconds, the switch is removed, the VLAN and the saved address are put back, and the run stops with what came back.
- A new question gives the VM's network card a VLAN ID (default: the ports' VLAN).
- The first lines of every run check that the PowerShell modules it needs are on the server.

## In short

1. Copy the folder to C: on the server, open PowerShell as Administrator,
   `Set-ExecutionPolicy -Scope Process Bypass -Force`.
2. `.\Setup-HyperVNode.ps1` is a dry run: it shows the plan and changes nothing.
3. Way 1: `.\Setup-HyperVNode.ps1 -Apply` asks the settings (the place for the VMs and the ports are marked in a window). Way 2:
   `.\Setup-HyperVNode.ps1 -Apply -ConfigFile .\HyperV-Node.json` reads them from a file.
4. Type yes. After the Hyper-V restart (exit code 10) run the same command again.
5. After the OS is installed in the VM: `-PrepareMove -Apply`, then `-CheckReady`.

Run it from the iDRAC console or at the server: creating the switch moves the server's own network, and that step is refused over RDP or PowerShell remoting.
Run the dry run first, and read the STORAGE list and the PLAN before you type yes.

## Tests and sources

| Folder | What it is |
|---|---|
| `tests/` | Pester tests of the script (743), with every Windows cmdlet stubbed, so they run anywhere PowerShell 7 runs |
| `source/` | `GUIDE.md`, the source of `GUIDE.html`, and `build-html.py`, which builds it (`python3 source/build-html.py`) |

Run the tests: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests -Output Detailed"` (Pester 5 or later).
