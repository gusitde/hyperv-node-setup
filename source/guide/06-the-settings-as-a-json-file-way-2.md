## The settings as a JSON file (way 2)

The settings come from one of two places.

| Way | What happens |
|-----|--------------|
| 1 Questions | Phase 1 asks what it needs, with the reason under each question and the default in [brackets]. Phase 2 asks for the cluster. The answers are saved in `HyperV-Node.answers.json` next to the script and used again in the next run. |
| 2 A JSON file | You start the wizard with `-ConfigFile <file>`. No setting is asked. Every change is still asked. A required setting that is missing stops the phase. |

A value that you give on the command line wins over both. The wizard never writes a settings file of way 2. It only reads it.

Use way 2 when you want the same settings in every run and no questions.

1. Copy `HyperV-Node.example.json` to `HyperV-Node.json`.
2. Find out the port numbers and the key of the place for the VMs. Start phase 1 at the console: it prints the PORTS table before its questions. Answer question 1 with Enter, read the STORAGE list that question 2 shows, then press Esc. The wizard says "Cancelled. Nothing was changed." Note the numbers of the ports and the key of the place, for example `D:` or `Disk0Free`.
3. Fill in the values:
   - Every backslash in a path is written twice. An empty value takes the default. Keys that start with an underscore are notes.
   - `DataTarget` is the key from the STORAGE list. Left empty, the wizard takes the one empty PERC virtual disk by itself, or the disk given by `DiskNumber`. For a "keep" line (a volume used as it is), leave `DataTarget` empty and set `DriveLetter` to its letter instead. The saved answers also hold `DiskUniqueId` and `DataTargetId`, the identity of the marked place: leave them out of a file you write yourself.
   - `DiskNumber` is -1 when no disk number is given. A `DiskNumber` in a file is trusted by its number alone: the wizard cannot tell that it is the disk you meant. Give the place by its key (`DataTarget`) where you can: the STORAGE list shows its name, size and serial number before you answer.
   - `NetAdapterName` takes 1 or 2 port numbers from the PORTS list, for example `[1, 2]`. The names `["Port1", "Port2"]` work too.
   - `VMVlanId` left empty takes the VLAN of the marked ports. 0 means no VLAN.
   - `ClusterName` is the cluster to link this host with (phase 2). Left empty, nothing is linked: phase 2 has nothing to do, phase 3 scans this host only, and phase 5 asks for it at the console, or stops with "No cluster is named: phase 5 needs the cluster that the VMs move to and from. Give ClusterName in the settings file or on the command line, or answer the question at the console."
   - Save the file as UTF-8 (Notepad: Save as > Encoding UTF-8).

```json
{
  "DataTarget": "D:",
  "DriveLetter": "V",
  "VolumeLabel": "HyperV-Data",
  "MigrationNetwork": "",
  "MaxMigrations": 2,
  "SwitchName": "ClusterSwitch",
  "NetAdapterName": [1, 2],
  "VMName": "VM01",
  "CpuCount": 4,
  "MemoryGB": 8,
  "DiskGB": 127,
  "GuestOS": "Windows",
  "VMVlanId": "",
  "TargetVersion": "10.0",
  "IsoPath": "C:\\ISO\\WS2022.iso",
  "RestartIfNeeded": false,
  "ClusterName": "AZL-OLD"
}
```

4. Start the wizard with the file. The first page then says "Settings from: file ...":

```powershell
.\Setup-HyperVNode.ps1 -ConfigFile .\HyperV-Node.json
```

5. Use the same command again after the restart of Windows. The wizard reads the file again each time.
6. `SwitchName`, `NetAdapterName` and `IsoPath` have no default. If one of them is missing, or no place for the VMs is chosen, phase 1 stops before it changes anything, also before Hyper-V is installed. It says "Missing setting(s)".
7. If `IsoPath` is on the volume that gets a new letter, change `IsoPath` in your file to the new letter before the run after the restart (the dry run warns about it). The same holds for the settings file itself when it is on that volume.
8. A setting that is wrong stops the run at once, with the name of the setting and the reason. A key that the wizard does not know is refused ("unknown setting").
9. To see every setting and where its value comes from, choose **8) Settings** on the first page. For a settings file, the wizard says that the settings come from a file: change them there.

