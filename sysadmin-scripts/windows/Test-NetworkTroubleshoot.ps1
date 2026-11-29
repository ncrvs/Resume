<#
.SYNOPSIS
    Автоматическая диагностика сетевого подключения Windows (L2/L3/DNS/DHCP/TCP).
.DESCRIPTION
    Последовательно проверяет активные сетевые адаптеры, статус DHCP, IP-адреса,
    доступность шлюза по умолчанию (Ping), разрешение DNS-имён и доступность целевых TCP-портов.
.EXAMPLE
    .\Test-NetworkTroubleshoot.ps1 -DnsTestHost "ya.ru" -TcpTargets @("8.8.8.8:53","ya.ru:443")
#>

[CmdletBinding()]
param(
    [string]$DnsTestHost = "google.com",
    [string]$PingExternalHost = "8.8.8.8",
    [string[]]$TcpTargets = @("8.8.8.8:53", "1.1.1.1:443", "google.com:443")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Continue"

$summary = New-Object System.Collections.Generic.List[object]

function Add-CheckResult {
    param([string]$Check, [string]$Status, [string]$Details)
    $summary.Add([PSCustomObject]@{
        Check   = $Check
        Status  = $Status
        Details = $Details
    })
}

Write-Host "=== Сетевая диагностика узла $env:COMPUTERNAME ===" -ForegroundColor Cyan

# 1. Активные сетевые адаптеры
$adapters = Get-NetAdapter | Where-Object { $_.Status -eq "Up" }
if (-not $adapters) {
    Add-CheckResult "Network Adapters" "FAIL" "Нет активных сетевых адаптеров со статусом Up"
}
else {
    foreach ($a in $adapters) {
        Add-CheckResult "Adapter: $($a.Name)" "OK" "LinkSpeed=$($a.LinkSpeed), MAC=$($a.MacAddress)"
    }
}

# 2. IP-конфигурация, DHCP и шлюз по умолчанию
$ipConfigs = Get-NetIPConfiguration | Where-Object { $null -ne $_.IPv4DefaultGateway }
$gateways  = @()
foreach ($cfg in $ipConfigs) {
    $ipv4 = ($cfg.IPv4Address | Select-Object -First 1).IPAddress
    $gw   = ($cfg.IPv4DefaultGateway | Select-Object -First 1).NextHop
    $dns  = ($cfg.DNSServer.ServerAddresses | Where-Object { $_ -notmatch ':' }) -join ", "
    $dhcp = (Get-NetIPInterface -InterfaceIndex $cfg.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).Dhcp

    if ($gw) { $gateways += $gw }
    Add-CheckResult "IPv4 ($($cfg.InterfaceAlias))" "OK" "IP=$ipv4, GW=$gw, DHCP=$dhcp, DNS=[$dns]"
}

if ($gateways.Count -eq 0) {
    Add-CheckResult "Default Gateway" "FAIL" "Шлюз по умолчанию не назначен"
}

# 3. Ping шлюза по умолчанию
foreach ($gw in ($gateways | Select-Object -Unique)) {
    $gwPing = Test-Connection -ComputerName $gw -Count 2 -Quiet -ErrorAction SilentlyContinue
    if ($gwPing) {
        Add-CheckResult "Ping Gateway ($gw)" "OK" "Шлюз доступен по ICMP"
    }
    else {
        Add-CheckResult "Ping Gateway ($gw)" "FAIL" "Шлюз не отвечает на ICMP (проверьте кабель/VLAN/firewall)"
    }
}

# 4. Ping внешнего узла (проверка маршрутизации и NAT)
$extPing = Test-Connection -ComputerName $PingExternalHost -Count 2 -Quiet -ErrorAction SilentlyContinue
Add-CheckResult "Ping External ($PingExternalHost)" $(if ($extPing) { "OK" } else { "FAIL" }) $(if ($extPing) { "Внешняя маршрутизация работает" } else { "Нет ICMP-доступа во внешнюю сеть" })

# 5. Проверка разрешения DNS
try {
    $dnsResult = Resolve-DnsName -Name $DnsTestHost -Type A -ErrorAction Stop | Where-Object { $_.QueryType -eq "A" }
    $ips = ($dnsResult.IPAddress) -join ", "
    Add-CheckResult "DNS Resolve ($DnsTestHost)" "OK" "Разрешено в: $ips"
}
catch {
    Add-CheckResult "DNS Resolve ($DnsTestHost)" "FAIL" "Ошибка DNS: $($_.Exception.Message)"
}

# 6. Проверка TCP-портов
foreach ($target in $TcpTargets) {
    $parts = $target -split ":"
    if ($parts.Count -ne 2) { continue }
    $hostName = $parts[0]
    $portNum  = [int]$parts[1]

    $tcp = Test-NetConnection -ComputerName $hostName -Port $portNum -WarningAction SilentlyContinue
    if ($tcp.TcpTestSucceeded) {
        Add-CheckResult "TCP $hostName`:$portNum" "OK" "Порт открыт (RemoteIP=$($tcp.RemoteAddress))"
    }
    else {
        Add-CheckResult "TCP $hostName`:$portNum" "FAIL" "Не удалось установить TCP-соединение"
    }
}

Write-Host "`n--- Сводка сетевой диагностики ---" -ForegroundColor Green
$summary | Format-Table -AutoSize

$failedCount = ($summary | Where-Object { $_.Status -eq "FAIL" }).Count
if ($failedCount -gt 0) {
    Write-Host "Обнаружено проблем: $failedCount" -ForegroundColor Red
    exit 1
}
Write-Host "Все сетевые проверки пройдены успешно." -ForegroundColor Green
