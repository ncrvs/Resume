<#
.SYNOPSIS
    Резервное копирование базы данных MySQL 8 с ротацией и проверкой целостности (Windows PowerShell).
.DESCRIPTION
    Выполняет консистентный дамп через mysqldump (--single-transaction --routines --triggers),
    сжимает в ZIP, считает SHA-256, удаляет бэкапы старше RetentionDays и при указании
    -VerifyRestore тестирует восстановление во временную базу данных.
.EXAMPLE
    .\backup_mysql.ps1 -Database "project_org_db" -User "mysql_backup" -BackupDir "C:\Backups\MySQL" -RetentionDays 7
#>

[CmdletBinding()]
param(
    [string]$DbHost = "127.0.0.1",
    [int]$Port = 3306,
    [string]$Database = "project_org_db",
    [string]$User = "mysql_backup",
    [string]$DefaultsExtraFile = "",
    [string]$BackupDir = "C:\Backups\MySQL",
    [int]$RetentionDays = 7,
    [switch]$VerifyRestore
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not (Test-Path -Path $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$sqlPath   = Join-Path $BackupDir "${Database}_${timestamp}.sql"
$zipPath   = Join-Path $BackupDir "${Database}_${timestamp}.zip"
$hashPath  = "${zipPath}.sha256"
$logPath   = Join-Path $BackupDir "backup_mysql.log"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
    Add-Content -Path $logPath -Value $line -Encoding UTF8
    Write-Host $line
}

try {
    Write-Log "Старт бэкапа БД '$Database' (${DbHost}:${Port})"

    $mysqldumpCmd = Get-Command mysqldump -ErrorAction Stop

    $dumpArgs = @()
    if ($DefaultsExtraFile -and (Test-Path $DefaultsExtraFile)) {
        $dumpArgs += "--defaults-extra-file=$DefaultsExtraFile"
    }
    $dumpArgs += @(
        "--host=$DbHost",
        "--port=$Port",
        "--user=$User",
        "--single-transaction",
        "--quick",
        "--routines",
        "--triggers",
        "--events",
        "--set-gtid-purged=OFF",
        "--result-file=$sqlPath",
        "--databases", $Database
    )

    & $mysqldumpCmd.Source @dumpArgs
    if ($LASTEXITCODE -ne 0) {
        throw "mysqldump завершился с кодом ошибки $LASTEXITCODE"
    }

    if (-not (Test-Path $sqlPath) -or ((Get-Item $sqlPath).Length -eq 0)) {
        throw "Файл дампа не создан или имеет нулевой размер."
    }

    # Сжатие в ZIP и удаление промежуточного .sql
    Compress-Archive -Path $sqlPath -DestinationPath $zipPath -CompressionLevel Optimal -Force
    Remove-Item -Path $sqlPath -Force

    # Расчёт SHA-256
    $hash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash
    "$hash  $(Split-Path $zipPath -Leaf)" | Set-Content -Path $hashPath -Encoding ASCII

    $sizeKB = [Math]::Round((Get-Item $zipPath).Length / 1KB, 2)
    Write-Log "Бэкап создан успешно: $zipPath ($sizeKB KB, SHA256=$hash)"

    # Опциональная проверка восстановления во временную БД
    if ($VerifyRestore) {
        $mysqlCmd = Get-Command mysql -ErrorAction Stop
        $tempDir  = Join-Path $env:TEMP "mysql_verify_$timestamp"
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

        try {
            Expand-Archive -Path $zipPath -DestinationPath $tempDir -Force
            $extractedSql = Get-ChildItem -Path $tempDir -Filter "*.sql" | Select-Object -First 1
            $verifyDb = "${Database}_verify_${timestamp}"

            Write-Log "Тестовое восстановление в временную БД '$verifyDb'..."
            $sqlText = Get-Content -Path $extractedSql.FullName -Raw -Encoding UTF8
            $sqlText = $sqlText -replace "CREATE DATABASE (/\*!32312 IF NOT EXISTS\*/ )?``$Database``", "CREATE DATABASE IF NOT EXISTS ``$verifyDb``"
            $sqlText = $sqlText -replace "USE ``$Database``;", "USE ``$verifyDb``;"

            $verifyFile = Join-Path $tempDir "verify.sql"
            Set-Content -Path $verifyFile -Value $sqlText -Encoding UTF8

            $mysqlArgs = @("--host=$DbHost", "--port=$Port", "--user=$User")
            if ($DefaultsExtraFile -and (Test-Path $DefaultsExtraFile)) {
                $mysqlArgs = @("--defaults-extra-file=$DefaultsExtraFile") + $mysqlArgs
            }

            Get-Content -Path $verifyFile -Raw | & $mysqlCmd.Source @mysqlArgs
            if ($LASTEXITCODE -ne 0) { throw "Ошибка тестового восстановления (код $LASTEXITCODE)" }

            & $mysqlCmd.Source @mysqlArgs -e "DROP DATABASE IF EXISTS ``$verifyDb``;"
            Write-Log "Тестовое восстановление прошло успешно, временная БД удалена."
        }
        finally {
            if (Test-Path $tempDir) { Remove-Item -Path $tempDir -Recurse -Force }
        }
    }

    # Ротация старых бэкапов
    $cutoff = (Get-Date).AddDays(-$RetentionDays)
    $oldFiles = Get-ChildItem -Path $BackupDir -File |
        Where-Object { ($_.Name -like "${Database}_*.zip" -or $_.Name -like "${Database}_*.sha256") -and $_.LastWriteTime -lt $cutoff }

    foreach ($file in $oldFiles) {
        Remove-Item -Path $file.FullName -Force
        Write-Log "Удалён устаревший бэкап: $($file.Name)"
    }

    Write-Log "Резервное копирование завершено. Удалено старых файлов: $($oldFiles.Count)"
}
catch {
    Write-Log "Критическая ошибка: $($_.Exception.Message)" "ERROR"
    exit 1
}
