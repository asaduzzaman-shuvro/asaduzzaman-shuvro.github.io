#!/usr/bin/env bash
# Upload the cPanel zip (from `npm run zip`) to the live site over the cPanel API, then check
# the live site. It never builds: what it uploads is exactly what is in the zip.
#   npm run publish:cpanel                  → upload dist/<domain>-site.zip, then verify
#   npm run publish:cpanel -- path/to.zip   → another zip
#   npm run publish:cpanel -- --dry-run     → list what would be sent; no network
#   npm run publish:cpanel -- --check       → prove the token and host work (read-only)
#   npm run publish:cpanel -- --probe       → test-upload two tiny files outside the docroot
#   npm run publish:cpanel -- --verify      → only run the live-site checks against the zip
#
# Files are overwritten, nothing on the server is ever deleted: public_html holds things that
# are not in dist (.well-known, cgi-bin). A page removed from the site stays live until it is
# deleted by hand in File Manager.
#
# The API token is read from the macOS Keychain, never from a file or an argument. Store it once
# (the command prompts for the token, so it stays out of the shell history):
#   security add-generic-password -s portfolio-cpanel -a <cpanel-username> -w
#
# Environment: CPANEL_HOST (default: the domain in public/CNAME; set it to the server name if
# the certificate on :2083 is issued for that), CPANEL_DIR (default public_html), CPANEL_USER
# (default: the account name of the Keychain entry).
set -euo pipefail

cd "$(dirname "$0")/.."

KEYCHAIN_SERVICE="portfolio-cpanel"
BATCH=20 # files per request

DOMAIN="$(tr -d '[:space:]' < public/CNAME)"
HOST="${CPANEL_HOST:-$DOMAIN}"
REMOTE_ROOT="${CPANEL_DIR:-public_html}"
API="https://${HOST}:2083/execute"

MODE="upload"
ZIP=""
for arg in "$@"; do
  case "$arg" in
    --dry-run) MODE="dry-run" ;;
    --check) MODE="check" ;;
    --probe) MODE="probe" ;;
    --verify) MODE="verify" ;;
    -*) echo "✗ Unknown option: $arg" >&2; exit 2 ;;
    *) ZIP="$arg" ;;
  esac
done
ZIP="${ZIP:-dist/${DOMAIN//./-}-site.zip}"

die() { echo "✗ $*" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
RESP="$WORK/response.json"
SRC="$WORK/site"

# ── Credentials ────────────────────────────────────────────────────────────────────────────
CP_USER=""
CP_TOKEN=""
load_credentials() {
  local setup="security add-generic-password -s ${KEYCHAIN_SERVICE} -a <cpanel-username> -w"
  CP_TOKEN="$(security find-generic-password -s "$KEYCHAIN_SERVICE" -w 2>/dev/null)" ||
    die "No cPanel API token in the Keychain. Create one in cPanel > Security > Manage API Tokens, then run:
    $setup"
  CP_USER="${CPANEL_USER:-$(security find-generic-password -s "$KEYCHAIN_SERVICE" 2>/dev/null |
    sed -n 's/^ *"acct"<blob>="\(.*\)"$/\1/p')}"
  [ -n "$CP_USER" ] || die "The Keychain entry has no account name. Set CPANEL_USER, or store it again:
    $setup"
  case "$CP_USER$CP_TOKEN" in *[\"\\[:space:]]*) die "The cPanel username or token holds a quote, backslash or space." ;; esac
}

# The host's firewall (Imunify360) answers clients it takes for bots with a "One moment,
# please..." browser check instead of the real response, on every web port, 2083 included. curl
# cannot pass it, so say what happened instead of reporting a broken site. Seen on 2026-11-19
# for plain curl requests to the site, from two different networks.
is_challenge() { grep -q -e 'wsidchk' -e '<title>One moment, please' "$1" 2>/dev/null; }
CHALLENGE_HELP="The host answered with its bot check (\"One moment, please...\") instead of the real response.
  Its firewall (Imunify360) is challenging this request. Open https://${DOMAIN}/ in a browser on this
  network, let the check finish, and run this again. If it still happens, ask Hostever to whitelist
  your IP address, or to turn the check off for the cPanel API port (2083)."

# curl reads the Authorization header from stdin, so the token never shows up in `ps`.
# Usage: api <output-file> <curl args…>   → prints the HTTP status
api() {
  local out="$1" code rc=0
  shift
  code="$(printf 'header = "Authorization: cpanel %s:%s"\n' "$CP_USER" "$CP_TOKEN" |
    curl --config - -sS --max-time 300 -o "$out" -w '%{http_code}' "$@")" || rc=$?
  case "$rc" in
    0) ;;
    51 | 60) die "The certificate on ${HOST}:2083 does not match. Set CPANEL_HOST to the server's own name (cPanel shows it under Server Information) and run again." ;;
    *) die "curl could not reach ${HOST}:2083 (curl exit $rc)." ;;
  esac
  is_challenge "$out" && die "$CHALLENGE_HELP"
  case "$code" in
    200) ;;
    401 | 403) die "cPanel refused the token (HTTP $code). Check the username and token in the Keychain entry '${KEYCHAIN_SERVICE}'." ;;
    *) die "cPanel answered HTTP $code: $(head -c 300 "$out")" ;;
  esac
}

