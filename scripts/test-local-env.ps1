$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

. "$PSScriptRoot\local-env.ps1"

function Assert-True {
  param(
    [Parameter(Mandatory = $true)][bool]$Condition,
    [Parameter(Mandatory = $true)][string]$Message
  )

  if (-not $Condition) {
    throw "Assertion failed: $Message"
  }
}

$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("accounting-os-env-test-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $testRoot | Out-Null

try {
  $newEnvPath = Join-Path $testRoot ".env.new"
  $newEnvironment = Initialize-AccountingLocalEnvironment -Path $newEnvPath

  Assert-True (Test-Path $newEnvPath) "a missing env file should be created"
  Assert-True ($newEnvironment.ACCOUNTING_DB_PASSWORD -match '^[0-9a-f]{64}$') "generated password should be 64 lowercase hex characters"
  Assert-True ($newEnvironment.DATABASE_URL -eq "postgresql://accounting:$($newEnvironment.ACCOUNTING_DB_PASSWORD)@127.0.0.1:5432/accounting_os") "DATABASE_URL should use the generated password"
  Assert-True ([Environment]::GetEnvironmentVariable("DATABASE_URL", "Process") -eq $newEnvironment.DATABASE_URL) "DATABASE_URL should be exported to child processes"

  $existingEnvPath = Join-Path $testRoot ".env.existing"
  $existingContent = @"
ACCOUNTING_DB_PASSWORD=known-local-test-password
DATABASE_URL=postgresql://accounting:known-local-test-password@127.0.0.1:5432/accounting_os
INITIAL_ADMIN_EMAIL=owner@local.accounting
INITIAL_ADMIN_DISPLAY_NAME=Local Owner
ACCOUNTING_MCP_IDENTITY_ID=
ACCOUNTING_MCP_TOKEN=
APP_BASE_URL=http://localhost:3000
SESSION_TTL_HOURS=12
LOCAL_DOCUMENTS_DIR=./data/documents
COMPANY_TIMEZONE=Asia/Bangkok
"@
  [System.IO.File]::WriteAllText($existingEnvPath, $existingContent, [System.Text.UTF8Encoding]::new($false))
  $before = [System.IO.File]::ReadAllText($existingEnvPath)
  $existingEnvironment = Initialize-AccountingLocalEnvironment -Path $existingEnvPath
  $after = [System.IO.File]::ReadAllText($existingEnvPath)

  Assert-True ($before -ceq $after) "an existing env file should not be overwritten"
  Assert-True ($existingEnvironment.ACCOUNTING_DB_PASSWORD -eq "known-local-test-password") "existing password should be preserved"

  $malformedEnvPath = Join-Path $testRoot ".env.malformed"
  [System.IO.File]::WriteAllText($malformedEnvPath, "DATABASE_URL`n", [System.Text.UTF8Encoding]::new($false))
  $malformedRejected = $false
  try {
    Import-AccountingLocalEnvironment -Path $malformedEnvPath | Out-Null
  } catch {
    $malformedRejected = $true
  }
  Assert-True $malformedRejected "malformed env lines should be rejected"

  Write-Host "PASS local environment bootstrap"
} finally {
  Remove-Item -Recurse -Force $testRoot -ErrorAction SilentlyContinue
}
