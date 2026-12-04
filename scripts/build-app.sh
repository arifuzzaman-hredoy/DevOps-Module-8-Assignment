#!/usr/bin/env bash
# Builds the React frontend and the Spring Boot backend.
# Terraform uploads both artifacts to S3 during apply.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAVEN_VERSION="3.9.9"

if command -v mvn >/dev/null 2>&1; then
  MVN="$(command -v mvn)"
else
  TOOLS="$ROOT/.tools"
  MVN="$TOOLS/apache-maven-$MAVEN_VERSION/bin/mvn"
  if [ ! -x "$MVN" ]; then
    mkdir -p "$TOOLS"
    echo "Downloading Maven $MAVEN_VERSION"
    curl -fsSL "https://archive.apache.org/dist/maven/maven-3/$MAVEN_VERSION/binaries/apache-maven-$MAVEN_VERSION-bin.zip" -o "$TOOLS/maven.zip"
    unzip -q -o "$TOOLS/maven.zip" -d "$TOOLS"
    rm -f "$TOOLS/maven.zip"
  fi
fi

echo "==> Building React frontend"
cd "$ROOT/app/frontend"
[ -d node_modules ] || npm install --no-fund --no-audit
# Call vite directly: npm's shim breaks on paths containing "&".
node node_modules/vite/bin/vite.js build

echo "==> Building Spring Boot backend"
"$MVN" -B -ntp -f "$ROOT/app/backend/pom.xml" clean package

echo ""
echo "Build complete:"
echo "  Backend : $ROOT/app/backend/target/module7-app.jar"
echo "  Frontend: $ROOT/app/frontend/dist"
