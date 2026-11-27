#!/usr/bin/env bash
# Copies the current state of the trees from ~/tfs1098 into this repository.
#   ~/tfs1098/client         -> client/
#   ~/tfs1098/server         -> engine/
#   ~/tfs1098/myaac          -> page/           (MyAAC website, already with the password patches)
#   ~/tfs1098/myaac-patches  -> myaac-patches/  (PBKDF2 password patches to re-apply after a MyAAC update)
#   ~/tfs1098/notes          -> notes/
#
# The repository is meant to be shown to people, so by default it does NOT receive:
#   - files with passwords and private keys,
#   - notes describing the machine and its security, and audit reports
#     (a list of open bugs and holes is a manual for anyone who wants to use them),
#   - caches, backups, build artifacts and files above the GitHub limit (100 MB).
# Private copy with all notes: WITH_PRIVATE_NOTES=1 ./sync.sh
# (only for a repository that stays private).
#
# Different source or destination directory: SRC=... DST=... ./sync.sh
#
# The WANT variable says which trees go into the repository. Since 2026-11-27 the public copy
# is only the engine and the client with its launcher (owner's decision: no website, no database,
# no sensitive data) - the website, the MyAAC patches and the notes stay on the server.
# The directory of a tree that is not listed in WANT is REMOVED from the repository, so that no
# stale copy is left behind. Everything, as before: WANT="client engine page myaac-patches notes" ./sync.sh
set -euo pipefail

SRC="${SRC:-$HOME/tfs1098}"
DST="${DST:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
WITH_PRIVATE_NOTES="${WITH_PRIVATE_NOTES:-0}"
WANT="${WANT:-client engine}"
want() { case " $WANT " in *" $1 "*) return 0 ;; esac; return 1; }
drop() { # a tree outside WANT disappears from the copy
  if [ -e "$DST/$1" ]; then
    rm -rf "${DST:?}/$1"
    echo "==> $1/ skipped (not listed in WANT) - removed from the copy"
  fi
}

# Excluded from every tree. Patterns without "./" match a file name at any depth.
common=(
  --exclude=__pycache__
  --exclude='*.pyc'
  --exclude='*.log'
  --exclude='*.bak'
  --exclude='*.bak-*'
  --exclude='*.orig'
  --exclude='*.rej'
  --exclude='*.old'
  --exclude='*~'
  --exclude='*.swp'
  --exclude=.DS_Store
  --exclude=Thumbs.db
  # secrets and keys - no matter which tree somebody puts them in
  --exclude=.env
  --exclude='.env.*'
  --exclude='*.pfx'
  --exclude='*.p12'
  --exclude='id_rsa*'
  --exclude='id_ed25519*'
  --exclude='key.pem.*'
  --exclude='config.local.php*'
  --exclude='ADMIN-CREDENTIALS*'
)

copy() { # copy <source-directory> <destination-directory> [extra excludes...]
  local from="$1" to="$2"; shift 2
  rm -rf "$to"; mkdir -p "$to"
  tar -C "$from" -cf - "${common[@]}" "$@" . | tar -C "$to" -xf -
}

if want client; then
echo "==> client/"
copy "$SRC/client" "$DST/client" \
  --exclude=Tibia.spr \
  --exclude=tests.7z \
  --exclude=android_libs.7z \
  --exclude='*.exe' \
  --exclude='*.dll' \
  --exclude='*.lib' \
  --exclude='*.exp' \
  --exclude=.manager-cache.json \
  --exclude='./backups-*' \
  --exclude='./launcher-flash-source.zip' \
  --exclude='./font-sources/*/*.zip' \
  --exclude='./flash-assets/*preview*'
else
  drop client
fi

if want engine; then
echo "==> engine/"
# Core dumps after a crash (~310 MB) land in the server's main directory as "core" or
# "core.<pid>". The patterns must be anchored with "./": a bare 'core.*' also caught
# data/lib/core/core.lua, i.e. the loader of the whole library.
# key.pem is the server's PRIVATE RSA key (the server's own, not the TFS default) - it stays
# on the server only. data/reports holds player reports, data/logs the command log.
# tests/audit_*: tests written during audits - they reproduce, step by step, bugs that may
# still be unfixed. They stay with the project owner.
copy "$SRC/server" "$DST/engine" \
  --exclude=./config.lua \
  --exclude=./key.pem \
  --exclude=./core \
  --exclude='./core.[0-9]*' \
  --exclude='./data/reports/*/*' \
  --exclude='./data/logs/*' \
  --exclude='./tests/audit_*'