# Fail unless the API response says every file was stored. $1 = number of files sent.
check_upload() {
  node -e '
    const fs = require("fs");
    const raw = fs.readFileSync(process.argv[1], "utf8");
    let j;
    try { j = JSON.parse(raw); } catch { console.error("  not JSON: " + raw.slice(0, 300)); process.exit(1); }
    const r = j.result ?? j;
    const uploads = r.data?.uploads ?? [];
    const failed = uploads.filter((u) => Number(u.status) !== 1);
    const problems = [...(r.errors ?? []), ...failed.map((u) => `${u.file}: ${u.reason}`)];
    if (Number(r.status) !== 1) problems.push("the API reported status " + r.status);
    if (uploads.length !== Number(process.argv[2])) problems.push(`sent ${process.argv[2]} files, the server reported ${uploads.length}`);
    if (problems.length) { for (const p of problems) console.error("  " + p); process.exit(1); }
    for (const w of r.warnings ?? []) console.error("  warning: " + w);
  ' "$RESP" "$1"
}

# Usage: upload_batch <remote dir> <local dir> <file name>…
upload_batch() {
  local remote="$1" local_dir="$2" i=0 f
  shift 2
  local form=()
  for f in "$@"; do
    form+=(-F "file-$i=@$f")
    i=$((i + 1))
  done
  (cd "$local_dir" && api "$RESP" --url-query "dir=$remote" --url-query "overwrite=1" "${form[@]}" "$API/Fileman/upload_files") >/dev/null
  check_upload "$#" || die "Upload to $remote failed. Nothing was deleted; fix the cause and run again."
}

# ── The zip ────────────────────────────────────────────────────────────────────────────────
unpack() {
  [ -f "$ZIP" ] || die "No zip at $ZIP. Run 'npm run zip' first."
  mkdir -p "$SRC"
  unzip -q "$ZIP" -d "$SRC"
  [ -f "$SRC/index.html" ] || die "$ZIP has no index.html at its root: not a site zip."
  [ -f "$SRC/.htaccess" ] || die "$ZIP has no .htaccess: it was not made by 'npm run zip'."
  # The API rejects these characters in a file name, and curl -F gives ; and , a meaning.
  local bad
  bad="$(cd "$SRC" && find . -type f \( -name '*,*' -o -name '*;*' -o -name '*`*' -o -name '*"*' \))"
  [ -z "$bad" ] || die "File names the cPanel API cannot take (, ; \` or \"):
$bad"
}

# Print the files of one directory that belong to a pass, NUL-separated.
#   assets = everything but HTML and .htaccess · html = HTML · htaccess = .htaccess
files_in() {
  local dir="$1" pass="$2"
  case "$pass" in
    assets) (cd "$dir" && find . -maxdepth 1 -type f ! -name '*.html' ! -name .htaccess -print0 | sort -z) ;;
    html) (cd "$dir" && find . -maxdepth 1 -type f -name '*.html' -print0 | sort -z) ;;
    htaccess) (cd "$dir" && find . -maxdepth 1 -type f -name .htaccess -print0) ;;
  esac
}

