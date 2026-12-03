#!/bin/sh
# Records Blurr's on/off state, its processor use and the AirPods battery, as CSV.
# Usage: scripts/battery-log.sh [output.csv] [seconds between rows]; add "once" as a third argument for one row.
OUT=${1:-build/battery-log.csv}
EVERY=${2:-120}
mkdir -p "$(dirname "$OUT")"
[ -s "$OUT" ] || echo "time,blurr_running,blurr_on,blurr_cpu_percent,blurr_cpu_time,airpods_connected,left_percent,right_percent,case_percent" > "$OUT"

row() {
  pid=$(pgrep -x Blurr | head -1)
  running=no; cpu=0; used=0
  if [ -n "$pid" ]; then
    running=yes
    cpu=$(ps -o %cpu= -p "$pid" | tr -d ' ')
    used=$(ps -o time= -p "$pid" | tr -d ' ')
  fi
  on=$(defaults export io.github.vrdvcvn.blurr - 2>/dev/null | plutil -extract preferences raw -o - - 2>/dev/null | base64 -D 2>/dev/null |
       grep -o '"isOn":[a-z]*' | cut -d: -f2)
  case $on in true) on=yes ;; *) on=no ;; esac
  # Only devices listed under "Connected:" and named AirPods; device names are not recorded.
  pods=$(system_profiler SPBluetoothDataType 2>/dev/null | awk '
    /^      Connected:/ { connected = 1; next }
    /^      Not Connected:/ { connected = 0 }
    connected && /^          [^ ].*:$/ { pod = /AirPods/ }
    connected && pod && /Left Battery Level/ { sub(/.*: /, ""); gsub(/[^0-9]/, ""); l = $0 }
    connected && pod && /Right Battery Level/ { sub(/.*: /, ""); gsub(/[^0-9]/, ""); r = $0 }
    connected && pod && /Case Battery Level/ { sub(/.*: /, ""); gsub(/[^0-9]/, ""); c = $0 }
    connected && pod { seen = 1 }
    END { printf "%s,%s,%s,%s", (seen ? "yes" : "no"), l, r, c }')
  echo "$(date '+%Y-%m-%d %H:%M:%S'),$running,$on,$cpu,$used,$pods" >> "$OUT"
}

row
[ "$3" = once ] && exit 0
while sleep "$EVERY"; do row; done
