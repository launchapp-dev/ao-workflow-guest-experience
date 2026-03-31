#!/usr/bin/env bash
# send-surveys.sh
# Identifies guests who checked out yesterday and generates survey dispatch log
set -euo pipefail

YESTERDAY=$(date -d "yesterday" +%Y-%m-%d 2>/dev/null || date -v-1d +%Y-%m-%d)
BOOKINGS_DIR="data/bookings"
SURVEYS_DIR="data/surveys"
DISPATCH_LOG="data/survey-dispatch-$(date +%Y-%m-%d).json"

echo "Finding checkouts from $YESTERDAY for survey dispatch..."

mkdir -p "$SURVEYS_DIR"

python3 - <<PYEOF
import json
import os
import hashlib
from datetime import datetime, date

yesterday = "$YESTERDAY"
bookings_dir = "$BOOKINGS_DIR"
surveys_dir = "$SURVEYS_DIR"
dispatch_log = "$DISPATCH_LOG"

# Load existing survey records to avoid duplicate sends
existing_survey_bookings = set()
if os.path.exists(surveys_dir):
    for f in os.listdir(surveys_dir):
        if f.startswith("SRV-") and f.endswith(".json"):
            try:
                with open(os.path.join(surveys_dir, f)) as sf:
                    s = json.load(sf)
                    existing_survey_bookings.add(s.get("booking_id"))
            except:
                pass

dispatches = []
skipped = []

for fname in os.listdir(bookings_dir):
    if not (fname.startswith("BK-") and fname.endswith(".json")):
        continue
    fpath = os.path.join(bookings_dir, fname)
    try:
        with open(fpath) as f:
            booking = json.load(f)
    except:
        continue

    booking_id = booking.get("booking_id")
    checkout = booking.get("check_out_date", "")

    if checkout != yesterday:
        continue

    if booking_id in existing_survey_bookings:
        skipped.append({"booking_id": booking_id, "reason": "survey_already_sent"})
        continue

    guest_id = booking.get("guest_id")
    property_id = booking.get("property")

    # Generate a unique survey token (not a real link — simulated)
    token = hashlib.sha256(f"{booking_id}-{guest_id}-{yesterday}".encode()).hexdigest()[:16]
    survey_url = f"https://surveys.boutiquehotels.com/s/{token}"

    # Create stub survey record
    survey_id = f"SRV-{datetime.now().year}-{len(os.listdir(surveys_dir)) + len(dispatches) + 1:03d}"
    survey_record = {
        "survey_id": survey_id,
        "booking_id": booking_id,
        "guest_id": guest_id,
        "property": property_id,
        "check_in_date": booking.get("check_in_date"),
        "check_out_date": checkout,
        "survey_sent_at": datetime.utcnow().isoformat() + "Z",
        "survey_url": survey_url,
        "status": "sent",
        "response": None,
        "nps_score": None,
        "category_scores": None,
        "analyzed_at": None
    }

    out_path = os.path.join(surveys_dir, f"{survey_id}.json")
    with open(out_path, "w") as f:
        json.dump(survey_record, f, indent=2)

    dispatches.append({
        "survey_id": survey_id,
        "booking_id": booking_id,
        "guest_id": guest_id,
        "property": property_id,
        "survey_url": survey_url,
        "dispatched_at": datetime.utcnow().isoformat() + "Z"
    })

dispatch_summary = {
    "generated_at": datetime.utcnow().isoformat() + "Z",
    "checkout_date": yesterday,
    "total_dispatched": len(dispatches),
    "total_skipped": len(skipped),
    "dispatches": dispatches,
    "skipped": skipped
}

with open(dispatch_log, "w") as f:
    json.dump(dispatch_summary, f, indent=2)

print(f"Survey dispatch complete.")
print(f"Dispatched: {len(dispatches)} surveys")
print(f"Skipped: {len(skipped)} (already sent)")
print(f"Log: {dispatch_log}")
PYEOF

echo "Survey send complete."
