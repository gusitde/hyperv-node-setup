## Copy the folder to the server

1. Before you unzip, compare the SHA-256 of the zip file with the SHA-256 on the release page. They must be the same. If they are not, do not use the file.

```powershell
Get-FileHash .\HyperV-Node-Setup-2.8.0.zip -Algorithm SHA256
```

2. If you downloaded the zip file: right-click it > Properties > check **Unblock** if Windows shows it > OK. Do this before you unzip, so that no file in the folder is blocked.
3. Unzip the file and copy the whole folder `HyperV-Node-Setup` to the server, to `C:\Program Files\HyperV-Node-Setup`. Why there: under C:\ every user of the server may add files to a new folder, and the wizard trusts what it finds in its folder. Under Program Files only administrators may. The folder must hold at least:
   - `Setup-HyperVNode.ps1`, the launcher
   - the folder `HyperVNode`, which holds the work, with `HyperVNode\Parts.psd1`, the list of its files. It must stay next to the launcher.
   - the folder `AzureLocalCluster`, which holds chapter 2 (the steps 7 to 18 of the first page), with `AzureLocalCluster\Parts.psd1`, the list of its files, and `Setup-AzureLocalCluster.ps1`, which starts chapter 2 alone. The folder must stay next to the folder `HyperVNode`. Without it the first page shows chapter 1 only.
   - `REPORT-TEMPLATE.html`, the page that step 4 fills in
   - `HyperV-Node.example.json`, the example of the settings file (way 2)
   - `DRY-RUN.html`, every screen of every task as the wizard prints it (you read it; the wizard does not need it)

   Copy the whole folder, not the script alone. Without the folder `HyperVNode` the script stops at once with the message that the folder is not next to it. Without `REPORT-TEMPLATE.html` step 4 warns and writes no report page.

   The wizard also checks its own folder before it reads anything on the server. When a file of `HyperVNode` is missing, or a script was added to it that is not in the zip, it stops with exit code 3 and says:

```
FAILED: the module HyperVNode could not be loaded: the folder HyperVNode is not as the zip holds it (missing: ...; not a part of the wizard: ...). Copy the whole folder from the zip again. Nothing was run.
```

   Copy the whole folder from the zip again. Do not add your own files to `HyperVNode`.

   Chapter 2 is checked the same way, when one of its steps is chosen: chapter 1 starts and works whatever the state of the folder `AzureLocalCluster` is. When a file of that folder is missing, or a script was added to it, the entry does not start. It says the line below, and Enter takes you back to the first page:

```
  FAIL  Chapter 2 cannot start: the folder AzureLocalCluster is not as the zip holds it (missing: ...; not a part of the wizard: ...). Copy the whole folder from the zip again. Nothing was run.
```
4. Open PowerShell as Administrator: Start > type PowerShell > right-click > Run as administrator. It must be Windows PowerShell, not PowerShell 7.
5. Change to the folder:

```powershell
cd "C:\Program Files\HyperV-Node-Setup"
```

6. Allow the script to run in this session:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
```

If the folder was unzipped from a zip file that was still blocked, unblock its files once, in the folder: `Get-ChildItem -Recurse | Unblock-File`.

**A newer version: update the folder you use.** Do not copy a new folder over the old one by hand, and do not start again in a new folder: the wizard saved your answers, the notes of the steps, the scan, the reports and the records next to the script, and the steps you have done are read from there. Download the zip of the new version to the server and compare its SHA-256 with the release page. Then there are two ways, and both do the same:

- **From the wizard (version 2.4.3 or newer): helper U of the first page.** Type U. A file window opens (on a server without a desktop the path is typed): choose the zip. The wizard reads the zip and shows the version it holds and its SHA-256, then asks once: "Put version <new> into this folder?". After the yes it ends; start it again and it runs the new version.
- **From the new zip (any version 2):** unzip it to a new folder, open Windows PowerShell as Administrator there and run the update script with the folder you use:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\Update-HyperVNode.ps1 -Folder 'C:\Program Files\HyperV-Node-Setup'
```

What the update does, in this order: it copies the folder you use, as it is, to a folder next to it (`<folder>.before-<new version>-<date>-<time>`); it replaces `Setup-HyperVNode.ps1`, `Setup-AzureLocalCluster.ps1`, the pages and the two folders `HyperVNode` and `AzureLocalCluster`, each as a whole, with the files of the new version (a folder that had no chapter 2 gets it here); it compares every one of those files by SHA-256 with the new version; and it reads every other file at the top of the folder before and after, also by SHA-256, and says that they are as they were. Its last lines are, for example:

```
  OK    C:\Program Files\HyperV-Node-Setup holds version 2.4.3 now: 201 file(s) of the wizard, each the same as in this folder (SHA-256).
  OK    21 other file(s) are as they were (SHA-256 before and after): HyperV-Node.answers.json, HyperV-Node.phases.json, HyperV-Node.scan.json, HyperV-Node.report.html, and 17 log and support file(s).
```

