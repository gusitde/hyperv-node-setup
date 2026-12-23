# Task 14.4 for real: the install media. It asks what only the person at the console knows (which port of the
# server is cabled to the management network, the password of the local administrator of the new system, the
# image when the parameters do not name it), builds the install image of this server (Install/Image.ps1), opens
# the server that hands it out (Install/Serve.ps1), and gives the iDRAC its address as a virtual drive. The server
# itself is not started here. What the task opens on this server is closed when the step ends, however it ends:
# the port, the server for the image, and the image, which holds a password.

# The task, from its texts in the data file. Its questions are its own.
function New-ChapterTwoRealStep14x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'install media'; Ask = 'Make the install media of the server and offer it to its iDRAC?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)" }; Again = $true }
    $step.Ready = { param($c, $s) Set-InstallMediaPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-InstallMediaStep -Ctx $c }
    $step.Check = { param($c, $s) Test-InstallMediaStep -Ctx $c }
    return (New-FlowStep @step)
}

# Prepares the task before its head is shown: its question names the server. Returns why it is left out, or '': no
# sign-in to the iDRAC, or a session that cannot ask. A server that the guard refuses throws: no image is built for it.
function Set-InstallMediaPlan {
    param($Ctx, $Step)
    $leftOut = Get-InstallStepLeftOut -Ctx $Ctx
    if (-not $leftOut) { $leftOut = Get-InstallDoneReason -Ctx $Ctx }
    if ($leftOut) { return $leftOut }
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this task are asked at the console of the server' }
    $null = Assert-ServerGuard -Ctx $Ctx
    $Step.Ask = "Make the install media for $($Ctx.Idrac.Plan.name) and offer it to its iDRAC?"
    return ''
}

# What the person at the console is asked, in one place: @{ Plan; Port; Own; Secret }. The image is put into the
# plan. Throws when an answer is not given: nothing is built then.
function Read-InstallAnswers {
    param($Ctx)
    $plan = Get-InstallPlan -Ctx $Ctx
    $plan.Disk = Read-InstallBootDisk -Ctx $Ctx
    $plan.Image = Read-InstallImage -Saved "$($plan.Image)"
    $port = Read-InstallPort -Ports @(Get-InstallPorts -Session $Ctx.Idrac.Session)
    $own = Read-InstallOwnAddress -Addresses @(Get-InstallOwnAddresses)
    $secret = Read-InstallPassword -Name "$($plan.Name)"
    if (-not $secret) { throw 'no password was given for the local administrator: nothing was built' }
    return @{ Plan = $plan; Port = $port; Own = $own; Secret = $secret }
}

# Builds the image of this server in its folder and deletes the staged texts at once: they hold the password.
# Returns the bytes of the image.
function Write-InstallMedia {
    param($Install)
    $plan = $Install.Plan
    $first = @{ Address = $plan.Address; Prefix = $plan.Prefix; Gateway = $plan.Gateway; Dns = $plan.Dns
        Mac = $Install.Port.Mac; Alive = $Install.Media.Alive; Wizard = $Install.Own }
    $texts = @{ Answer = (Get-InstallAnswerText -Plan $plan -Password $Install.Secret); Pick = (Get-InstallPickText -Disk ([int]$plan.Disk))
        Shell = (Get-InstallShellText); Complete = (Get-InstallCompleteText); First = (Get-InstallFirstText -Plan $first) }
    $stage = Write-ChapterTwoInstallStage -Folder $Install.Folder -Texts $texts
    try { return (Build-ChapterTwoInstallImage -Iso "$($plan.Image)" -Stage $stage -Out $Install.Image -Label "AZL_$($plan.Tag)") }
    finally { if ([System.IO.Directory]::Exists($stage)) { [System.IO.Directory]::Delete($stage, $true) } }
}

# Takes the folder of this server for this window, after what an earlier run left was deleted: its own leftovers
# when the task is tried again, and those of a run that was closed with its window. Returns @{ Folder; Lock }.
function Open-InstallFolder {
    param($Ctx)
    Close-ChapterTwoInstall -Ctx $Ctx
    Reset-ChapterTwoInstallLeft
    $folder = Get-ChapterTwoInstallFolder -Tag "$($Ctx.Idrac.Plan.serviceTag)"
    $lock = Lock-ChapterTwoInstallFolder -Folder $folder
    if (-not $lock) { throw "another window of the wizard works on $($Ctx.Idrac.Plan.name): its install files are in use. Nothing was changed" }
    Reset-ChapterTwoInstallFiles -Folder $folder
    return @{ Folder = $folder; Lock = $lock }
}

