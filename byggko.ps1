# Byggkön för flygfoton och terrängskuggning (2026-12-20).
# Hämtar kartbyggen som administratören köat i Kontrollpanel-appen (mendys.se), kör bygg_kommun.sh i WSL
# och rapporterar steg + loggslut tillbaka varje minut. Ett bygge i taget.
#
# Körs som inloggad användare (WSL kräver det) – startas vid inloggning av schemalagda aktiviteten
# "Mendys byggkö" (installera med byggko-installera.ps1). Datorn får inte gå i viloläge under bygget.
#
#   pwsh -File byggko.ps1                 # vanlig drift mot webben på 127.0.0.1:5080
#   pwsh -File byggko.ps1 -Web http://localhost:5091 -KeyFile <testdata>\byggko.key -DryRun   # test
#
# -DryRun kör inget kartbygge: en kort låtsaskörning i WSL i stället (för att prova kedjan).
param(
    [string]$Web = "http://127.0.0.1:5080",
    [string]$KeyFile = "C:\WinWebb\appdata\bygdeinventering-web\byggko.key",
    [string]$LogDir = "F:\SPARA\Kartprogram\byggko",
    [int]$MinFreeGb = 150,
    [int]$PollSeconds = 30,
    [switch]$DryRun
)
$ErrorActionPreference = "Stop"
# wsl.exe skriver UTF-8 – annars blir å/ä/ö i kommunnamnen fel (konsolens teckentabell är 850).
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$LM = "/mnt/c/Users/goran/source/repos/lantmateri"

$mutex = [System.Threading.Mutex]::new($false, "Local\MendysByggko")
if (-not $mutex.WaitOne(0)) { Write-Host "Byggkön körs redan."; exit 0 }

New-Item -ItemType Directory -Force $LogDir | Out-Null
$MainLog = Join-Path $LogDir "byggko.log"

function Write-Log([string]$text) {
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $text"
    Write-Host $line
    Add-Content -Path $MainLog -Value $line -Encoding utf8
}

function Get-Key {
    if (-not (Test-Path $KeyFile)) { throw "Nyckelfilen saknas: $KeyFile (skapas när webben startar)." }
    (Get-Content $KeyFile -Raw).Trim()
}

function Invoke-Queue([string]$path, $body) {
    $json = $body | ConvertTo-Json -Compress -Depth 3
    Invoke-RestMethod -Uri "$Web/api/buildworker$path" -Method Post -ContentType "application/json; charset=utf-8" `
        -Headers @{ "X-Worker-Key" = (Get-Key) } -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec 30
}

function Invoke-Wsl([string]$bash) {
    $out = & wsl.exe -e bash -c $bash 2>&1
    [pscustomobject]@{ Code = $LASTEXITCODE; Text = (($out | ForEach-Object { "$_" }) -join "`n").Trim() }
}

function ConvertTo-WslPath([string]$p) {
    $full = [IO.Path]::GetFullPath($p)
    "/mnt/" + $full.Substring(0, 1).ToLower() + ($full.Substring(2) -replace '\\', '/')
}

function Get-LogTail([string]$file, [int]$lines = 80) {
    if (-not (Test-Path $file)) { return "" }
    ((Get-Content $file -Tail $lines -Encoding utf8) -join "`n")
}

function Get-Step([string]$file) {
    if (-not (Test-Path $file)) { return "Startar" }
    $m = Select-String -Path $file -Pattern "=== STEG: (.*)$" -Encoding utf8 | Select-Object -Last 1
    if ($m) { $m.Matches[0].Groups[1].Value.Trim() } else { "Startar" }
}

function Get-LastLine([string]$file) {
    if (-not (Test-Path $file)) { return $null }
    $l = Get-Content $file -Tail 5 -Encoding utf8 | Where-Object { $_.Trim() } | Select-Object -Last 1
    if ($l -and $l.Length -gt 400) { $l = $l.Substring(0, 400) }
    $l
}

function Test-Running([string]$tag) {
    # Bygget går i WSL; körningen känns igen på taggen i kommandoraden (överlever att byggkön startas om).
    (Invoke-Wsl "pgrep -f -- '$tag' > /dev/null && echo ja || echo nej").Text -eq "ja"
}