The limits of the settings. A value outside them is refused with the name of the setting and the reason, in a file and on the command line alike:

| Setting | Limit |
|---------|-------|
| `DriveLetter` | one letter from D to Z (`V:` is taken as V) |
| `VolumeLabel` | letters, digits, space, `_` or `-`, 1 to 32 characters |
| `MigrationNetwork` | empty, or an IPv4 subnet like `10.10.50.0/24` |
| `MaxMigrations` | 1 to 16 |
| `SwitchName` | 1 to 100 characters, without a backslash, slash, colon, asterisk, question mark, quote, angle bracket, vertical bar or square bracket |
| `NetAdapterName` | 1 or 2 ports, by number or by name |
| `VMName` | letters, digits, `.` `_` `-`, starting with a letter or digit, at most 63 |
| `CpuCount` | 1 to 240 |
| `MemoryGB` | 1 to 4096 |
| `DiskGB` | 20 to 65536 |
| `VMVlanId` | 0 to 4094 |
| `GuestOS` | Windows or Linux |
| `TargetVersion` | 8.0, 9.0, 10.0, 11.0 or 12.0 |
| `DiskNumber` | -1 to 999 |
| `ClusterName` | a computer name (letters, digits, hyphens, dots), not an address |
| `DiskUniqueId`, `DataTargetId` | text of at most 300 characters |
| `EventLogs` | the names of the Windows event logs of this server that the detail log reads (see the chapter on the files): a list, or one text with commas; at most 40 names of at most 200 characters each. `*` stands for every enabled log that holds events of the run (Windows has written to it since the run began), less the logs of `EventLogsSkip`. Left out, it is `*`. Names next to `*` are read as well. |
| `EventLogsSkip` | the logs that `*` leaves out: they are read only when `EventLogs` names them. Left out, it is 4 logs: Security, Microsoft-Windows-PowerShell/Operational, Windows PowerShell and PowerShellCore/Operational (they can hold what was typed at a console, and a script with a password in it) |
| `EventMaxPerRead` | 10 to 100000 (2000 when left out): the most events that one read of one log takes |
| `EventNodeSeconds` | 5 to 600 (30 when left out): the seconds that one read of the events of a node may take, after a step failed on that node |

`EventLogs`, `EventLogsSkip`, `EventMaxPerRead` and `EventNodeSeconds` are only keys of the settings file: they are never asked and are no parameters.

These options belong to the command line. `-DataTarget` and `-DiskNumber` are also keys of the settings file. `-MinDiskTB` is not: it is command line only.

| Parameter | What it does |
|-----------|--------------|
| `-DataTarget D:` | The place for the VMs, by its key in the STORAGE list (D:, Disk0Free, Disk2, Disk1Part3). |
| `-DiskNumber 3` | Older way to name an empty disk for the data volume. `DataTarget` Disk3 does the same. |
| `-MinDiskTB 5` | The smallest empty PERC disk (in TB) that the wizard takes by itself when `DataTarget` is empty. A safety limit, never asked, command line only. |

Every setting of the questions can also be given on the command line, with the name used in the JSON file (for example `-SwitchName`, `-VMName`, `-IsoPath`, `-ClusterName`). A setting given there is not asked. A value on the command line is checked by the same table as a value in a settings file, so both take the same forms: `-DataTarget D` is taken as D: and `-DriveLetter V:` as V. A value that is refused ends the run with "FAIL  The command line: <Setting>: <why>. Nothing was changed." (exit code 1). Only `-Phase` (1 to 4) and `-MinDiskTB` (1 to 1000) have limits of their own.
