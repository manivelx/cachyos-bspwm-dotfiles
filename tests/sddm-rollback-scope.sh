#!/usr/bin/env bash
set -Eeuo pipefail

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
repo="$tmp/repo"
export HOME="$tmp/home"
state="$HOME/.local/state/cachyos-bspwm-dotfiles"
stamp="20300101-010101"
mkdir -p -- "$repo/scripts" "$state/manifests" "$state/backups/$stamp" "$state/sddm-orbital"

cp -- "$(dirname -- "${BASH_SOURCE[0]}")/../install.sh" "$repo/install.sh"
cat > "$repo/scripts/install-sddm-orbital.sh" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == --rollback ]]; then
  printf 'called\\n' >> "$HOME/sddm-rollback-called"
fi
STUB

manifest="$state/manifests/$stamp.tsv"
: > "$manifest"
printf '%s\\n' "$manifest" > "$state/latest-manifest"
printf '/fake/previous-sddm-backup\\n' > "$state/sddm-orbital/latest"

# A prior SDDM installation must not be rolled back by an install that did not touch SDDM.
bash "$repo/install.sh" --rollback >/dev/null
[[ ! -e "$HOME/sddm-rollback-called" ]] || {
  printf 'FAIL: rollback touched SDDM without a marker for this install.\\n' >&2
  exit 1
}
printf 'PASS: unrelated prior SDDM state is left untouched.\\n'

# A marker for a different SDDM transaction must not roll back the current one.
printf '/fake/other-sddm-backup\\n' > "$state/backups/$stamp/sddm-orbital-backup-path"
bash "$repo/install.sh" --rollback >/dev/null
[[ ! -e "$HOME/sddm-rollback-called" ]] || {
  printf 'FAIL: rollback touched SDDM after its latest transaction changed.\\n' >&2
  exit 1
}
printf 'PASS: a newer SDDM transaction is protected from stale rollback.\\n'

# Only the exact SDDM transaction recorded by this install may be rolled back.
printf '/fake/previous-sddm-backup\\n' > "$state/backups/$stamp/sddm-orbital-backup-path"
bash "$repo/install.sh" --rollback >/dev/null
[[ -s "$HOME/sddm-rollback-called" ]] || {
  printf 'FAIL: matching SDDM transaction was not rolled back.\\n' >&2
  exit 1
}
printf 'PASS: rollback invokes the SDDM helper only for its own transaction.\\n'