# Walk every directory of the unpacked site for one pass. With "list" as $2 it only prints.
SENT=0
walk() {
  local pass="$1" action="${2:-send}" d rel remote f n i
  while IFS= read -r -d '' d; do
    rel="${d#.}"
    rel="${rel#/}"
    remote="$REMOTE_ROOT${rel:+/$rel}"
    local files=()
    while IFS= read -r -d '' f; do files+=("${f#./}"); done < <(files_in "$SRC/$rel" "$pass")
    n=${#files[@]}
    [ "$n" -gt 0 ] || continue
    printf '  %-9s %3d  %s\n' "$pass" "$n" "$remote/"
    SENT=$((SENT + n))
    [ "$action" = send ] || continue
    i=0
    while [ "$i" -lt "$n" ]; do
      upload_batch "$remote" "$SRC/$rel" "${files[@]:i:BATCH}"
      i=$((i + BATCH))
    done
  done < <(cd "$SRC" && find . -type d -print0 | sort -z)
}

# ── The live site ──────────────────────────────────────────────────────────────────────────
verify() {
  local failed=0 got
  ok() { echo "  ✓ $*"; }
  bad() { echo "  ✗ $*"; failed=1; }

  # The cache-buster keeps a proxy from answering with yesterday's page.
  curl -sS --max-time 30 "https://${DOMAIN}/?v=$(date +%s)" -o "$WORK/live.html" || true
  if is_challenge "$WORK/live.html"; then
    echo "  ! Cannot check the live site from this machine."
    echo "  $CHALLENGE_HELP"
    return 2
  fi
  if cmp -s "$WORK/live.html" "$SRC/index.html"; then
    ok "https://${DOMAIN}/ serves the home page that was uploaded"
  else
    bad "https://${DOMAIN}/ does not serve the home page that was uploaded"
  fi

  got="$(curl -sS --max-time 30 -o /dev/null -w '%{http_code}' "https://${DOMAIN}/sitemap-index.xml" || true)"
  if [ "$got" = 200 ]; then ok "/sitemap-index.xml → 200"; else bad "/sitemap-index.xml → $got, expected 200"; fi

  if [ -f "$SRC/cv.pdf" ]; then
    got="$(curl -sS --max-time 30 -o /dev/null -w '%{http_code}' "https://${DOMAIN}/cv.pdf" || true)"
    if [ "$got" = 200 ]; then ok "/cv.pdf → 200 (the zip ships the CV)"; else bad "/cv.pdf → $got, expected 200"; fi
  else
    got="$(curl -sS --max-time 30 -o /dev/null -w '%{http_code}' "https://${DOMAIN}/cv.pdf" || true)"
    if [ "$got" = 410 ]; then ok "/cv.pdf → 410 Gone (the CV is unpublished)"; else bad "/cv.pdf → $got, expected 410"; fi
  fi

  got="$(curl -sS --max-time 30 -o /dev/null -w '%{http_code} %{redirect_url}' "http://${DOMAIN}/" || true)"
  if [ "$got" = "301 https://${DOMAIN}/" ]; then ok "http:// → 301 https://${DOMAIN}/"; else bad "http://${DOMAIN}/ → $got, expected 301 https://${DOMAIN}/"; fi

  # A warning only: it needs www to resolve and to hold a certificate.
  got="$(curl -sS --max-time 30 -o /dev/null -w '%{http_code} %{redirect_url}' "https://www.${DOMAIN}/" 2>/dev/null || true)"
  if [ "$got" = "301 https://${DOMAIN}/" ]; then ok "www → 301 https://${DOMAIN}/"; else echo "  ! https://www.${DOMAIN}/ → ${got:-no answer} (warning: expected 301 https://${DOMAIN}/)"; fi

  return "$failed"
}

# ── Modes ──────────────────────────────────────────────────────────────────────────────────
case "$MODE" in
  dry-run)
    unpack
    echo "▶ Dry run: $ZIP → ${HOST}:${REMOTE_ROOT}/ (nothing is sent)"
    walk assets list
    walk html list
    walk htaccess list
    echo "✓ $SENT files, $(du -sh "$SRC" | awk '{print $1}') unpacked. Upload order: assets, HTML, .htaccess."
    ;;

  check)
    load_credentials
    echo "▶ Checking the token against ${HOST}:2083…"
    api "$RESP" --url-query "dir=$REMOTE_ROOT" --url-query "types=dir" "$API/Fileman/list_files" >/dev/null
    node -e '
      const j = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
      const r = j.result ?? j;
      if (Number(r.status) !== 1) { console.error("  " + (r.errors ?? ["the API reported status " + r.status]).join("\n  ")); process.exit(1); }
    ' "$RESP" || die "The server answered, but the read-only test call (Fileman/list_files on ${REMOTE_ROOT}/) reported the error above."
    echo "✓ Signed in as ${CP_USER}; ${REMOTE_ROOT}/ exists."
    ;;

  probe)
    load_credentials
    PROBE_DIR="tmp/devops-probe/a/b"
    mkdir -p "$WORK/probe"
    date -u +%Y-%m-%dT%H:%M:%SZ > "$WORK/probe/probe.txt"
    echo "probe" > "$WORK/probe/.probe"
    echo "▶ Probe: two files (one a dotfile) → ~/${PROBE_DIR}/ on ${HOST}, twice…"
    upload_batch "$PROBE_DIR" "$WORK/probe" probe.txt .probe
    echo "  ✓ first upload: nested folder created, both files stored"
    upload_batch "$PROBE_DIR" "$WORK/probe" probe.txt .probe
    echo "  ✓ second upload: both files overwritten"
    echo "✓ The upload call works. The two probe files stay in ~/${PROBE_DIR}/ (outside the site); delete them in File Manager whenever."
    ;;

  verify)
    unpack
    echo "▶ Checking https://${DOMAIN}/ against ${ZIP}…"
    rc=0
    verify || rc=$?
    case "$rc" in
      0) echo "✓ The live site matches the zip." ;;
      2) die "Not checked: the host's bot check is in the way." ;;
      *) die "The live site does not match the zip." ;;
    esac
    ;;

  upload)
    unpack
    load_credentials
    echo "▶ Uploading $ZIP → ${HOST}:${REMOTE_ROOT}/ (assets, then HTML, then .htaccess)…"
    walk assets
    walk html
    walk htaccess
    echo "✓ Uploaded $SENT files."
    echo "▶ Checking https://${DOMAIN}/…"
    rc=0
    verify || rc=$?
    case "$rc" in
      0) echo "✓ Live: https://${DOMAIN}/" ;;
      2) die "Uploaded, but NOT verified: the host's bot check is in the way. Run 'npm run publish:cpanel -- --verify' once it clears." ;;
      *) die "Uploaded, but the live site failed a check (above)." ;;
    esac
    ;;
esac