else
  drop engine
fi

if want page; then
echo "==> page/"
# system/cache, php_sessions and logs are data of the running website: the settings cache
# (it may hold the SMTP password from the admin panel), player sessions, logs. They are cut
# out completely and only the directories with index.html stay - MyAAC requires them to exist.
# install.lock/ip.txt belong to this one installation, launcher/*.zip is the built launcher (exe).
copy "$SRC/myaac" "$DST/page" \
  --exclude='./client/files' \
  --exclude='./client/manifest.json' \
  --exclude='./client/manifest.json.sig' \
  --exclude='./client/.publish-cache.json' \
  --exclude='./system/cache' \
  --exclude='./system/php_sessions' \
  --exclude='./system/logs' \
  --exclude='./install/install.lock' \
  --exclude='./install/ip.txt' \
  --exclude='./launcher/*.zip' \
  --exclude='*.exe'
for d in system/cache system/cache/persistent system/cache/signatures system/cache/twig system/php_sessions system/logs; do
  mkdir -p "$DST/page/$d"
  if [ -f "$SRC/myaac/$d/index.html" ]; then
    cp "$SRC/myaac/$d/index.html" "$DST/page/$d/index.html"
  fi
done
else
  drop page
fi

if want myaac-patches; then
echo "==> myaac-patches/"
copy "$SRC/myaac-patches" "$DST/myaac-patches"
else
  drop myaac-patches
fi

if ! want notes; then
  drop notes
else
echo "==> notes/"
if [ "$WITH_PRIVATE_NOTES" = "1" ]; then
  echo "    (WITH_PRIVATE_NOTES=1: including the infrastructure description and the audit reports)"
  copy "$SRC/notes" "$DST/notes"
else
  # 01-infrastruktura: ports, firewall, accounts and keys on the machine.
  # security-*, audit-server-*, fix-notes: audit findings - including things still open.
  # audit-*/differences and items-semantic.json: 12 MB of diffs that duplicate code from the repo.
  # 33-audyt-zakres: a map of all systems with storage numbers and a list of bug classes to
  # look for - the audit brief, i.e. a guide to the weak spots.
  copy "$SRC/notes" "$DST/notes" \
    --exclude='./01-infrastruktura.md' \
    --exclude='./fix-notes.md' \
    --exclude='./security-*' \
    --exclude='./audit-server-*' \
    --exclude='./33-audyt-zakres.md' \
    --exclude='./audit-*/differences' \
    --exclude='./audit-*/items-semantic.json'

  # The index summarises, in the rows of the excluded files, what they contain (e.g. open audit
  # findings). Table rows whose first cell points to an excluded file are removed from the copy.
  sed -i -E '/^\| *\[[^]]*\]\((audit-server-|security-|fix-notes\.md|01-infrastruktura\.md|33-audyt-zakres\.md)/d' \
    "$DST/notes/README.md"

  # The notes keep commands with the machine's address (scp/ssh for building the client).
  # In the public copy the address is replaced with a placeholder.
  { grep -rlIF '164.132.243.133' "$DST/notes" 2>/dev/null || true; } \
    | while IFS= read -r file; do sed -i 's/164\.132\.243\.133/<VPS>/g' "$file"; done

  # The notes index also points to files that are not in this copy.
  cat >> "$DST/notes/README.md" <<'NOTE'

---
**Public copy.** The infrastructure description (`01-infrastruktura.md`), `fix-notes.md`, the audit
scope (`33-audyt-zakres.md`) and the `security-*` and `audit-server-*` directories stay with the
project owner - their rows are removed from the index and the remaining links to them lead nowhere.
NOTE
fi
fi

