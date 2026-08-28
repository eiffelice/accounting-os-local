Set-StrictMode -Version Latest

function Get-AccountingEnvironmentKeys {
  return @(
    "ACCOUNTING_DB_PASSWORD",
    "DATABASE_URL",
    "INITIAL_ADMIN_EMAIL",
    "INITIAL_ADMIN_DISPLAY_NAME",
    "ACCOUNTING_MCP_IDENTITY_ID",
    "ACCOUNTING_MCP_TOKEN",
    "APP_BASE_URL",
    "SESSION_TTL_HOURS",
    "LOCAL_DOCUMENTS_DIR",
    "COMPANY_TIMEZONE"
  )
}

function Import-AccountingLocalEnvironment {
  param(
    [Parameter(Mandatory = $true)][string]$Path
  )

  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
    throw "Environment file not found: $Path"
  }

  $allowedKeys = @{}
  foreach ($key in Get-AccountingEnvironmentKeys) {
    $allowedKeys[$key] = $true
  }

  $values = @{}
  $lineNumber = 0
  foreach ($line in [System.IO.File]::ReadAllLines((Resolve-Path -LiteralPath $Path))) {
    $lineNumber++
    $trimmed = $line.Trim()
    if ($trimmed.Length -eq 0 -or $trimmed.StartsWith("#")) {
      continue
    }

    if ($trimmed -notmatch '^([A-Z][A-Z0-9_]*)=(.*)$') {
      throw "Malformed environment entry at line $lineNumber"
    }

    $key = $Matches[1]
    $value = $Matches[2]
    if (-not $allowedKeys.ContainsKey($key)) {
      throw "Unsupported environment key at line ${lineNumber}: $key"
    }
    if ($values.ContainsKey($key)) {
      throw "Duplicate environment key at line ${lineNumber}: $key"
    }

    $values[$key] = $value
  }

  foreach ($requiredKey in @("ACCOUNTING_DB_PASSWORD", "DATABASE_URL")) {
    if (-not $values.ContainsKey($requiredKey) -or [string]::IsNullOrWhiteSpace($values[$requiredKey])) {
      throw "Required environment key is missing or empty: $requiredKey"
    }
  }

  try {
    $databaseUri = [Uri]$values["DATABASE_URL"]
    $userInfo = $databaseUri.UserInfo -split ':', 2
    if ($databaseUri.Scheme -notin @("postgres", "postgresql") -or $userInfo.Count -ne 2) {
      throw "invalid database URL"
    }
    $urlPassword = [Uri]::UnescapeDataString($userInfo[1])
    if ($urlPassword -cne $values["ACCOUNTING_DB_PASSWORD"]) {
      throw "database password mismatch"
    }
  } catch {
    throw "DATABASE_URL is invalid or does not match ACCOUNTING_DB_PASSWORD"
  }

  foreach ($key in $values.Keys) {
    [Environment]::SetEnvironmentVariable($key, [string]$values[$key], "Process")
  }

  return $values
}

function New-AccountingLocalEnvironmentFile {
  param(
    [Parameter(Mandatory = $true)][string]$Path
  )

  $bytes = New-Object byte[] 32
  $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
  try {
    $generator.GetBytes($bytes)
  } finally {
    $generator.Dispose()
  }
  $databasePassword = -join ($bytes | ForEach-Object { $_.ToString("x2") })
  $databaseUrl = "postgresql://accounting:$databasePassword@127.0.0.1:5432/accounting_os"

  $content = @"
ACCOUNTING_DB_PASSWORD=$databasePassword
DATABASE_URL=$databaseUrl
INITIAL_ADMIN_EMAIL=owner@local.accounting
INITIAL_ADMIN_DISPLAY_NAME=Local Owner
ACCOUNTING_MCP_IDENTITY_ID=
ACCOUNTING_MCP_TOKEN=
APP_BASE_URL=http://localhost:3000
SESSION_TTL_HOURS=12
LOCAL_DOCUMENTS_DIR=./data/documents
COMPANY_TIMEZONE=Asia/Bangkok
"@

  $parent = Split-Path -Parent $Path
  if ($parent -and -not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
  }

  [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
}

function Initialize-AccountingLocalEnvironment {
  param(
    [Parameter(Mandatory = $true)][string]$Path
  )

  if (-not (Test-Path -LiteralPath $Path)) {
    New-AccountingLocalEnvironmentFile -Path $Path
  }

  return Import-AccountingLocalEnvironment -Path $Path
}
