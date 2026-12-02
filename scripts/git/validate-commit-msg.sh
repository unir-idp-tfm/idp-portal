#!/usr/bin/env bash
# Valida un mensaje de commit segun Conventional Commits y las reglas del equipo.
# Uso: validate-commit-msg.sh <fichero-con-el-mensaje>
set -euo pipefail

types="feat|fix|docs|chore|refactor|ci"
# Ambitos de idp-portal. Anadid aqui los que necesiteis.
scopes="catalog|techdocs|search|auth|plugins|adr|actions|deps|repo"
task="[A-Za-z][0-9]+|[Aa][Dd][Rr]-[0-9]+"
max_header=72

# Quita comentarios y todo lo que hay debajo de la linea de tijeras (commit -v)
msg=$(sed '/^# -* >8 -*$/,$d' "$1" | grep -v '^#' || true)
header=$(sed -n '1p' <<<"$msg")

# Commits generados por git: se aceptan tal cual
if [[ "$header" =~ ^(Merge\ |Revert\ \"|fixup!\ |squash!\ |amend!\ ) ]]; then
  exit 0
fi

errors=()
warnings=()

header_pattern="^($types)\(([a-z0-9-]+)\)(!)?: (.+)$"
if [[ "$header" =~ $header_pattern ]]; then
  scope="${BASH_REMATCH[2]}"
  description="${BASH_REMATCH[4]}"

  if ! [[ "$scope" =~ ^($scopes)$ ]]; then
    errors+=("Ambito '$scope' no permitido. Ambitos: ${scopes//|/, }")
  fi
  if [[ "$description" == *. ]]; then
    errors+=("La primera linea no debe acabar en punto.")
  fi
  if [[ "$description" =~ ^[A-Z] ]]; then
    warnings+=("Empieza la descripcion en minuscula.")
  fi
  first_word="${description%% *}"
  if [[ "$first_word" =~ (ed|ing)$ ]]; then
    warnings+=("'$first_word' no parece imperativo (usa 'add', no 'added'/'adding').")
  fi
else
  errors+=("La primera linea debe seguir 'tipo(ambito): descripcion'. Tipos: ${types//|/, }")
fi

if (( ${#header} > max_header )); then
  errors+=("La primera linea tiene ${#header} caracteres (maximo $max_header).")
fi

if LC_ALL=C grep -q '[^ -~]' <<<"$header"; then
  warnings+=("La primera linea contiene caracteres no ASCII; los commits van en ingles.")
fi

second_line=$(sed -n '2p' <<<"$msg")
if [[ -n "$second_line" ]]; then
  errors+=("Deja una linea en blanco entre la primera linea y el cuerpo.")
fi

for w in ${warnings[@]+"${warnings[@]}"}; do
  echo "⚠ $w" >&2
done

if (( ${#errors[@]} > 0 )); then
  {
    echo "✖ Mensaje de commit no valido:"
    echo "    $header"
    for e in "${errors[@]}"; do
      echo "  - $e"
    done
    echo
    echo "  Ejemplo:"
    echo "    feat(catalog): register idp-infra components"
    echo
    echo "    Refs: A2"
  } >&2
  exit 1
fi