if want client; then
# The launcher's README gives commands with the machine's address. The client code (init.lua)
# stays unchanged - there the game server address is simply configuration.
if [ "$WITH_PRIVATE_NOTES" != "1" ] && [ -f "$DST/client/otcv8-dev-master/launcher/README.md" ]; then
  sed -i 's/164\.132\.243\.133/<VPS>/g' "$DST/client/otcv8-dev-master/launcher/README.md"
fi

# The client carries the upstream OTCv8 .gitignore, which cuts out things this repository
# needs (data/things, launcher/bin). The exceptions are appended after every sync.
cat >> "$DST/client/otcv8-dev-master/.gitignore" <<'GI'

########################################################
## tfs1098: exceptions for this repository (they override the rules above)
########################################################
!data/things/
!data/things/1098/items.xml
!data/things/1098/items.otb
!data/things/1098/Tibia.dat
# Tibia.spr (500 MB) stays excluded - GitHub does not accept files > 100 MB
data/things/1098/Tibia.spr
!launcher/bin/
launcher/bin/*.exe
GI

# The same problem with .gitattributes: the upstream rule "*.ot* eol=lf" also catches the
# binary .otb/.otbm files and would normalise their line endings, i.e. corrupt them.
cat >> "$DST/client/otcv8-dev-master/.gitattributes" <<'GA'

# tfs1098: binaries that must not be normalised (they override "*.ot* eol=lf" above)
*.otb  binary
*.otbm binary
*.dat  binary
*.spr  binary
GA
fi

# Final check: the copied trees must not contain a private key or a file with passwords.
# If anything is found, the sync ends with an error - do NOT commit.
echo "==> secret check"
TREES=()
for tree in client engine page myaac-patches notes; do
  if want "$tree"; then TREES+=("$DST/$tree"); fi
done
[ ${#TREES[@]} -gt 0 ] || { echo "WANT does not name any tree." >&2; exit 1; }
problems=0
while IFS= read -r file; do
  echo "  PRIVATE KEY: $file"; problems=1
done < <(grep -rIlE -- '-----BEGIN [A-Z ]*PRIVATE KEY-----' "${TREES[@]}" 2>/dev/null || true)
while IFS= read -r file; do
  echo "  FILE WITH PASSWORDS: $file"; problems=1
done < <(find "${TREES[@]}" \
  \( -name '.env' -o -name 'config.local.php' -o -name 'ADMIN-CREDENTIALS*' -o -name '*.pfx' -o -name 'key.pem' \
     -o -name 'update-signing-key*' -o -name 'sess_*' -o -name 'install.lock' \) -print 2>/dev/null
  [ -e "$DST/engine/config.lua" ] && echo "$DST/engine/config.lua")
# Audit findings must not leave in the public copy (with WITH_PRIVATE_NOTES=1 they go on purpose).
if [ "$WITH_PRIVATE_NOTES" != "1" ]; then
  while IFS= read -r file; do
    echo "  AUDIT FINDINGS: $file"; problems=1
  done < <(find "${TREES[@]}" \
    \( -name 'audit_*' -o -name '33-audyt-zakres.md' -o -name 'fix-notes.md' -o -name '01-infrastruktura.md' \
       -o -path '*/notes/audit-server-*' -o -path '*/notes/security-*' \) -print 2>/dev/null)
  while IFS= read -r file; do
    echo "  AUDIT ROW IN THE INDEX: $file"; problems=1
  done < <(want notes && grep -lE '^\| *\[[^]]*\]\((audit-server-|security-|33-audyt-zakres\.md)' "$DST/notes/README.md" 2>/dev/null || true)
fi
# The server's database password must not appear in any file (e.g. pasted into a config or a note).
DB_ENV="$HOME/.uroborous-db.env"
if [ -f "$DB_ENV" ]; then
  db_pass=$(sed -n 's/^DB_PASS=//p' "$DB_ENV")
  if [ -n "$db_pass" ]; then
    while IFS= read -r file; do
      echo "  DATABASE PASSWORD IN FILE: $file"; problems=1
    done < <(grep -rlF -- "$db_pass" "${TREES[@]}" 2>/dev/null || true)
  fi
fi
if [ "$problems" -ne 0 ]; then
  echo "!!! Found files that must not go into the repository. Aborted." >&2
  exit 1
fi
echo "    clean"

echo
echo "Done. Size:"
du -sh "${TREES[@]}"
