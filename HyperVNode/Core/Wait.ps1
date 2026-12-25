# Waiting for something to finish: it is read again, at a pause, until it is as wanted or the time
# is over. How long, and how long the pause is, come from the settings; nothing is fixed here.

# Reads with $Read until $Done says that the value is as wanted, for at most $Seconds, with
# $PollSeconds between two readings (one second at least). Returns the last value read, as a list.
# The two script blocks are run here: they may use the variables of the function that calls this
# one, but not the names Read, Done, Seconds, PollSeconds, last, watch and problem. $Patient: a reading that
# fails is no answer, and the next one is made: a server can be silent for a moment in a wait of hours. Only
# when the last one failed too, after the whole time, its error goes to the caller.
function Wait-ForValue {
    param([scriptblock]$Read, [scriptblock]$Done, [int]$Seconds, [int]$PollSeconds, [switch]$Patient)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $last = @()
    while ($true) {
        $problem = $null
        try { $last = @(& $Read) } catch { if (-not $Patient) { throw }; $problem = $_ }
        if (-not $problem -and (& $Done $last)) { return $last }
        if ($watch.Elapsed.TotalSeconds -ge $Seconds) { if ($problem) { throw $problem }; return $last }
        Start-Sleep -Seconds ([math]::Max(1, $PollSeconds))
    }
}
