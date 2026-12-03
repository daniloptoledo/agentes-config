#!/usr/bin/env bash
# sync-vitor.sh — traz as atualizações do repositório de skills do Vitor.
#
# O que faz:
#   1. Clona (1ª vez) ou atualiza o repo dele em ~/vitor-skills.
#   2. Liga no ~/.claude/skills SÓ as skills listadas em vitor-skills.txt.
#   3. Mostra o que mudou desde a última vez.
#
# O que NÃO faz (de propósito):
#   - Não copia as regras globais (CLAUDE.md), hooks nem settings dele. Elas mudam o
#     comportamento dos agentes (ex.: o fluxo dele faz commit/push/PR sozinho) e
#     batem de frente com as minhas regras de Git. Essas mudanças eu reviso e adoto à mão.
#   - Não sobrescreve uma skill minha com o mesmo nome.
#
# Uso:  ./scripts/sync-vitor.sh        (rode quando o Vitor avisar que atualizou)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIST="$REPO/vitor-skills.txt"
VITOR_URL="https://github.com/03s9/agents-and-skills-and-whatever-more.git"
VITOR_DIR="${VITOR_DIR:-$HOME/vitor-skills}"
SKILLS_DIR="$HOME/.claude/skills"

# 1) Clonar ou atualizar
if [ ! -d "$VITOR_DIR/.git" ]; then
  echo "1) Clonando o repo do Vitor em $VITOR_DIR"
  git clone --quiet "$VITOR_URL" "$VITOR_DIR"
  OLD=""
else
  echo "1) Atualizando $VITOR_DIR"
  OLD="$(git -C "$VITOR_DIR" rev-parse HEAD)"
  # --ff-only: se alguém mexeu na pasta, para em vez de misturar.
  git -C "$VITOR_DIR" pull --ff-only --quiet
fi
NEW="$(git -C "$VITOR_DIR" rev-parse HEAD)"

# 2) Ligar as skills da lista
echo "2) Skills ligadas em $SKILLS_DIR"
mkdir -p "$SKILLS_DIR"
wanted=()
while IFS= read -r line || [ -n "$line" ]; do
  name="$(echo "${line%%#*}" | xargs)"   # tira comentário e espaços
  [ -z "$name" ] && continue
  wanted+=("$name")
  src="$VITOR_DIR/skills/$name"
  dst="$SKILLS_DIR/$name"
  if [ ! -d "$src" ]; then
    echo "  AVISO: '$name' não existe mais no repo do Vitor (renomeada ou apagada). Revise a lista."
    continue
  fi
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then
    echo "  PULEI: já existe uma skill sua chamada '$name' (não sobrescrevo)."
    continue
  fi
  ln -sfn "$src" "$dst"
  echo "  ok: $name"
done < "$LIST"

# Remove links do Vitor que saíram da lista ou cujas pastas sumiram
for dst in "$SKILLS_DIR"/*; do
  [ -L "$dst" ] || continue
  target="$(readlink "$dst")"
  case "$target" in "$VITOR_DIR"/skills/*) ;; *) continue ;; esac
  name="$(basename "$dst")"
  keep=0
  for w in "${wanted[@]}"; do [ "$w" = "$name" ] && keep=1; done
  if [ "$keep" = 0 ] || [ ! -d "$target" ]; then
    rm "$dst"
    echo "  removida: $name (fora da lista ou apagada no repo)"
  fi
done

# 3) O que mudou
echo "3) Mudanças"
if [ -z "$OLD" ]; then
  echo "  Primeira instalação: $(git -C "$VITOR_DIR" log -1 --format='%h %s')"
elif [ "$OLD" = "$NEW" ]; then
  echo "  Nada novo desde a última vez."
else
  git -C "$VITOR_DIR" log --oneline "$OLD..$NEW" | sed 's/^/  /'
  rules="$(git -C "$VITOR_DIR" diff --name-only "$OLD" "$NEW" -- claude hooks AGENTS.md install.sh docs | sed 's/^/    /')"
  if [ -n "$rules" ]; then
    echo
    echo "  Mudaram regras/hooks/docs (NÃO aplicados automaticamente; revise antes de adotar):"
    echo "$rules"
  fi
fi
