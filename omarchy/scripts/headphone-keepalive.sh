#!/usr/bin/bash
set -euo pipefail

/usr/bin/speaker-test -t sine -f 20 -X -c 2 -l 0 -S 1 &
speaker_pid=$!

cleanup() {
  kill "$speaker_pid" 2>/dev/null || true
  wait "$speaker_pid" 2>/dev/null || true
}
trap cleanup EXIT

for _ in {1..50}; do
  sink_input_id=$(
    /usr/bin/pactl list sink-inputs |
      /usr/bin/awk '
        /^Sink Input #[0-9]+/ {
          id = $3
          sub("#", "", id)
        }
        index($0, "application.name = \"PipeWire ALSA [speaker-test]\"") {
          print id
          exit
        }
      '
  )

  if [[ -n "$sink_input_id" ]]; then
    /usr/bin/pactl set-sink-input-volume "$sink_input_id" 1%
    wait "$speaker_pid"
    exit $?
  fi

  if ! kill -0 "$speaker_pid" 2>/dev/null; then
    wait "$speaker_pid"
    exit $?
  fi

  /usr/bin/sleep 0.1
done

echo "Could not find the headphone keepalive stream in PipeWire" >&2
exit 1
