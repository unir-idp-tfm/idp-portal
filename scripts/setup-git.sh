#!/usr/bin/env bash
# Activa los hooks y la plantilla de commit del repositorio. Ejecutar una vez tras clonar.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
git config core.hooksPath .githooks
git config commit.template .gitmessage
echo "✔ Hooks y plantilla de commit activados."
