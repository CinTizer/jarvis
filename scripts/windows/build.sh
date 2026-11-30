#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../windows/JarvisPC"
docker run --rm -v "$PWD":/w -w /w -e GOOS=windows -e GOARCH=amd64 -e CGO_ENABLED=0 \
  golang:1.23 go build -o JarvisPC.exe .
echo "Built $PWD/JarvisPC.exe"
