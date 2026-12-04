# Hyper-V node setup

`Setup-HyperVNode.ps1` turns a Dell server (C: plus one PERC virtual disk of about 7 TB) into a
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

## New in 1.2.0

- Every physical network port is renamed Port1, Port2 ... in hardware order (no spaces); a port that already has a PortN name keeps it. Old and new names are kept in `HyperV-Node.port-names.json` next to the script.
- The ports for the switch are marked, never typed: a window with check boxes (or a console check list without a desktop), at most 2 ports.
- A VLAN ID set in the ports' drivers moves to the host's virtual card when the switch is built. If the host's address and gateway do not come back within 120 seconds, the switch is removed, the VLAN and the saved address are put back, and the run stops with what came back.
- A new question gives the VM's network card a VLAN ID (default: the ports' VLAN).
- The first lines of every run check that the PowerShell modules it needs are on the server.

## In short

1. Copy the folder to C: on the server, open PowerShell as Administrator,
   `Set-ExecutionPolicy -Scope Process Bypass`.
2. `.\Setup-HyperVNode.ps1` is a dry run: it shows the plan and changes nothing.
3. Way 1: `.\Setup-HyperVNode.ps1 -Apply` asks the settings (the ports are marked in a window). Way 2:
   `.\Setup-HyperVNode.ps1 -Apply -ConfigFile .\HyperV-Node.json` reads them from a file.
4. Type YES. After the Hyper-V restart (exit code 10) run the same command again.
5. After the OS is installed in the VM: `-PrepareMove -Apply`, then `-CheckReady`.

Run it from the iDRAC console or at the server: creating the switch moves the server's own network, and that step is refused over RDP or PowerShell remoting.
Not yet run on real hardware; the first real run should be a dry run.

## Tests and sources

| Folder | What it is |
|---|---|
| `tests/` | Pester tests of the script (436), with every Windows cmdlet stubbed, so they run anywhere PowerShell 7 runs |
| `source/` | `GUIDE.md`, the source of `GUIDE.html`, and `build-html.py`, which builds it (`python3 source/build-html.py`) |

Run the tests: `pwsh -NoProfile -Command "Invoke-Pester -Path ./tests -Output Detailed"` (Pester 5 or later).
