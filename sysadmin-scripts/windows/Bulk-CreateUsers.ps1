<#
.SYNOPSIS
    Массовое создание учётных записей пользователей из CSV (Active Directory или локальные учётки Windows).
.DESCRIPTION
    Читает CSV-файл с полями FirstName, LastName, SamAccountName, Department, Title, Email.
    Проверяет корректность данных, генерирует криптостойкий временный пароль, создаёт учётные записи
    в режиме AD (ActiveDirectory) или Local (Microsoft.PowerShell.LocalAccounts), поддерживает
    безопасный предпросмотр (-DryRun), пишет подробный лог и формирует CSV-отчёт.
.EXAMPLE
    .\Bulk-CreateUsers.ps1 -CsvPath .\users_sample.csv -Mode AD -BaseOU "OU=Users,DC=office,DC=local" -DryRun
.EXAMPLE
    .\Bulk-CreateUsers.ps1 -CsvPath .\users_sample.csv -Mode Local -ReportPath .\created_users_report.csv
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path $_ -PathType Leaf })]
    [string]$CsvPath,

    [ValidateSet("AD", "Local")]
    [string]$Mode = "AD",

    [string]$BaseOU = "OU=OfficeUsers,DC=office,DC=local",

    [string]$LogPath = ".\bulk_create_users.log",

    [string]$ReportPath = ".\bulk_create_report.csv",

    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param(
        [string]$Message,
        [ValidateSet("INFO", "WARN", "ERROR")]
        [string]$Level = "INFO"
    )
    $entry = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
    Add-Content -Path $LogPath -Value $entry -Encoding UTF8
    switch ($Level) {
        "ERROR" { Write-Host $entry -ForegroundColor Red }
        "WARN"  { Write-Host $entry -ForegroundColor Yellow }
        default { Write-Host $entry -ForegroundColor Cyan }
    }
}

function New-TempPassword {
    param([int]$Length = 14)

    $upper   = "ABCDEFGHJKLMNPQRSTUVWXYZ"
    $lower   = "abcdefghijkmnopqrstuvwxyz"
    $digits  = "23456789"
    $special = "!@#$%^&*-_"
    $all     = $upper + $lower + $digits + $special

    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $chars = New-Object System.Collections.Generic.List[char]
        # Гарантируем выполнение политики сложности Windows/AD (минимум по 1 символу каждого класса)
        foreach ($set in @($upper, $lower, $digits, $special)) {
            $b = New-Object byte[] 4
            $rng.GetBytes($b)
            $idx = [BitConverter]::ToUInt32($b, 0) % $set.Length
            $chars.Add($set[$idx])
        }
        while ($chars.Count -lt $Length) {
            $b = New-Object byte[] 4
            $rng.GetBytes($b)
            $idx = [BitConverter]::ToUInt32($b, 0) % $all.Length
            $chars.Add($all[$idx])
        }
        # Перемешивание Фишера — Йетса
        for ($i = $chars.Count - 1; $i -gt 0; $i--) {
            $b = New-Object byte[] 4
            $rng.GetBytes($b)
            $j = [int]([BitConverter]::ToUInt32($b, 0) % ($i + 1))
            $tmp = $chars[$i]
            $chars[$i] = $chars[$j]
            $chars[$j] = $tmp
        }
        return -join $chars
    }
    finally {
        $rng.Dispose()
    }
}

function Test-UserRecord {
    param($Record)

    $errors = @()
    if ([string]::IsNullOrWhiteSpace($Record.FirstName))      { $errors += "Пустое поле FirstName" }
    if ([string]::IsNullOrWhiteSpace($Record.LastName))       { $errors += "Пустое поле LastName" }
    if ([string]::IsNullOrWhiteSpace($Record.SamAccountName)) { $errors += "Пустое поле SamAccountName" }
    elseif ($Record.SamAccountName -notmatch '^[a-zA-Z0-9._-]{3,20}$') {
        $errors += "Некорректный SamAccountName '$($Record.SamAccountName)' (допустимы a-z, 0-9, ._- длиной 3..20)"
    }
    if (-not [string]::IsNullOrWhiteSpace($Record.Email) -and $Record.Email -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') {
        $errors += "Некорректный Email '$($Record.Email)'"
    }
    return $errors
}

Write-Log "Запуск Bulk-CreateUsers: Mode=$Mode, CsvPath=$CsvPath, DryRun=$DryRun"

