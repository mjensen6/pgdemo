#!/usr/bin/env bash
# Image-only test: takes the course straight from the image, with no clone
# and no Compose, the way someone at work would:
#
#   podman run -it --rm -v pgdemo:/var/lib/postgresql <image>
#
# Uses its own volume, removed at the end. ENGINE=podman runs it on Podman.
# PGDEMO_IMAGE picks the image (default pgdemo:latest, built by the course test).
set -euo pipefail
engine=${ENGINE:-docker}
image=${PGDEMO_IMAGE:-pgdemo:latest}
vol=pgdemo-image-only-test
c=pgdemo-image-only-test
fail() { echo "FAIL: $*" >&2; exit 1; }
ok()   { echo "ok   $*"; }
cleanup() { "$engine" rm -f "$c" >/dev/null 2>&1 || true; "$engine" volume rm -f "$vol" >/dev/null 2>&1 || true; }
trap cleanup EXIT
cleanup
run() { "$engine" run --rm -v "$vol:/var/lib/postgresql" "$image" "$@"; }
state() { "$engine" run --rm -v "$vol:/var/lib/postgresql" --entrypoint sh "$image" \
  -c 'pg_controldata "$PGDATA" | sed -n "s/^Database cluster state: *//p"'; }

run help | grep -q 'one-minute lessons' || fail "help didn't print"
ok "help works with no database"

out=$(run 1 run 2>&1) || fail "lesson 1 didn't run: $out"
grep -q 'UPDATE 10000' <<<"$out" || fail "lesson 1's steps didn't run: $out"
ok "first run sets up the database and runs lesson 1"

[[ $(state) == "shut down" ]] || fail "the database wasn't shut down cleanly after the command"
ok "the database shuts down cleanly when the command ends"

run list | grep -E '◐ +1 ' >/dev/null || fail "lesson 1's progress didn't survive into the next run"
ok "progress is kept in the volume between runs"

run doctor >/dev/null || fail "doctor found a problem: $(run doctor 2>&1 | tail -20)"
ok "doctor passes"

# A stop while the course is open (podman stop, or the terminal closing).
"$engine" run -d -t --name "$c" -v "$vol:/var/lib/postgresql" "$image" >/dev/null
for _ in $(seq 60); do "$engine" exec "$c" pg_isready -q -h 127.0.0.1 2>/dev/null && break; sleep 1; done
sleep 2   # let the player open
"$engine" stop -t 20 "$c" >/dev/null
[[ $(state) == "shut down" ]] || fail "stopping the container didn't shut the database down cleanly"
ok "stopping the container shuts the database down cleanly"

echo "Image-only test passed."
