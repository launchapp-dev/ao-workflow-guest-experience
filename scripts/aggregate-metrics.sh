#!/usr/bin/env bash
# aggregate-metrics.sh
# Calculates weekly KPIs from survey data and service logs
set -euo pipefail

# Calculate week number (ISO week)
YEAR=$(date +%Y)
WEEK=$(date +%V)
OUTPUT_FILE="reports/weekly-metrics-${YEAR}-W${WEEK}.json"

echo "Aggregating metrics for Week $WEEK, $YEAR..."

mkdir -p reports

python3 - <<PYEOF
import json
import os
from datetime import datetime, timedelta, date

year = $YEAR
week_num = $WEEK
output_file = "$OUTPUT_FILE"

# Calculate week start/end dates (Monday to Sunday)
jan4 = date(year, 1, 4)  # Jan 4 is always in week 1
week_start = jan4 + timedelta(weeks=week_num - 1, days=-jan4.weekday())
week_end = week_start + timedelta(days=6)

print(f"Week period: {week_start} to {week_end}")

# --- Aggregate survey data ---
surveys_dir = "data/surveys"
surveys = []
if os.path.exists(surveys_dir):
    for fname in os.listdir(surveys_dir):
        if not (fname.startswith("SRV-") and fname.endswith(".json")):
            continue
        try:
            with open(os.path.join(surveys_dir, fname)) as f:
                s = json.load(f)
            if s.get("status") == "analyzed" and s.get("analyzed_at"):
                analyzed_date = s["analyzed_at"][:10]
                if str(week_start) <= analyzed_date <= str(week_end):
                    surveys.append(s)
        except:
            pass

# NPS calculation
nps_scores = [s.get("nps_score") for s in surveys if s.get("nps_score") is not None]
promoters = sum(1 for s in nps_scores if s >= 9)
detractors = sum(1 for s in nps_scores if s <= 6)
passives = sum(1 for s in nps_scores if 7 <= s <= 8)
total_nps = len(nps_scores)
nps = round(((promoters - detractors) / total_nps * 100) if total_nps > 0 else 0, 1)

# Category scores
def avg_scores(surveys, category):
    scores = []
    for s in surveys:
        cats = s.get("category_scores") or {}
        if cat_score := cats.get(category):
            scores.append(cat_score)
    return round(sum(scores) / len(scores), 2) if scores else None

# --- Aggregate service log ---
service_log_path = "data/service-log.json"
incidents_dir = "data/incidents"

service_entries = []
if os.path.exists(service_log_path):
    try:
        with open(service_log_path) as f:
            log = json.load(f)
        entries = log if isinstance(log, list) else log.get("entries", [])
        for e in entries:
            ts = e.get("timestamp", "")[:10]
            if str(week_start) <= ts <= str(week_end):
                service_entries.append(e)
    except:
        pass

incidents = []
if os.path.exists(incidents_dir):
    for fname in os.listdir(incidents_dir):
        if fname.startswith("INC-") and fname.endswith(".json"):
            try:
                with open(os.path.join(incidents_dir, fname)) as f:
                    inc = json.load(f)
                inc_date = inc.get("created_at", "")[:10]
                if str(week_start) <= inc_date <= str(week_end):
                    incidents.append(inc)
            except:
                pass

# Incident breakdown by severity
incident_by_severity = {}
for inc in incidents:
    sev = inc.get("severity", "unknown")
    incident_by_severity[sev] = incident_by_severity.get(sev, 0) + 1

# Recovery success rate
recovery_incidents = [i for i in incidents if i.get("severity") in ["recovery", "complaint"]]
resolved = [i for i in recovery_incidents if i.get("status") == "resolved"]
recovery_rate = round(len(resolved) / len(recovery_incidents) * 100, 1) if recovery_incidents else None

metrics = {
    "generated_at": datetime.utcnow().isoformat() + "Z",
    "year": year,
    "week": week_num,
    "period": {"start": str(week_start), "end": str(week_end)},
    "nps": {
        "score": nps,
        "total_surveys": total_nps,
        "promoters": promoters,
        "passives": passives,
        "detractors": detractors
    },
    "category_scores": {
        "room": avg_scores(surveys, "room"),
        "service": avg_scores(surveys, "service"),
        "dining": avg_scores(surveys, "dining"),
        "facilities": avg_scores(surveys, "facilities"),
        "overall": avg_scores(surveys, "overall")
    },
    "service_metrics": {
        "total_requests": len(service_entries),
        "incidents_this_week": len(incidents),
        "incidents_by_severity": incident_by_severity,
        "recovery_rate_pct": recovery_rate
    }
}

with open(output_file, "w") as f:
    json.dump(metrics, f, indent=2)

print(f"Metrics written to {output_file}")
print(f"Surveys analyzed: {total_nps} | NPS: {nps}")
print(f"Incidents: {len(incidents)} | Recovery rate: {recovery_rate}%")
PYEOF

echo "Metrics aggregation complete."
