<#
.SYNOPSIS
    Сбор метрик состояния Windows-сервера / рабочей станции и генерация HTML-отчёта.
.DESCRIPTION
    Собирает загрузку CPU, использование RAM, свободное место на локальных дисках (с цветовыми
    алертами при нехватке места), список остановленных служб с типом запуска Automatic и
    критические/ошибочные события из журналов System и Application за последние 24 часа.
.EXAMPLE
    .\Get-SystemHealthReport.ps1 -OutputPath ".\health_report.html" -DiskWarnPercent 20 -DiskCritPercent 10
#>

[CmdletBinding()]
param(
    [string]$OutputPath = ".\system_health_report.html",
    [int]$DiskWarnPercent = 20,
    [int]$DiskCritPercent = 10,
    [int]$EventHoursBack = 24
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Write-Host "Сбор метрик состояния системы $env:COMPUTERNAME..." -ForegroundColor Cyan

# 1. Базовая информация об ОС и Uptime
$os  = Get-CimInstance -ClassName Win32_OperatingSystem
$cs  = Get-CimInstance -ClassName Win32_ComputerSystem
$cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1

$uptimeSpan = (Get-Date) - $os.LastBootUpTime
$uptimeText = "{0} дн. {1:D2}:{2:D2}:{3:D2}" -f $uptimeSpan.Days, $uptimeSpan.Hours, $uptimeSpan.Minutes, $uptimeSpan.Seconds

# 2. CPU & RAM
$cpuLoad = if ($null -ne $cpu.LoadPercentage) { [int]$cpu.LoadPercentage } else { 0 }
$totalRamGB = [Math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
$freeRamGB  = [Math]::Round($os.FreePhysicalMemory / 1MB, 2)
$usedRamGB  = [Math]::Round($totalRamGB - $freeRamGB, 2)
$ramUsedPct = if ($totalRamGB -gt 0) { [Math]::Round(($usedRamGB / $totalRamGB) * 100, 1) } else { 0 }

# 3. Локальные диски (DriveType = 3)
$disks = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
    $sizeGB = [Math]::Round($_.Size / 1GB, 2)
    $freeGB = [Math]::Round($_.FreeSpace / 1GB, 2)
    $freePct = if ($_.Size -gt 0) { [Math]::Round(($_.FreeSpace / $_.Size) * 100, 1) } else { 0 }
    $status = if ($freePct -le $DiskCritPercent) { "CRITICAL" }
              elseif ($freePct -le $DiskWarnPercent) { "WARNING" }
              else { "OK" }
    [PSCustomObject]@{
        DeviceID    = $_.DeviceID
        VolumeName  = $_.VolumeName
        SizeGB      = $sizeGB
        FreeGB      = $freeGB
        FreePercent = $freePct
        Status      = $status
    }
}

# 4. Упавшие автозапускаемые службы (Automatic, но не Running; без delayed-start шума)
$stoppedAutoServices = Get-CimInstance -ClassName Win32_Service -Filter "StartMode='Auto' AND State<>'Running'" |
    Select-Object Name, DisplayName, State, StartMode |
    Sort-Object DisplayName

# 5. Критические ошибки и Error в Event Log за последние N часов
$since = (Get-Date).AddHours(-$EventHoursBack)
$events = @()
foreach ($logName in @("System", "Application")) {
    try {
        $found = Get-WinEvent -FilterHashtable @{
            LogName   = $logName
            Level     = @(1, 2) # 1 = Critical, 2 = Error
            StartTime = $since
        } -MaxEvents 25 -ErrorAction SilentlyContinue

        if ($found) {
            foreach ($ev in $found) {
                $msgPreview = if ($ev.Message) {
                    ($ev.Message -replace '\r?\n', ' ').Substring(0, [Math]::Min(160, $ev.Message.Length))
                } else { "" }
                $events += [PSCustomObject]@{
                    TimeCreated  = $ev.TimeCreated.ToString("yyyy-MM-dd HH:mm:ss")
                    LogName      = $logName
                    Level        = $ev.LevelDisplayName
                    ProviderName = $ev.ProviderName
                    EventId      = $ev.Id
                    Message      = $msgPreview
                }
            }
        }
    }
    catch {
        # Если журнал пустой или нет прав чтения конкретного провайдера — продолжаем
    }
}
$events = $events | Sort-Object TimeCreated -Descending | Select-Object -First 30

# Построение HTML-фрагментов
function ConvertTo-HtmlEncoded {
    param([string]$Text)
    if ($null -eq $Text) { return "" }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

$diskRows = ($disks | ForEach-Object {
    $badgeClass = switch ($_.Status) {
        "CRITICAL" { "crit" }
        "WARNING"  { "warn" }
        default    { "ok" }
    }
    "<tr><td>$($_.DeviceID)</td><td>$(ConvertTo-HtmlEncoded $_.VolumeName)</td><td>$($_.SizeGB) GB</td><td>$($_.FreeGB) GB</td><td>$($_.FreePercent)%</td><td><span class='badge $badgeClass'>$($_.Status)</span></td></tr>"
}) -join "`n"

$svcRows = if ($stoppedAutoServices) {
    ($stoppedAutoServices | ForEach-Object {
        "<tr><td>$(ConvertTo-HtmlEncoded $_.Name)</td><td>$(ConvertTo-HtmlEncoded $_.DisplayName)</td><td><span class='badge warn'>$($_.State)</span></td></tr>"
    }) -join "`n"
} else {
    "<tr><td colspan='3'><span class='badge ok'>Все службы автозапуска работают штатно</span></td></tr>"
}

$eventRows = if ($events.Count -gt 0) {
    ($events | ForEach-Object {
        "<tr><td>$($_.TimeCreated)</td><td>$($_.LogName)</td><td><span class='badge crit'>$(ConvertTo-HtmlEncoded $_.Level)</span></td><td>$($_.EventId)</td><td>$(ConvertTo-HtmlEncoded $_.ProviderName)</td><td>$(ConvertTo-HtmlEncoded $_.Message)</td></tr>"
    }) -join "`n"
} else {
    "<tr><td colspan='6'><span class='badge ok'>Критических ошибок за последние $EventHoursBack ч. не обнаружено</span></td></tr>"
}

$generatedAt = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

$html = @"
<!DOCTYPE html>
<html lang="ru">
<head>
  <meta charset="UTF-8" />
  <title>System Health Report - $env:COMPUTERNAME</title>
  <style>
    body { font-family: 'Segoe UI', Tahoma, sans-serif; background: #0f172a; color: #e2e8f0; margin: 0; padding: 24px; }
    .container { max-width: 1100px; margin: 0 auto; }
    h1, h2 { color: #f8fafc; margin-bottom: 10px; }
    .meta { color: #94a3b8; font-size: 0.9rem; margin-bottom: 24px; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 16px; margin-bottom: 28px; }
    .card { background: #1e293b; border: 1px solid #334155; border-radius: 10px; padding: 16px; }
    .card .label { color: #94a3b8; font-size: 0.85rem; }
    .card .value { font-size: 1.6rem; font-weight: 700; margin-top: 6px; color: #38bdf8; }
    table { width: 100%; border-collapse: collapse; background: #1e293b; border-radius: 8px; overflow: hidden; margin-bottom: 28px; }
    th, td { padding: 10px 12px; border-bottom: 1px solid #334155; text-align: left; font-size: 0.9rem; }
    th { background: #0b1220; color: #cbd5e1; }
    .badge { padding: 3px 8px; border-radius: 999px; font-weight: 600; font-size: 0.78rem; display: inline-block; }
    .ok   { background: #14532d; color: #86efac; }
    .warn { background: #78350f; color: #fde68a; }
    .crit { background: #7f1d1d; color: #fca5a5; }
  </style>
</head>
<body>
  <div class="container">
    <h1>Отчёт о состоянии системы: $(ConvertTo-HtmlEncoded $cs.Name)</h1>
    <div class="meta">ОС: $(ConvertTo-HtmlEncoded $os.Caption) ($($os.Version)) | Сформировано: $generatedAt</div>

    <div class="grid">
      <div class="card"><div class="label">Загрузка CPU</div><div class="value">$cpuLoad%</div></div>
      <div class="card"><div class="label">Использование RAM</div><div class="value">$ramUsedPct% ($usedRamGB / $totalRamGB GB)</div></div>
      <div class="card"><div class="label">Время работы (Uptime)</div><div class="value" style="font-size:1.2rem;">$uptimeText</div></div>
      <div class="card"><div class="label">Ошибки Event Log (${EventHoursBack}ч)</div><div class="value">$($events.Count)</div></div>
    </div>

    <h2>Локальные диски</h2>
    <table>
      <thead><tr><th>Диск</th><th>Метка</th><th>Всего</th><th>Свободно</th><th>Свободно %</th><th>Статус</th></tr></thead>
      <tbody>$diskRows</tbody>
    </table>

    <h2>Остановленные службы с автозапуском</h2>
    <table>
      <thead><tr><th>Имя службы</th><th>Отображаемое имя</th><th>Состояние</th></tr></thead>
      <tbody>$svcRows</tbody>
    </table>

    <h2>Критические ошибки Event Log (последние $EventHoursBack ч.)</h2>
    <table>
      <thead><tr><th>Время</th><th>Журнал</th><th>Уровень</th><th>Event ID</th><th>Источник</th><th>Сообщение</th></tr></thead>
      <tbody>$eventRows</tbody>
    </table>
  </div>
</body>
</html>
"@

Set-Content -Path $OutputPath -Value $html -Encoding UTF8
Write-Host "HTML-отчёт успешно сохранён: $((Resolve-Path $OutputPath).Path)" -ForegroundColor Green
