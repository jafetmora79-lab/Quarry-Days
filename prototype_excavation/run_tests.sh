#!/bin/sh
# Usage: ./run_tests.sh [smoke|trans|lift|mh|joints|ind|dig|econ|eng|verify|bench]...   (default: smoke)
# smoke = powered vehicle: boarding, driving, ramps, loading, tipping, conservation, save/reload. Headless, under 60 s.
# Run only the groups a change can affect; all of them only at major milestones. bench (performance) needs a window.
# HEADLESS=1 runs trans, dig, eng and verify without a window too (no screenshots), for servers and cloud sessions.
# verify checks what the last eng run saved. Each run has a timeout and appends its duration and result to test_durations.log.
cd "$(dirname "$0")" || exit 1
G="${GODOT:-$HOME/Documents/godot-voxel-4.3/editor/godot.windows.editor.x86_64.exe}"
failed=0
for t in "${@:-smoke}"; do
	head="--headless"
	case "$t" in
		smoke) args="--trans --motor"; limit=90 ;;
		trans) args="--trans"; limit=150; head="" ;;
		lift) args="--trans --lift"; limit=90 ;;
		joints) args="--trans --joints"; limit=200 ;;
		mh) args="--trans --mh"; limit=300
		;;
		ind) args="--trans --ind"; limit=300
		;;
		dig) args="--trans --dig"; limit=200; head="" ;;
		econ) args="--econ"; limit=200 ;;
		eng) args="--eng"; limit=200; head="" ;;
		verify) args="--eng --verify"; limit=120; head="" ;;
		bench) args="--bench"; limit=300; head="" ;;
		*) echo "unknown group: $t"; exit 2 ;;
	esac
	[ -n "$HEADLESS" ] && [ "$t" != bench ] && head="--headless"
	echo "== $t"
	log="$(mktemp)"
	start=$(date +%s)
	timeout "$limit" "$G" $head --path . --audio-driver Dummy -- $args > "$log" 2>&1
	code=$?
	secs=$(($(date +%s) - start))
	grep -E "^(FAIL|NOT RUN|TRANS|ECON|ENG)|SCRIPT ERROR" "$log"
	if [ "$code" = 124 ]; then result="TIMEOUT"
	elif grep -qE "SCRIPT ERROR|^FAIL|failed=[1-9]" "$log" || [ "$code" != 0 ]; then result="FAILED"
	elif [ "$t" = bench ]; then result="ran (read the numbers)"
	elif grep -qE "passed=[1-9]" "$log"; then result="passed"
	else result="NO RESULT"; fi
	[ "$t" = bench ] && grep -E "over_16_7|air_volume|ended_inside" "$log"
	case "$result" in passed|ran*) ;; *) failed=1 ;; esac
	echo "$t: $result in ${secs}s"
	echo "$(date +%F\ %T),$t,${secs},$result" >> test_durations.log
	rm -f "$log"
done
exit $failed
