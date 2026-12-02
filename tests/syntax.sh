#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp_home="$(mktemp -d)"
tmp_runtime="$(mktemp -d)"
trap 'rm -rf -- "$tmp_home" "$tmp_runtime"' EXIT
export HOME="$tmp_home" XDG_RUNTIME_DIR="$tmp_runtime"

failed=0
checked=0
skipped=0

while IFS= read -r -d '' file; do
  IFS= read -r first_line < "$file" || true
  case "$first_line" in
    '#!'*'/bin/sh'*|'#!'*'/env sh')
      if command -v dash >/dev/null 2>&1; then
        if dash -n "$file"; then ((checked+=1)); else printf 'FAIL dash -n: %s\n' "$file"; failed=1; fi
      else
        # Keep syntax coverage when dash is not installed; this is not a
        # substitute for the stricter dash compatibility check.
        if sh -n "$file"; then
          ((checked+=1))
          printf 'NOTE: checked with sh -n (dash unavailable): %s\n' "$file"
        else
          printf 'FAIL sh -n: %s\n' "$file"
          failed=1
        fi
      fi
      ;;
    '#!'*'bash'*)
      if bash -n "$file"; then ((checked+=1)); else printf 'FAIL bash -n: %s\n' "$file"; failed=1; fi
      ;;
    '#!'*'zsh'*)
      if command -v zsh >/dev/null 2>&1; then
        if zsh -n "$file"; then ((checked+=1)); else printf 'FAIL zsh -n: %s\n' "$file"; failed=1; fi
      else
        printf 'SKIP zsh unavailable: %s\n' "$file"; ((skipped+=1))
      fi
      ;;
  esac
done < <(find "$ROOT" -type f -not -path "$ROOT/.git/*" -print0)

if command -v python3 >/dev/null 2>&1; then
  mkdir -p -- "$tmp_home/pycache"
  while IFS= read -r -d '' file; do
    case "$file" in
      *.py|*/mr-clipd|*/tips/tips|*/.scripts/music-line)
        if PYTHONPYCACHEPREFIX="$tmp_home/pycache" python3 -m py_compile "$file"; then
          ((checked+=1))
        else
          printf 'FAIL python3 -m py_compile: %s\\n' "$file"
          failed=1
        fi
        ;;
    esac
  done < <(find "$ROOT" -type f -not -path "$ROOT/.git/*" -print0)
else
  printf 'SKIP: python3 is not installed.\\n'
  ((skipped+=1))
fi

if command -v shellcheck >/dev/null 2>&1; then
  while IFS= read -r -d '' file; do
    IFS= read -r first_line < "$file" || true
    case "$first_line" in
      '#!'*'/bin/sh'*|'#!'*'bash'*)
        shellcheck --severity=error -x "$file" || failed=1
        ;;
    esac
  done < <(find "$ROOT" -type f -not -path "$ROOT/.git/*" -print0)
else
  printf 'SKIP: shellcheck is not installed.\n'
fi

printf 'Syntax checks: %d passed, %d skipped.\n' "$checked" "$skipped"
exit "$failed"
