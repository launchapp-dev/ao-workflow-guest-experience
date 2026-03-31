#!/usr/bin/env bash
# ingest-bookings.sh
# Scans data/bookings/ for today's arriving guests and writes data/arrivals-today.json
set -euo pipefail

TODAY=$(date +%Y-%m-%d)
BOOKINGS_DIR="data/bookings"
OUTPUT_FILE="data/arrivals-today.json"

echo "Scanning for arrivals on $TODAY..."

arrivals=()
errors=()

for booking_file in "$BOOKINGS_DIR"/BK-*.json; do
  [ -f "$booking_file" ] || continue

  # Validate JSON
  if ! python3 -c "import json,sys; json.load(open('$booking_file'))" 2>/dev/null; then
    errors+=("INVALID_JSON: $booking_file")
    continue
  fi

  check_in=$(python3 -c "import json; d=json.load(open('$booking_file')); print(d.get('check_in_date',''))")
  if [ "$check_in" = "$TODAY" ]; then
    arrivals+=("$booking_file")
  fi
done

# Build manifest JSON
arrival_count=${#arrivals[@]}
echo "Found $arrival_count arrivals for $TODAY"

python3 - <<PYEOF
import json
import os

today = "$TODAY"
arrival_files = [$(printf '"%s",' "${arrivals[@]}" 2>/dev/null | sed 's/,$//')]
error_list = [$(printf '"%s",' "${errors[@]}" 2>/dev/null | sed 's/,$//')]

manifest = {
    "generated_at": __import__('datetime').datetime.utcnow().isoformat() + "Z",
    "arrival_date": today,
    "total_arrivals": len(arrival_files),
    "errors": error_list,
    "bookings": []
}

for fpath in arrival_files:
    with open(fpath) as f:
        booking = json.load(f)
    manifest["bookings"].append({
        "booking_id": booking.get("booking_id"),
        "guest_id": booking.get("guest_id"),
        "property": booking.get("property"),
        "check_in_date": booking.get("check_in_date"),
        "check_out_date": booking.get("check_out_date"),
        "room_type_requested": booking.get("room_type_requested"),
        "guests_count": booking.get("guests_count", 1),
        "special_requests": booking.get("special_requests", []),
        "occasion": booking.get("occasion"),
        "rate_code": booking.get("rate_code"),
        "booking_file": fpath
    })

with open("$OUTPUT_FILE", "w") as f:
    json.dump(manifest, f, indent=2)

print(f"Arrival manifest written to $OUTPUT_FILE")
print(f"Total bookings: {len(manifest['bookings'])}")
if error_list:
    print(f"Errors: {error_list}")
PYEOF

echo "Ingest complete."
