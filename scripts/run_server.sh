#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

docker compose up -d --build
echo
echo "Сервер запущен. Проверка:"
curl -s http://localhost:8765/api/health
echo
echo
echo "Адрес для телефона: http://$(hostname -I | awk '{print $1}'):8765"