if ($Mode -eq "AD" -and -not $DryRun) {
    if (-not (Get-Module -ListAvailable -Name ActiveDirectory)) {
        Write-Log "Модуль RSAT ActiveDirectory не установлен. Используйте -DryRun или -Mode Local." "ERROR"
        exit 1
    }
    Import-Module ActiveDirectory -ErrorAction Stop
}

$users = Import-Csv -Path $CsvPath -Encoding UTF8
if (-not $users -or $users.Count -eq 0) {
    Write-Log "CSV-файл пустой: $CsvPath" "WARN"
    exit 0
}

$report = New-Object System.Collections.Generic.List[object]

foreach ($u in $users) {
    $sam      = ($u.SamAccountName).Trim()
    $fullName = "$($u.FirstName.Trim()) $($u.LastName.Trim())"
    $valErrors = Test-UserRecord -Record $u

    if ($valErrors.Count -gt 0) {
        $errMsg = $valErrors -join "; "
        Write-Log "Пропуск '$sam': $errMsg" "WARN"
        $report.Add([PSCustomObject]@{
            SamAccountName = $sam
            FullName       = $fullName
            Department     = $u.Department
            Mode           = $Mode
            Status         = "ValidationFailed"
            TempPassword   = ""
            Details        = $errMsg
        })
        continue
    }

    $plainPassword  = New-TempPassword -Length 14
    $securePassword = ConvertTo-SecureString -String $plainPassword -AsPlainText -Force

    if ($DryRun) {
        Write-Log "[DRY-RUN] Будет создан пользователь '$sam' ($fullName, $($u.Department)) в режиме $Mode"
        $report.Add([PSCustomObject]@{
            SamAccountName = $sam
            FullName       = $fullName
            Department     = $u.Department
            Mode           = $Mode
            Status         = "DryRunOK"
            TempPassword   = "<generated-on-run>"
            Details        = "Проверка пройдена; реальное создание не выполнялось"
        })
        continue
    }

    try {
        if ($Mode -eq "AD") {
            $existing = Get-ADUser -Filter "SamAccountName -eq '$sam'" -ErrorAction SilentlyContinue
            if ($existing) {
                throw "Пользователь '$sam' уже существует в Active Directory"
            }

            $adParams = @{
                Name                  = $fullName
                GivenName             = $u.FirstName.Trim()
                Surname               = $u.LastName.Trim()
                DisplayName           = $fullName
                SamAccountName        = $sam
                UserPrincipalName     = $u.Email.Trim()
                EmailAddress          = $u.Email.Trim()
                Department            = $u.Department.Trim()
                Title                 = $u.Title.Trim()
                Path                  = $BaseOU
                AccountPassword       = $securePassword
                Enabled               = $true
                ChangePasswordAtLogon = $true
            }
            New-ADUser @adParams
            Write-Log "AD-пользователь '$sam' успешно создан в $BaseOU"
        }
        else {
            $existingLocal = Get-LocalUser -Name $sam -ErrorAction SilentlyContinue
            if ($existingLocal) {
                throw "Локальный пользователь '$sam' уже существует"
            }

            New-LocalUser `
                -Name $sam `
                -FullName $fullName `
                -Description "$($u.Title.Trim()) ($($u.Department.Trim()))" `
                -Password $securePassword `
                -AccountNeverExpires | Out-Null

            Add-LocalGroupMember -Group "Users" -Member $sam -ErrorAction SilentlyContinue
            Write-Log "Локальный пользователь '$sam' успешно создан"
        }

        $report.Add([PSCustomObject]@{
            SamAccountName = $sam
            FullName       = $fullName
            Department     = $u.Department
            Mode           = $Mode
            Status         = "Created"
            TempPassword   = $plainPassword
            Details        = "Успешно создан (требуется смена пароля при входе)"
        })
    }
    catch {
        Write-Log "Ошибка создания '$sam': $($_.Exception.Message)" "ERROR"
        $report.Add([PSCustomObject]@{
            SamAccountName = $sam
            FullName       = $fullName
            Department     = $u.Department
            Mode           = $Mode
            Status         = "Error"
            TempPassword   = ""
            Details        = $_.Exception.Message
        })
    }
}

$report | Export-Csv -Path $ReportPath -NoTypeInformation -Encoding UTF8
Write-Log "Обработка завершена. Отчёт сохранён в: $ReportPath (всего записей: $($report.Count))"