function Get-TreeBash([string]$tag) {
    # Sätter $P till hela processträdet under jobbets skript (bygg_kommun.sh, python, gdal, curl …) – inget annat.
    'tree(){ for c in $(pgrep -P $1); do tree $c; done; echo $1; }; ' +
    "P=`$(for p in `$(pgrep -f -- '$tag'); do tree `$p; done); "
}

function Stop-Build([string]$tag, [string]$kid) {
    $bash = (Get-TreeBash $tag) +
            '[ -n "$P" ] && kill -STOP $P 2>/dev/null; [ -n "$P" ] && kill -TERM $P 2>/dev/null; kill -CONT $P 2>/dev/null; sleep 5; [ -n "$P" ] && kill -9 $P 2>/dev/null; true'
    Invoke-Wsl $bash | Out-Null
}

# Pausa direkt = frys processträdet (SIGSTOP); Fortsätt = SIGCONT. Avbrutna nedladdningar görs om av byggskripten.
# Nya processer som startar mellan pgrep och kill fångas nästa varv (Suspend körs två gånger med kort paus).
function Suspend-Build([string]$tag) {
    Invoke-Wsl ((Get-TreeBash $tag) + '[ -n "$P" ] && kill -STOP $P 2>/dev/null; true') | Out-Null
    Start-Sleep 2
    Invoke-Wsl ((Get-TreeBash $tag) + '[ -n "$P" ] && kill -STOP $P 2>/dev/null; true') | Out-Null
}

function Resume-Build([string]$tag) {
    Invoke-Wsl ((Get-TreeBash $tag) + '[ -n "$P" ] && kill -CONT $P 2>/dev/null; true') | Out-Null
}

function Test-Paused([string]$tag) {
    # Frysta processer har status T i ps. (ps varnar på stderr om terminalbredden i wsl.exe – den kastas.)
    (Invoke-Wsl ((Get-TreeBash $tag) + '[ -n "$P" ] && ps -o stat= -p $(echo $P | tr " " ",") 2>/dev/null | grep -q "^ *T" && echo ja || echo nej')).Text -match '(^|\n)ja$'
}

function Send-Report($job, [string]$status, [string]$message, [string]$file, [bool]$paused = $false) {
    # Svaret { cancel, pause } – $null om webben inte gick att nå.
    try {
        Invoke-Queue "/$($job.id)/report" @{ status = $status; step = (Get-Step $file); message = $message; log = (Get-LogTail $file); paused = $paused }
    } catch {
        Write-Log "Kunde inte rapportera till webben: $($_.Exception.Message)"
        $null
    }
}

