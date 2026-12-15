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
  Stop-ScheduledTask -TaskName "vDeskEstacao" -ErrorAction SilentlyContinue
} catch {}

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
  Remove-ItemProperty -Path "HKLM:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "vDeskEstacao" -ErrorAction SilentlyContinue
  Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "AcessaLe*" -ErrorAction SilentlyContinue
} catch {}

try {
  $PolPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
  if (-not (Test-Path $PolPath)) { New-Item -Path $PolPath -Force | Out-Null }
  Set-ItemProperty -Path $PolPath -Name "SoftwareSASGeneration" -Value 3 -Type DWord -Force
} catch {}

$TaskName = "vDeskEstacao"
$NodeExe = (Get-Command node.exe -ErrorAction SilentlyContinue).Source
if (-not $NodeExe) { $NodeExe = "C:\Program Files\nodejs\node.exe" }
$Action = New-ScheduledTaskAction -Execute $NodeExe -Argument "`"$InstallDir\vdesk-agent.cjs`"" -WorkingDirectory $InstallDir
$Trigger = New-ScheduledTaskTrigger -AtStartup
$Principal = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -Hidden

Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Principal $Principal -Settings $Settings -Force | Out-Null
Start-ScheduledTask -TaskName $TaskName

Write-Host "vDesk Estação instalado silenciosamente como SYSTEM em $InstallDir."
