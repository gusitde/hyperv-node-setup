# How the wizard writes numbers, sizes and times, in one place.

# A number with thousands separators and a point, whatever the language of the server: the tables
# of the wizard, the report and the report page all write their figures the same way. A half is
# rounded up, and that is said here in so many words: left to the formatter, Windows PowerShell 5.1
# rounds 64.5 to 65 and PowerShell 7 to 64. A figure that rounds to zero from below is written 0
# (PowerShell 7 would write -0, Windows PowerShell 5.1 writes 0).
function Format-Number {
    param($Value, [int]$Decimals = 0)
    $rounded = [math]::Round([double]$Value, $Decimals, [System.MidpointRounding]::AwayFromZero)
    if ($rounded -eq 0) { $rounded = [double]0 }
    return $rounded.ToString("N$Decimals", [System.Globalization.CultureInfo]::InvariantCulture)
}

# A length of time that a person plans with: whole minutes, rounded up, below 90 of them; then hours and minutes; from two days on
# days and hours.
function Format-LongTime {
    param([double]$Seconds)
    $minutes = [int64][math]::Ceiling([math]::Max([double]0, $Seconds) / 60)
    if ($minutes -le 1) { return 'less than a minute' }
    if ($minutes -lt 90) { return "$minutes min" }
    $hours = [int64][math]::Floor($minutes / 60)
    if ($hours -lt 48) { return ('{0} h {1:00} min' -f $hours, ($minutes % 60)) }
    return ('{0} days {1} h' -f [math]::Floor($hours / 24), ($hours % 24))
}

# The date and time of now as the wizard writes it into its files and file names. By default the local
# time with this server's offset from UTC, so that a time that is shown says its zone: 2026-12-08 09:41
# UTC+01:00. A form given in -Format (file names, seconds) is used as it is. It reads the same on every
# server: the calendar and the separators of the server's language are not used (a Thai server would
# write the year 2569, a Finnish one 09.41).
function Get-TimeStamp {
    param([string]$Format = 'yyyy-MM-dd HH:mm \U\T\Czzz')
    return (Get-Date).ToString($Format, [System.Globalization.CultureInfo]::InvariantCulture)
}

# The date and time of now in UTC, as the notes next to the script keep it: 2026-12-08 08:41 UTC. The same on every server.
function Get-UtcStamp {
    return "$([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)) UTC"
}

# The size of a disk or a volume in the lists of step 1, from bytes, the way the makers of disks
# count (1 TB = 10^12 bytes): a "7 TB" disk reads 7.00 TB here.
function Format-Size {
    param([double]$Bytes)
    if ($Bytes -ge 1e12) { return ((Format-Number ($Bytes / 1e12) 2) + ' TB') }
    return ((Format-Number ($Bytes / 1e9)) + ' GB')
}

# The sizes of the scan and the report, from GB as Windows and Hyper-V show them (1 GB = 1024 MB,
# 1 TB = 1024 GB).
function Format-GB {
    param($GB)
    if ($null -eq $GB) { return '?' }
    if ([double]$GB -ge 1024) { return ((Format-Number ([double]$GB / 1024) 2) + ' TB') }
    return ((Format-Number $GB) + ' GB')
}
