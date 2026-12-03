#!/usr/bin/env bash
# Valida el nombre de rama: tipo/codigo-de-tarea/descripcion-corta
# Uso: validate-branch.sh [rama]   (por defecto, la rama actual)
set -euo pipefail

branch="${1:-$(git rev-parse --abbrev-ref HEAD)}"

types="feat|fix|docs|chore|refactor|ci"
# Codigo de tarjeta de Trello (A2, B5, C4, INF-09...) o de ADR (adr-03)
task="[A-Za-z]+-[0-9]+|[A-Za-z][0-9]+|adr-[0-9]+"
slug="[a-z0-9]+(-[a-z0-9]+)*"
pattern="^($types)/($task)/$slug$"

# Ramas exentas
case "$branch" in
  main | HEAD | dependabot/*) exit 0 ;;
esac

if [[ "$branch" =~ $pattern ]]; then
  exit 0
fi

{
  echo "✖ Nombre de rama no valido: '$branch'"
  if LC_ALL=C grep -q '[^ -~]' <<<"$branch"; then
    echo "  Contiene tildes, enes u otros caracteres no ASCII."
  fi
  echo
  echo "  Formato: tipo/codigo-de-tarea/descripcion-corta"
  echo "  Tipos:   ${types//|/, }"
  echo "  Ejemplos:"
  echo "    feat/B5/scaffolder-golden-path"
  echo "    fix/C4/argocd-sync-timeout"
  echo "    docs/adr-03/gitops-pull-model"
  echo
  echo "  Renombrar: git branch -m <nuevo-nombre>"
} >&2
exit 1
