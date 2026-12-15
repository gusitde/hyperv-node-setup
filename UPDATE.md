# Update the wizard from 2.4.3 to 2.4.4

This page is for you when the wizard (Setup-HyperVNode) already runs on a server in version 2.4.3 and
you want version 2.4.4 there. It takes about five minutes, most of it the download. The update itself
runs for about one minute.

**What the update does.** It puts the files of the new version into the folder that you already use.
**What stays.** Everything that the wizard saved in that folder: your answers, the notes of the
phases, the scan, the reports, the record of the moves and the logs. The phases that you have done
stay done. Nothing on the server is changed but that one folder: no VM, no switch, no setting of
Windows, nothing on the cluster.

Do not copy the new folder over the old one by hand, and do not start again in an empty folder: both
lose what the wizard saved.

## Before you start

- You are at the server on which the wizard runs, signed in as you always are for the wizard, in
  Windows PowerShell started as Administrator.
- No move is running. Do the update between two moves, and close every other window in which the
  wizard is open.
- You know the folder of the wizard. In this page it is `C:\Program Files\HyperV-Node-Setup`.
- The first lines of the wizard show `V 2.4.3`. If they show an older version, go to
  "If your version is older than 2.4.3" below.

## Step by step

1. **Download the zip to the server.** Take `HyperV-Node-Setup-2.4.4.zip` from the
   [release 2.4.4](https://github.com/gusitde/hyperv-node-setup/releases/tag/v2.4.4).

2. **Compare its SHA-256.** It must be the value below. If it is not, do not use the file: download
   it again.

   ```powershell
   Get-FileHash .\HyperV-Node-Setup-2.4.4.zip -Algorithm SHA256
   ```

   ```
   F8FF61EC85A7F6C93CA0482FB3128AE2405997AE32CAABF9853AA545D0EAC556
   ```

3. **Unblock the zip** if Windows shows **Unblock** in its properties (right-click, Properties).
   You do not unzip it: the wizard reads the zip itself.

4. **Start the wizard as you always do**, and type **U** on the first page:

   ```
        U) Update: put a newer version of the wizard into this folder (what you have done stays)
   ```

5. **Choose the zip.** A file window opens: go to the zip and choose it. On a server without a
   desktop the wizard asks for the path, and you type it.

6. **Read what the wizard found, and say yes.** It shows the version in the zip, the version in the
   folder, and the SHA-256 of the zip. Compare the SHA-256 with step 2 once more, then answer **y**:

   ```
     INFO  The zip C:\Users\you\Downloads\HyperV-Node-Setup-2.4.4.zip holds version 2.4.4. This folder (C:\Program Files\HyperV-Node-Setup) holds version 2.4.3.
     INFO  SHA-256 of the zip: F8FF61EC85A7F6C93CA0482FB3128AE2405997AE32CAABF9853AA545D0EAC556

     Put version 2.4.4 into this folder?
     > [y/N]:
   ```

   A no, or Enter, changes nothing and takes you back to the first page.

7. **Wait for the last lines.** The wizard copies the folder as it is to a folder next to it, replaces
   its own files, compares each of them by SHA-256, and reads every file that you saved before and
   after:

   ```
     OK    The folder as it was is copied to C:\Program Files\HyperV-Node-Setup.before-2.4.4-<date>-<time> (<n> file(s)).
     OK    C:\Program Files\HyperV-Node-Setup holds version 2.4.4 now: 204 file(s) of the wizard, each the same as in this folder (SHA-256).
     OK    <n> other file(s) are as they were (SHA-256 before and after): HyperV-Node.answers.json, HyperV-Node.phases.json, ...
     OK    This folder holds version 2.4.4 now. This window still runs version 2.4.3.
     INFO  The wizard ends now. Start it again: it runs the new version, and the first page shows the phases you have done.
     INFO  Exit code 11: this folder holds a new version of the wizard, or the files of an earlier install: start it again.
   ```

8. **Start the wizard again**, the same way as before.

## How you know that it worked

- The three OK lines of step 7 are there: the copy, "holds version 2.4.4 now: 204 file(s)", and
  "other file(s) are as they were".
- The first lines of the wizard now show `V 2.4.4`.
- The first page shows the same phases as done as before the update, with the same times.

When the new version has run and you are content, remove the copy
`C:\Program Files\HyperV-Node-Setup.before-2.4.4-<date>-<time>`. Until then it is your folder exactly
as it was before the update.

## If something stops

| What you see | What it means | What to do |
|---|---|---|
| The first page has no entry U | The folder holds a version older than 2.4.3 | Use "If your version is older than 2.4.3" below |
| The SHA-256 is not the one of step 2 | The file is not the release zip | Do not use it. Download it again from the release page |
| The wizard refuses the zip and says why | It is not a zip of the wizard, or it is older than the folder | Choose `HyperV-Node-Setup-2.4.4.zip`. Nothing was changed |
| "FAIL  The update did not end: ..." and "The folder was not changed." | A step failed before any file was replaced | Read the reason, put it right, type U again |
| "FAIL  The update did not end: ..." and a line "To put the folder back as it was: ..." | A step failed after files were replaced | Run the two commands of that line, then start again at step 4 |

## Going back to 2.4.3

The copy of step 7 is the folder as it was. To go back, close the wizard and run, as Administrator,
with the name of your copy. Nothing is deleted: the folder with 2.4.4 is set aside under another
name.

```powershell
Rename-Item -LiteralPath 'C:\Program Files\HyperV-Node-Setup' -NewName 'HyperV-Node-Setup.with-2.4.4'
Rename-Item -LiteralPath 'C:\Program Files\HyperV-Node-Setup.before-2.4.4-<date>-<time>' -NewName 'HyperV-Node-Setup'
```

Start the wizard as before: it runs 2.4.3 again. What the wizard saved after the update (new logs, a
move that you made with 2.4.4) is in the folder `HyperV-Node-Setup.with-2.4.4`, not in the folder
you went back to. Remove that folder only when you are sure that you need nothing from it.

## If your version is older than 2.4.3

Its first page has no entry U. The new zip brings its own update script, which does the same:

1. Close the wizard.
2. Unzip `HyperV-Node-Setup-2.4.4.zip` to a new, empty folder. Not into the folder you use.
3. Open Windows PowerShell as Administrator in that new folder and run:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   .\Update-HyperVNode.ps1 -Folder 'C:\Program Files\HyperV-Node-Setup'
   ```

4. Answer **y** to its one question. Its last lines are the first three OK lines of step 7 (the
   copy, "holds version 2.4.4 now: 204 file(s)", "other file(s) are as they were"), and it ends with
   exit code 0. The lines about the window and about exit code 11 come only from entry U. A no ends
   the script with exit code 2 and changes nothing.
5. Start the wizard from the folder you use, as before.

## The other way: a new folder, and the old one stays as it is

If you would rather keep the old folder untouched: unzip the new version to a new folder under
`C:\Program Files` (for example `C:\Program Files\HyperV-Node-Setup-2.4.4`), start the wizard there,
type **I** on the first page, and choose the folder of the earlier install in the folder window.
After your yes the wizard copies what was saved there into the new folder, compares each file by
SHA-256, and ends with exit code 11. Start it again: the first page shows the phases you have done.
The old folder is not changed. From then on, start the wizard from the new folder.

## What is different for you in 2.4.4

- **"Prove the path" starts in the cluster.** The wizard makes a small test VM on a node of the
  cluster and moves it to this server. The test VM of phase 1 is no longer used for it.
- **The rights of your account are said and then read**, at "Prove the path" and at the start of each
  flow that moves VMs. A right that is not found is named with its place and with how it is given. No
  right needs a domain administrator: the account is a domain user in the Administrators group of
  this server and of each node of the cluster.
- **A check ends no move by itself.** A right that the scan did not find is a warning and one
  question.
- **The proof of the path names the account that made it.** A proof on record from an earlier
  version names no account, so the row "The file path between the two sides" of entry R shows NOT
  KNOWN for it until you choose "Prove the path" once with 2.4.4. The moves do not wait for that
  row: the proof is a rehearsal, not a condition.

How a VM is moved is the same as in 2.4.3. The full list is in the
[release notes](https://github.com/gusitde/hyperv-node-setup/releases/tag/v2.4.4), and every detail
of the update is in the guide, in the chapter on copying the folder to the server.
