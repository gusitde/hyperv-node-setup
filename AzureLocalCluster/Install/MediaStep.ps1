# Step 27.4 for real: the install media. It asks what only the person at the console knows (which port of the
# server is cabled to the management network, the password of the local administrator of the new system, the
# image when the parameters do not name it), builds the install image of this server (Install/Image.ps1), opens
# the server that hands it out (Install/Serve.ps1), and gives the iDRAC its address as a virtual drive. The server
# itself is not started here. What the step opens on this server is closed when the entry ends, however it ends:
# the port, the server for the image, and the image, which holds a password.

# The step, from its texts in the data file. Its questions are its own.
function New-ChapterTwoRealStep27x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'install media'; Ask = 'Make the install media of the server and offer it to its iDRAC?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)" }; Again = $true }
    $step.Ready = { param($c, $s) Set-InstallMediaPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-InstallMediaStep -Ctx $c }
    $step.Check = { param($c, $s) Test-InstallMediaStep -Ctx $c }
    return (New-FlowStep @step)
}

# Prepares the step before its head is shown: its question names the server. Returns why it is left out, or '': no
# sign-in to the iDRAC, or a session that cannot ask.
function Set-InstallMediaPlan {
    param($Ctx, $Step)
    $leftOut = Get-InstallStepLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this step are asked at the console of the server' }
    $Step.Ask = "Make the install media for $($Ctx.Idrac.Plan.name) and offer it to its iDRAC?"
    return ''
}

# What the person at the console is asked, in one place: @{ Plan; Port; Own; Secret }. The image is put into the
# plan. Throws when an answer is not given: nothing is built then.
function Read-InstallAnswers {
    param($Ctx)
    $plan = Get-InstallPlan -Ctx $Ctx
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
        Mac = $Install.Port.Mac; Alive = $Install.Media.Alive }
    $texts = @{ Answer = (Get-InstallAnswerText -Plan $plan -Password $Install.Secret); Pick = (Get-InstallPickText)
        Complete = (Get-InstallCompleteText); First = (Get-InstallFirstText -Plan $first) }
    $stage = Write-ChapterTwoInstallStage -Folder $Install.Folder -Texts $texts
    try { return (Build-ChapterTwoInstallImage -Iso "$($plan.Image)" -Stage $stage -Out $Install.Image -Label "AZL_$($plan.Tag)") }
    finally { if ([System.IO.Directory]::Exists($stage)) { [System.IO.Directory]::Delete($stage, $true) } }
}

# The work of the step: the answers, the server for the image, the image, and the virtual drive of the iDRAC. When
# anything fails, what was opened is closed again and what was built is deleted.
function Invoke-InstallMediaStep {
    param($Ctx)
    $install = Read-InstallAnswers -Ctx $Ctx
    $session = $Ctx.Idrac.Session
    Reset-ChapterTwoInstallLeft
    $install.Folder = Get-ChapterTwoInstallFolder -Tag "$($install.Plan.Tag)"
    $install.Image = Join-Path $install.Folder 'media.iso'
    $install.Media = Open-ChapterTwoMediaServer -File $install.Image -Address $install.Own -Allowed @("$($session.Address)", "$($install.Plan.Address)")
    $Ctx.Install = $install
    Write-Line 'INFO' "The install image of $($install.Plan.Name) is built from $(Split-Path -Leaf $install.Plan.Image): about three minutes."
    $install.Bytes = Write-InstallMedia -Install $install
    Write-Line 'INFO' "The iDRAC is given the image as its virtual drive: it reads it from $($install.Own), port $($install.Media.Port)."
    Dismount-ChapterTwoMedia -Session $session
    Mount-ChapterTwoMedia -Session $session -Url "$($install.Media.Url)"
}

# Reads the step back: the virtual drive of the iDRAC holds the image of this run.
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

# Closes what the install opened on this server, at the end of the entry, however it ended: the image is taken out
# of the virtual drive, the server for the image and its port are closed, and the image is deleted. An entry that
# opened nothing does nothing here.
function Close-ChapterTwoInstall {
    param($Ctx)
    if (-not $Ctx -or -not $Ctx.Install -or -not $Ctx.Install.Media) { return }
    $install = $Ctx.Install
    try { if ($Ctx.Idrac -and $Ctx.Idrac.Session) { Dismount-ChapterTwoMedia -Session $Ctx.Idrac.Session } } catch { $null = $_ }
    Close-ChapterTwoMediaServer -Media $install.Media
    try { Reset-ChapterTwoInstallFiles -Folder "$($install.Folder)" } catch { $null = $_ }
    $install.Media = $null
    $install.Secret = $null
    Write-Line 'INFO' 'The install image is deleted, and the port for it is closed again.'
}
