param(
  [switch]$SkipWeb
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
Set-Location -LiteralPath $PSScriptRoot

. "$PSScriptRoot\scripts\local-env.ps1"

Write-Host "== Accounting OS Local v0.3.1 ==" -ForegroundColor Cyan

$envPath = Join-Path $PSScriptRoot ".env"
$envCreated = -not (Test-Path -LiteralPath $envPath)
$localEnvironment = Initialize-AccountingLocalEnvironment -Path $envPath
if ($envCreated) {
  Write-Host "Created .env with a random local database password"
} else {
  Write-Host "Loaded existing .env"
}

New-Item -ItemType Directory -Force -Path ".\data\documents" | Out-Null
New-Item -ItemType Directory -Force -Path ".\backups" | Out-Null

Write-Host "Starting local PostgreSQL..."
docker compose up -d db
if ($LASTEXITCODE -ne 0) {
  throw "Docker Compose failed to start PostgreSQL"
}

Write-Host "Waiting for PostgreSQL..."
$dbReady = $false
for ($i = 0; $i -lt 30; $i++) {
  docker compose exec -T db pg_isready -U accounting -d accounting_os 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) {
    $dbReady = $true
    break
  }
  Start-Sleep -Seconds 1
}
if (-not $dbReady) {
  throw "PostgreSQL did not become ready within 30 seconds. Run 'docker compose logs db' for details."
}

Write-Host "Installing locked Node dependencies..."
npm ci
if ($LASTEXITCODE -ne 0) {
  throw "Node dependency installation failed"
}

Write-Host "Applying versioned migrations..."
npm run migrate
if ($LASTEXITCODE -ne 0) {
  throw "Database migration failed"
}

Write-Host "Bootstrapping initial admin if database has no users..."
npm run bootstrap:admin
if ($LASTEXITCODE -ne 0) {
  throw "Initial admin bootstrap failed"
}

Write-Host "Running database QA..." -ForegroundColor Cyan
npm run test:db
if ($LASTEXITCODE -ne 0) {
  throw "Database QA failed"
}

Write-Host ""
Write-Host "Database: 127.0.0.1:5432 (local only)"
Write-Host "Documents: .\data\documents (local only)"
Write-Host "Web UI: http://localhost:3000" -ForegroundColor Green
Write-Host "Tax Core: VAT/WHT deterministic rules enabled" -ForegroundColor Green
Write-Host ""
Write-Host "Use the generated initial admin password shown above once, then change it." -ForegroundColor Yellow

if (-not $SkipWeb) {
  npm run dev:web
  if ($LASTEXITCODE -ne 0) {
    throw "Web development server exited with an error"
  }
}