function Invoke-Job($job) {
    $kommun = $job.kommun
    Write-Log "Jobb $($job.id): $kommun$(if ($job.resume) { ' (fortsätter)' })"
    $file = Join-Path $LogDir "jobb-$($job.id).log"
    $exitFile = Join-Path $LogDir "jobb-$($job.id).exit"

    # Kommunen ur kundens fritext → id. Skickas som base64 så att å/ä/ö och citattecken inte ställer till det.
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($kommun))
    $slaa = Invoke-Wsl "cd $LM && python3 -I kommun_slaa.py `"`$(echo $b64 | base64 -d)`""
    if ($slaa.Code -ne 0) {
        Add-Content $file $slaa.Text -Encoding utf8
        Send-Report $job "failed" $slaa.Text $file | Out-Null
        Write-Log "Jobb $($job.id): $($slaa.Text)"
        return
    }
    $kid, $osm, $kn, $namn = $slaa.Text.Split("|")
    # Jobbet körs som ett eget litet skript – dess sökväg är taggen som pgrep/pkill känner igen.
    $script = Join-Path $LogDir "jobb-$($job.id).sh"
    # [b] gör att mönstret inte träffar sitt eget bash -c-skal (där står ju mönstret i kommandoraden).
    $tag = "[b]yggko/jobb-$($job.id)[.]sh"

    $running = Test-Running $tag
    if (-not $running) {
        if (Test-Path $exitFile) { Remove-Item $exitFile -Force }
        $free = [math]::Floor((Get-PSDrive E).Free / 1GB)
        if ($free -lt $MinFreeGb) {
            $msg = "För lite plats på kartdisken E: – $free GB ledigt, bygget kräver minst $MinFreeGb GB."
            Add-Content $file $msg -Encoding utf8
            Send-Report $job "failed" $msg $file | Out-Null
            Write-Log "Jobb $($job.id): $msg"
            return
        }
        $build = if ($DryRun) {
            "for s in 'Mjuk terrängskuggning' 'Flygfoton (test)'; do echo `"[`$(date +%H:%M:%S)] === STEG: `$s`"; sleep 20; done; echo 'Testkörning klar'"
        } else { "bash $LM/bygg_kommun.sh $kid" }
        $text = @(
            "#!/bin/bash"
            "# Byggkön, jobb $($job.id): $namn ($kid) – skapad $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
            "LOG='$(ConvertTo-WslPath $file)'"
            "echo `"[`$(date +%H:%M:%S)] Startar $namn ($kid) – jobb $($job.id)`" >> `"`$LOG`""
            "( $build ) >> `"`$LOG`" 2>&1"
            "echo `$? > '$(ConvertTo-WslPath $exitFile)'"
        ) -join "`n"
        [IO.File]::WriteAllText($script, $text + "`n", [Text.UTF8Encoding]::new($false))
        Start-Process -FilePath "wsl.exe" -ArgumentList @("-e", "bash", (ConvertTo-WslPath $script)) -WindowStyle Hidden | Out-Null
        Write-Log "Jobb $($job.id): bygget av $namn startat"
        Start-Sleep 10
    } else {
        Write-Log "Jobb $($job.id): bygget av $namn pågår redan – följer det"
    }

    $paused = $running -and (Test-Paused $tag)
    if ($paused) { Write-Log "Jobb $($job.id): bygget är pausat" }
    while ($true) {
        if (Test-Path $exitFile) { break }
        if (-not (Test-Running $tag)) {
            Start-Sleep 5
            if (Test-Path $exitFile) { break }
            $msg = "Bygget stannade utan slutkod (WSL avslutades eller datorn startades om?) – köa det igen för att fortsätta."
            Send-Report $job "failed" $msg $file | Out-Null
            Write-Log "Jobb $($job.id): $msg"
            return
        }
        $r = Send-Report $job "running" $(if ($paused) { "Pausat." } else { Get-LastLine $file }) $file $paused
        if ($r -and $r.cancel) {
            Write-Log "Jobb $($job.id): avbryts på begäran"
            Stop-Build $tag $kid
            Add-Content $file "[$(Get-Date -Format HH:mm:ss)] Avbrutet från Kontrollpanel." -Encoding utf8
            Send-Report $job "cancelled" "Avbrutet. Det som redan var publicerat ligger kvar." $file | Out-Null
            return
        }
        if ($r -and [bool]$r.pause -and -not $paused) {
            Suspend-Build $tag
            $paused = $true
            Add-Content $file "[$(Get-Date -Format HH:mm:ss)] Pausat från Kontrollpanel." -Encoding utf8
            Write-Log "Jobb $($job.id): pausat"
            Send-Report $job "running" "Pausat." $file $true | Out-Null
        } elseif ($r -and -not [bool]$r.pause -and $paused) {
            Resume-Build $tag
            $paused = $false
            Add-Content $file "[$(Get-Date -Format HH:mm:ss)] Fortsätter (från Kontrollpanel)." -Encoding utf8
            Write-Log "Jobb $($job.id): fortsätter"
            Send-Report $job "running" "Fortsätter." $file $false | Out-Null
        }
        Start-Sleep $PollSeconds
    }
    $code = (Get-Content $exitFile -Raw).Trim()
    if ($code -eq "0") {
        Send-Report $job "done" "$namn är byggd och publicerad." $file | Out-Null
        Write-Log "Jobb $($job.id): $namn KLART"
    } else {
        Send-Report $job "failed" "Bygget av $namn slutade med fel (kod $code) – se loggen." $file | Out-Null
        Write-Log "Jobb $($job.id): $namn slutade med kod $code"
    }
}

Write-Log "Byggkön startad ($Web)$(if ($DryRun) { ' – TESTLÄGE' })"
while ($true) {
    try {
        $job = Invoke-Queue "/next" @{ host = $env:COMPUTERNAME }
        if ($null -ne $job.id) { Invoke-Job $job; continue }
        $qp = [bool]$job.queuePaused
        if ($qp -ne [bool]$script:lastQueuePaused) { Write-Log $(if ($qp) { "Kön är pausad" } else { "Kön är igång" }) }
        $script:lastQueuePaused = $qp
    } catch {
        Write-Log "Fel: $($_.Exception.Message)"
    }
    Start-Sleep $PollSeconds
}