# The work of the task: the answers, the server for the image, the image, and the virtual drive of the iDRAC. When
# anything fails, what was opened is closed again and what was built is deleted.
function Invoke-InstallMediaStep {
    param($Ctx)
    $held = Open-InstallFolder -Ctx $Ctx
    $Ctx.Install = $held
    $install = Read-InstallAnswers -Ctx $Ctx
    $session = $Ctx.Idrac.Session
    $install.Folder = $held.Folder
    $install.Lock = $held.Lock
    $Ctx.Install = $install
    $install.Image = Join-Path $install.Folder 'media.iso'
    $install.Media = Open-ChapterTwoMediaServer -File $install.Image -Address $install.Own -Allowed @("$($session.Address)", "$($install.Plan.Address)")
    [System.IO.File]::WriteAllText((Join-Path $install.Folder 'port'), "$($install.Media.Port)")
    Test-InstallMediaPath -Ctx $Ctx -Install $install
    Write-Line 'INFO' "The install goes to disk $($install.Plan.Disk), the boot mirror: the installer proves it by its model first."
    $install.From = Get-InstallImageFacts -Path "$($install.Plan.Image)"
    Write-Line 'INFO' "The install image of $($install.Plan.Name) is built from $(Split-Path -Leaf $install.Plan.Image): about five minutes."
    $install.Bytes = Write-InstallMedia -Install $install
    Write-Line 'INFO' "The iDRAC is given the image as its virtual drive: it reads it from $($install.Own), port $($install.Media.Port)."
    Dismount-ChapterTwoMedia -Session $session
    Mount-ChapterTwoMedia -Session $session -Url "$($install.Media.Url)" -Seconds 180
}

# Proves in seconds, before the image is built, that the iDRAC reaches this server: it is offered a file of this run
# that is not there (probe.iso). It asks this server for it, is refused, and says so; the server counts the request.
# Without a request the task fails, and nothing is built. When the iDRAC's answer timed out, the network does
# not let it reach this server on the port. When it answered, its own words say why: virtual media without its
# licence or detached, a drive in use, an earlier offer that still runs.
function Test-InstallMediaPath {
    param($Ctx, $Install)
    $session = $Ctx.Idrac.Session
    $media = $Install.Media
    $where = "$($Install.Own), port $($media.Port)"
    Write-Line 'INFO' "The iDRAC is asked to reach this server at $where, before the image is built."
    Dismount-ChapterTwoMedia -Session $session
    $said = 'it took the offer without asking this server for the file'
    try { Mount-ChapterTwoMedia -Session $session -Url "$($media.Probe)" } catch { $said = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
    for ($try = 0; $try -lt 5 -and [long]$media.Server.Probed -eq 0; $try++) { Start-Sleep -Seconds 2 }
    if ([long]$media.Server.Probed -gt 0) { return }
    $idrac = "the iDRAC ($($session.Address))"
    if ($said -match '\(no answer: Timeout: ') { throw "$idrac cannot reach this server at ${where}: the network between them must let it. Nothing was built" }
    throw "$idrac did not ask this server at $where for the file it was offered ($said). Nothing was built"
}

# Reads the task back: the virtual drive of the iDRAC holds the image of this run.
function Test-InstallMediaStep {
    param($Ctx)
    $install = $Ctx.Install
    if (-not $install -or -not $install.Media) { return (New-StepCheck -Ok $false -Bad 'no install image was offered') }
    $drive = Get-ChapterTwoMedia -Session $Ctx.Idrac.Session
    $held = $drive.Inserted -and "$($drive.Image)" -eq "$($install.Media.Url)"
    if (-not $held) { return (New-StepCheck -Ok $false -Bad 'the virtual drive of the iDRAC does not hold the image of this run') }
    $size = [math]::Round([double]$install.Bytes / 1GB, 1)
    $good = "the iDRAC holds the install image of $($install.Plan.Name) ($size GB); port $($install.Media.Port) is open for it"
    return (New-StepCheck -Ok $true -Good $good)
}

# Says what is left of the install files of one server after they were deleted: nothing, or the image, which holds
# a password, with its place.
function Write-InstallLeft {
    param([string]$Folder)
    $image = Join-Path $Folder 'media.iso'
    $stage = Join-Path $Folder 'stage'
    if (-not [System.IO.File]::Exists($image) -and -not [System.IO.Directory]::Exists($stage)) {
        Write-Line 'INFO' 'The install image is deleted, and the port for it is closed again.'
        return
    }
    Write-Line 'WARN' 'The install image could NOT be deleted. It holds a password: delete this folder by hand.'
    Write-Line 'WARN' "  $Folder"
}

# Closes what the install opened on this server, at the end of the step, however it ended: the image is taken out
# of the virtual drive, the server for the image and its port are closed, the image is deleted, and the folder is
# given back. A step that opened nothing does nothing here.
function Close-ChapterTwoInstall {
    param($Ctx)
    if (-not $Ctx -or -not $Ctx.Install -or -not $Ctx.Install.Folder) { return }
    $install = $Ctx.Install
    $folder = "$($install.Folder)"
    if ($install.Media) {
        try { if ($Ctx.Idrac -and $Ctx.Idrac.Session) { Dismount-ChapterTwoMedia -Session $Ctx.Idrac.Session } } catch { $null = $_ }
        Close-ChapterTwoMediaServer -Media $install.Media
    }
    try { Reset-ChapterTwoInstallFiles -Folder $folder } catch { $null = $_ }
    foreach ($name in 'port', 'in-use') {
        if ($name -eq 'in-use' -and $install.Lock) { $install.Lock.Dispose() }
        try { [System.IO.File]::Delete((Join-Path $folder $name)) } catch { $null = $_ }
    }
    if ($install.Media) { Write-InstallLeft -Folder $folder }
    $Ctx.Install = $null
}
