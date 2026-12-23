#!/bin/sh
# The open test (the CTO, 2026-12-18): a build ships only if it shows its window within 5 s. 0.1.0 hung at launch
# (#1687). The window's renderer process is the sign: a hung start never creates one. Run as the user who would
# open it: in CI that is the fresh VM's own user. sh scripts/open-test.sh "path/to/viggoVet Connect.app"
set -eu
app=$1
stop() {
	# SIGKILL: the app stays in the tray on a plain quit, so a SIGTERM leaves it running and this never returns.
	pkill -KILL -f "$app/" || true
	while pgrep -f "$app/" >/dev/null; do sleep 0.1; done
}
if pgrep -f "$app/" >/dev/null; then
	echo "FAIL: the app is already running; quit it first" >&2
	exit 1
fi
open -n "$app"
t=0
until pgrep -f "$app/.*Helper \(Renderer\)" >/dev/null; do
	t=$((t + 1))
	if [ "$t" -gt 50 ]; then
		echo "FAIL: no window within 5 s" >&2
		stop
		exit 1
	fi
	sleep 0.1
done
echo "opened: window within $((t / 10)).$((t % 10)) s"
stop
