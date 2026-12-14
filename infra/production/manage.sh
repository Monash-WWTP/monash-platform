#!/usr/bin/env bash
# Operate the single-server deployment. Run as root on the server.
#   init                     create missing private secrets and the storage certificate
#   domains API ACCOUNTS WEB set public hostnames (no https://)
#   up                       start everything and provision identity (safe to repeat)
#   import DIRECTORY         import a reviewed public monitoring snapshot
#   plants CODE...           add simulation plants with labelled demo assumptions
#   grant ACCOUNT_ID APPROVER CAPABILITY...  set a verified account's permissions
#   check                    verify health and report placeholder settings
set -euo pipefail
umask 077
export MONASH_HOME=${MONASH_HOME:-/srv/monash}
HERE=$(cd "$(dirname "$0")" && pwd)
ENV=$MONASH_HOME/.env
cd "$MONASH_HOME"
dc() { docker compose --env-file "$ENV" "$@"; }
put() { # replace or append KEY VALUE without exposing it in process arguments
  local key=$1 value=$2 tmp; tmp=$(mktemp "$MONASH_HOME/.env.XXXXXX")
  { grep -v "^$key=" "$ENV" || true; printf '%s=%s\n' "$key" "$value"; } > "$tmp"; mv "$tmp" "$ENV"
}
default() { grep -q "^$1=" "$ENV" || put "$1" "$2"; }
value() { sed -n "s/^$1=//p" "$ENV"; }

domains() {
  local host; for host in "$@"; do
    [[ $host =~ ^[a-z0-9.-]+\.[a-z0-9-]+$ ]] || { echo "Not a hostname: $host" >&2; exit 2; }; done
  put API_DOMAIN "$1"; put IDENTITY_DOMAIN "$2"; put WEB_ORIGIN "https://$3"
  put OIDC_CALLBACK_URL "https://$3/api/v1/auth/callback"; put OIDC_ISSUER "https://$2/"
  put OIDC_DISCOVERY_URL "https://$2/application/o/monash-web/.well-known/openid-configuration"
  put OIDC_JWKS_URL "https://$2/application/o/monash-web/jwks/"
}

# script NAME [docker options] -- [script arguments]: run a repository script in the API image
script() {
  local name=$1 options=(); shift
  while [ "$1" != -- ]; do options+=("$1"); shift; done; shift
  dc run --rm --no-deps -T --user 0 -v "$HERE/../../scripts:/workspace/scripts:ro" "${options[@]}" \
    --entrypoint /workspace/.venv/bin/python api "scripts/$name" "$@" </dev/null
}

case ${1:-} in
init)
  touch "$ENV"
  for key in APP_DB_PASSWORD IDENTITY_DB_PASSWORD IDENTITY_SECRET IDENTITY_EVENT_SECRET \
             OIDC_CLIENT_SECRET STORAGE_SECRET_KEY IDENTITY_ADMIN_PASSWORD; do
    default "$key" "$(openssl rand -hex 32)"; done
  default STORAGE_ACCESS_KEY "GK$(openssl rand -hex 12)"
  default STORAGE_BUCKET citizen-photos; default STORAGE_REGION garage
  put STORAGE_ENDPOINT https://storage.internal:8443
  default IDENTITY_ADMIN_EMAIL admin@pending.invalid
  default ACCOUNT_SETTINGS_ENABLED true
  default COMPOSE_PROJECT_NAME monash-production
  put MONASH_HOME "$MONASH_HOME"
  put COMPOSE_FILE "$HERE/compose.yaml:$HERE/server.compose.yaml"
  grep -q '^API_DOMAIN=' "$ENV" || domains api.pending.invalid accounts.pending.invalid water.pending.invalid
  default SMTP_HOST mail.pending.invalid; default SMTP_PORT 587; default SMTP_USERNAME pending
  default SMTP_PASSWORD pending; default SMTP_FROM accounts@pending.invalid
  [ -f garage.toml ] || sed "s/GENERATED_BY_STAGING/$(openssl rand -hex 32)/" \
    "$HERE/../staging/garage.toml" > garage.toml
  if [ ! -f certs/ca.crt ]; then
    mkdir -p certs; cd certs
    openssl req -x509 -newkey rsa:3072 -nodes -days 3650 -subj '/CN=Monash private storage CA' \
      -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign' \
      -keyout ca.key -out ca.crt 2>/dev/null
    openssl req -newkey rsa:3072 -nodes -subj '/CN=storage.internal' -keyout storage.key -out storage.csr 2>/dev/null
    openssl x509 -req -in storage.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 3640 -out storage.crt \
      -extfile <(echo 'subjectAltName=DNS:storage.internal') 2>/dev/null
    # The CA signs nothing else: discard its key. The API (uid 10001) reads ca.crt.
    rm ca.key storage.csr ca.srl; chmod 644 ca.crt; cd ..
  fi ;;
domains) [ $# = 4 ] || { echo "usage: manage.sh domains API ACCOUNTS WEB" >&2; exit 2; }
  domains "${@:2}" ;;
up)
  dc config --quiet
  dc up -d --wait database identity-db </dev/null
  dc up -d --wait storage identity-server identity-worker </dev/null
  # Never request certificates or open ports for placeholder hostnames.
  if [[ $(value API_DOMAIN) == *.invalid ]]; then echo "Placeholder domains: staying private, web proxy not started."
  else dc up -d --wait caddy </dev/null; fi
  # Default flows arrive from authentik blueprints shortly after first start.
  for attempt in $(seq 1 30); do
    if dc exec -T identity-server ak shell -c 'exec(open("/monash-brand/bootstrap.py").read())' \
        </dev/null >"$MONASH_HOME/bootstrap.log" 2>&1 \
        && grep -q 'OIDC providers and verified registration configured' "$MONASH_HOME/bootstrap.log" \
        && ! grep -q '^Traceback' "$MONASH_HOME/bootstrap.log"; then break; fi
    [ "$attempt" = 30 ] && { tail -20 "$MONASH_HOME/bootstrap.log" >&2; exit 1; }
    sleep 10
  done
  dc up -d api </dev/null ;;
import)
  script migrate_platform.py -v "$(realpath "$2"):/snapshot:ro" -- --public-snapshot /snapshot --reuse-identical ;;
plants)
  script configure_demo_plants.py -- $(printf -- '--station %q ' "${@:2}") ;;
grant)
  [ $# -ge 4 ] || { echo "usage: manage.sh grant ACCOUNT_ID APPROVER CAPABILITY..." >&2; exit 2; }
  args=(); for capability in "${@:4}"; do args+=(--capability "$capability"); done
  script administer_account.py -- --account-id "$2" --administrator "$3" \
    --reason 'Approved server-side permission grant' "${args[@]}" ;;
check)
  dc ps -a --format 'table {{.Service}}\t{{.Status}}' </dev/null
  dc exec -T api /workspace/.venv/bin/python -c 'import urllib.request as u
for p in ("health","ready"):
    try: r=u.urlopen("http://localhost:8000/api/v1/"+p,timeout=20); print(p, r.status, r.read().decode())
    except Exception as e: print(p, e)' </dev/null
  echo "Still placeholder:"; sed -n 's/=.*pending.*//p' "$ENV" ;;
*) sed -n '2,10p' "$0"; exit 2 ;;
esac
