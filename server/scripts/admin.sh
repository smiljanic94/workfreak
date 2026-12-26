#!/usr/bin/env bash
# Upravljanje članovima sa svog računara.
#   export WORKFREAK_SERVER=https://<adresa-servera>
#   export WORKFREAK_ADMIN=<ADMIN_SECRET sa servera>
#   scripts/admin.sh pozovi "Mama"        novi pozivni kod (važi sedam dana, jednom)
#   scripts/admin.sh pozovi "Brat" 50     isto, sa ličnim dnevnim limitom
#   scripts/admin.sh spisak               članovi, potrošnja danas i ovog meseca, kodovi koji čekaju
#   scripts/admin.sh iskljuci 3           član broj 3 gubi pristup
#   scripts/admin.sh ukljuci 3            i vraća ga
#   scripts/admin.sh obrisi-clana 3       trajno briše člana broj 3 i sve što server zna o njemu
#   scripts/admin.sh prijave              ko je na sajtu ostavio email za poziv
#   scripts/admin.sh obrisi-prijavu 3     briše prijavu broj 3
set -euo pipefail

: "${WORKFREAK_SERVER:?Postavi WORKFREAK_SERVER na adresu servera}"
: "${WORKFREAK_ADMIN:?Postavi WORKFREAK_ADMIN na admin lozinku}"

call() {
  curl --silent --show-error --fail-with-body -X "$1" "${WORKFREAK_SERVER%/}$2" \
    -H "authorization: Bearer ${WORKFREAK_ADMIN}" -H "content-type: application/json" "${@:3}"
  echo
}

case "${1:-}" in
  pozovi)
    name="${2:?Navedi ime osobe}"
    if [[ -n "${3:-}" ]]; then
      body=$(printf '{"name":%s,"daily_limit":%d}' "$(printf '%s' "$name" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')" "$3")
    else
      body=$(printf '{"name":%s}' "$(printf '%s' "$name" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')")
    fi
    call POST /admin/invites --data "$body"
    ;;
  spisak) call GET /admin/members ;;
  iskljuci) call POST "/admin/members/${2:?Navedi broj člana}/disable" ;;
  ukljuci) call POST "/admin/members/${2:?Navedi broj člana}/enable" ;;
  obrisi-clana) call DELETE "/admin/members/${2:?Navedi broj člana}" ;;
  prijave) call GET /admin/waitlist ;;
  obrisi-prijavu) call DELETE "/admin/waitlist/${2:?Navedi broj prijave}" ;;
  *)
    sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
