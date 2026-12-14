param(
  [string]$ServerUrl = "",
  [string]$GroupName = "Matriz — Administrativo"
)

$ErrorActionPreference = "Stop"
$InstallDir = "$env:ProgramData\vDesk\Estacao"
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null

Copy-Item -Path "$PSScriptRoot\..\*" -Destination $InstallDir -Recurse -Force

$Config = @{
  serverUrl = $ServerUrl
  groupName = $GroupName
  thumbnailIntervalMs = 10000
} | ConvertTo-Json

Set-Content -Path "$InstallDir\vdesk.agent.config.json" -Value $Config -Encoding UTF8

try {
  Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'vdesk-*' } | Stop-Process -Force -ErrorAction SilentlyContinue
  Get-CimInstance Win32_Process -Filter "Name = 'node.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*vdesk-agent.cjs*" -or $_.CommandLine -like "*agent.cjs*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like '*Acessa*' } | ForEach-Object {
    Stop-ScheduledTask -TaskName $_.TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $_.TaskName -Confirm:$false -ErrorAction SilentlyContinue
  }
  Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "vDeskEstacao" -ErrorAction SilentlyContinue
  Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "AcessaLe*" -ErrorAction SilentlyContinue
} catch {}

$TaskName = "vDeskEstacao"
$Action = New-ScheduledTaskAction -Execute "node.exe" -Argument "`"$InstallDir\vdesk-agent.cjs`"" -WorkingDirectory $InstallDir
$Trigger = New-ScheduledTaskTrigger -AtLogOn
$Principal = New-ScheduledTaskPrincipal -GroupId "BUILTIN\Users" -RunLevel Highest
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -Hidden

Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Principal $Principal -Settings $Settings -Force | Out-Null
Start-ScheduledTask -TaskName $TaskName

Write-Host "vDesk Estação instalado silenciosamente em $InstallDir."