It changes nothing on the server but that folder. It refuses, and changes nothing, when the folder holds no wizard, when it holds a newer version than the zip, when the folder the update was started from does not hold chapter 2 (a copy that did not finish), and when that folder was itself used by the wizard (it holds saved files): start it from a folder unzipped fresh from the zip. A no changes nothing (exit code 2). When a task of the update fails, its FAIL line gives the reason and the two commands that put the folder back as it was. Remove the copy next to the folder once the new version has run. Close the wizard before the update when it is open from that folder; the update from helper U ends it for you.

**Or: start in a new folder and import.** You can also keep the old folder as it is and go on in a new one. Unzip the new version to a new folder under `C:\Program Files` (for example `C:\Program Files\HyperV-Node-Setup-2.4.3`), start the wizard there, and type I on the first page. A folder window opens (on a server without a desktop the path is typed): choose the folder of the earlier install. The wizard reads that folder first and says what it holds, then asks once: "Take what the wizard saved in <folder> into this folder?". After the yes it copies the answers, the notes of the steps, the scan, the reports, the records and the logs into the new folder, compares each by SHA-256, and ends; start it again and the first page shows the steps you have done. The folder of the earlier install is not changed.

The import takes nothing, and says why, when that folder holds nothing that a wizard saved; when it lies on a file share or on a drive that is not fixed, or accounts other than the administrators can change it (what is saved there steers the next run: read those files and copy them yourself if you trust them); and when the new folder already has saved files of its own with another content, because that would mix two installs. A file that the new folder holds already is never replaced. The import takes the files at the top of that folder whose names start with `HyperV-Node.` or `HyperV-Node_`: those are the names of what the wizard saves. Three things with such a name are not taken: the example settings file, a zip for support, and `HyperV-Node.json`, the usual name of a settings file of your own. The wizard says so when the folder holds one: copy your own settings file yourself.

The wizard writes its files next to the script (see the chapter on the files). It trusts what it finds there: the saved answers name the cluster of step 2, and the record of step 2 is the source of its undo. Keep the folder on the server's own disk, where only administrators may write. The first lines of every run check this. The wizard looks at the folder and at everything in it, hidden files too. It says so with a WARN when the owner of an entry is not one of the administrators group, the system and the account that runs the wizard, or when an entry lets any other account add or change files. The WARN names the folder and says who and what, for example which file.

**A folder on a file share, or on a drive that is not fixed.** The wizard also looks at the place of the folder. A path that starts with two backslashes (`\\server\share\...`) is a file share: its permissions are those of the file server, and its administrators are not the administrators of this server. A drive that Windows does not call a fixed drive (a network drive that was mapped to a letter, a USB stick) is no better, and so is a drive whose type the wizard cannot read. Such a folder counts as open, whatever its permissions say. The WARN of a run reads, for a share:

```
WARN  The folder of the wizard (\\fs01\tools\HyperV-Node-Setup) is on a file share. The wizard changes a server only when it is started from a folder on the server's own disk, so step 1, step 2, step 5, the RAID page, "Prepare the test VM for a move" and the steps of chapter 2 that change something (7, 8, 11, 13 to 16, 18) do not start from it. Copy the folder from the zip again to C:\Program Files\HyperV-Node-Setup and start the wizard there. Take a saved file along only after you have read it.
```

For a drive of another type the place says "is on a drive of the type Removable, not on a fixed drive of this server", and for a drive that cannot be read "is on a drive whose type could not be read".

A folder like that is refused for everything that changes something: step 1, step 2, step 5, the RAID page, "Prepare the test VM for a move" and the steps of chapter 2 that change something (7, 8, 11, 13 to 16, 18) do not start from it. They stop with a FAIL and exit code 1, before the permissions are read, and nothing is changed. The FAIL names the folder and the place and says that the wizard changes a server only when it is started from a folder on the server's own disk:

```
FAIL  Step 2 is not started: the folder of the wizard (\\fs01\tools\HyperV-Node-Setup) is on a file share, and the wizard changes a server only when it is started from a folder on the server's own disk. Copy the folder from the zip again to C:\Program Files\HyperV-Node-Setup and start the wizard there; take a saved file along only after you have read it. Nothing was changed.
```

For a folder that other accounts can change, the FAIL says that other accounts can change it, and why that matters. For step 5 it reads: "Step 5 is not started: accounts other than the administrators group, the system and the account that runs the wizard can change the folder of the wizard (<folder>), and what is saved there steers the next run. Copy the folder from the zip again to C:\Program Files\HyperV-Node-Setup and start the wizard there; take a saved file along only after you have read it. Nothing was changed."

Step 3, step 4 and the check of readiness go on with the WARN only.

The wizard prints no command that closes the folder. Closing it afterwards does not make a file trustworthy that somebody put there before. Copy the folder from the zip again to `C:\Program Files\HyperV-Node-Setup` and start the wizard there. Take a saved file along only after you have read it. The log of a run goes to the TEMP folder when the script folder cannot be written.
