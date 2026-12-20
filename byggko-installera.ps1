# Installerar byggkön som schemalagd aktivitet "Mendys byggkö": startar byggko.ps1 dolt när goran loggar in,
# startas om om den kraschar, ingen tidsgräns. Kör en gång:  pwsh -File byggko-installera.ps1
# Ta bort:  Unregister-ScheduledTask -TaskName "Mendys byggkö" -Confirm:$false
$script = Join-Path $PSScriptRoot "byggko.ps1"
$pwsh = (Get-Command pwsh).Source
$action = New-ScheduledTaskAction -Execute $pwsh -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$script`"" -WorkingDirectory $PSScriptRoot
$trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 5) `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -StartWhenAvailable
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName "Mendys byggkö" -Action $action -Trigger $trigger -Settings $settings -Principal $principal `
    -Description "Hämtar kartbyggen (flygfoton + terrängskuggning) som köats i Kontrollpanel-appen och kör dem i WSL." -Force | Out-Null
Start-ScheduledTask -TaskName "Mendys byggkö"
Write-Host "Byggkön är installerad och startad. Logg: F:\SPARA\Kartprogram\byggko\byggko.log"
