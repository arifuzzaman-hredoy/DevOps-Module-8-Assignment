#!/usr/bin/env pwsh
# Builds the React frontend and the Spring Boot backend.
# Terraform uploads both artifacts to S3 during apply.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$mavenVersion = "3.9.9"

function Resolve-Maven {
    $cmd = Get-Command mvn -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $tools = Join-Path $root ".tools"
    $mavenHome = Join-Path $tools "apache-maven-$mavenVersion"
    $mvn = if ($IsWindows -or $env:OS -eq "Windows_NT") {
        Join-Path $mavenHome "bin/mvn.cmd"
    } else {
        Join-Path $mavenHome "bin/mvn"
    }

    if (-not (Test-Path $mvn)) {
        New-Item -ItemType Directory -Force -Path $tools | Out-Null
        $zip = Join-Path $tools "maven.zip"
        $url = "https://archive.apache.org/dist/maven/maven-3/$mavenVersion/binaries/apache-maven-$mavenVersion-bin.zip"
        Write-Host "Downloading Maven $mavenVersion from $url"
        Invoke-WebRequest -Uri $url -OutFile $zip
        Expand-Archive -Path $zip -DestinationPath $tools -Force
        Remove-Item $zip
    }
    return $mvn
}

$mvn = Resolve-Maven

Write-Host "==> Building React frontend"
Push-Location (Join-Path $root "app/frontend")
try {
    if (-not (Test-Path "node_modules")) {
        npm install --no-fund --no-audit
    }
    # Call vite directly: npm's .cmd shim breaks on paths containing "&".
    node node_modules/vite/bin/vite.js build
} finally {
    Pop-Location
}

Write-Host "==> Building Spring Boot backend"
& $mvn -B -ntp -f (Join-Path $root "app/backend/pom.xml") clean package

$jar = Join-Path $root "app/backend/target/module7-app.jar"
$dist = Join-Path $root "app/frontend/dist"
if (-not (Test-Path $jar)) { throw "Backend jar not found at $jar" }
if (-not (Test-Path (Join-Path $dist "index.html"))) { throw "Frontend build not found at $dist" }

Write-Host ""
Write-Host "Build complete:"
Write-Host "  Backend : $jar"
Write-Host "  Frontend: $dist"
