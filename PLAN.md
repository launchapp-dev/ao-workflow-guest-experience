# Guest Experience — Agent Context

## What This Project Is

An automated guest experience pipeline for a boutique hotel group operating 3 properties (urban luxury, coastal resort, mountain lodge). The system manages the full guest lifecycle: pre-arrival profiling from booking data and stay history, personalized room assignment and amenity preparation, welcome message generation, during-stay service coordination and issue resolution, post-stay feedback collection and analysis, and loyalty program management via a persistent guest knowledge graph.

Hospitality is fundamentally about personalization at scale. A great hotel remembers that you prefer a high floor, need extra pillows, drink oat milk, and had a noise complaint last visit. This pipeline demonstrates AO maintaining persistent guest knowledge across stays and coordinating real-time service delivery — proving AO handles relationship-driven workflows, not just data processing.

## Data Model — What's in Each File

| File | What It Contains | Who Reads It | Who Writes It |
|---|---|---|---|
| `config/properties.yaml` | Hotel properties: name, location, room inventory (types, floor, view, features), amenity catalog, restaurant hours | All agents | Never modified (static reference) |
| `config/room-types.yaml` | Room type definitions: standard, deluxe, suite, penthouse — with features, capacity, base rate, amenities included | room-assigner, concierge | Never modified (static reference) |
| `config/service-catalog.yaml` | Available services: spa treatments, dining reservations, transport, tours, special requests — with availability windows and lead times | concierge, service-coordinator | Never modified (static reference) |
| `config/loyalty-tiers.yaml` | Loyalty program structure: tiers (bronze, silver, gold, platinum), qualification criteria, perks per tier, upgrade rules | loyalty-manager, concierge | Never modified (static reference) |
| `config/survey-templates.yaml` | Post-stay survey templates: questions by category (room, service, dining, facilities, overall), rating scales, open-text prompts | survey-analyst | Never modified (static reference) |
| `data/bookings/` | Individual booking files (BK-YYYY-NNN.json): guest ID, property, dates, room type requested, special requests, occasion notes, rate code | profiler, room-assigner | Ingest script (new bookings) |
| `data/guest-profiles/` | Guest profile files (GUEST-NNN.json): name, contact, preferences (room, dietary, pillow, temperature), stay history, loyalty tier, notes, flags | All agents | profiler (creates/updates), loyalty-manager (tier updates) |
| `data/room-assignments/` | Assignment files per date (YYYY-MM-DD.json): mapping of booking → room number, upgrade flag, prep instructions | room-assigner, concierge | room-assigner |
| `data/welcome-packages/` | Per-booking welcome files: personalized welcome letter, amenity selection, local recommendations, itinerary suggestions | concierge | concierge |
| `data/service-log.json` | Running log of during-stay service requests: guest, request type, timestamp, assigned-to, status, resolution, satisfaction | service-coordinator, survey-analyst | service-coordinator |
| `data/incidents/` | Incident reports (INC-YYYY-NNN.json): guest, issue category, severity, description, resolution steps, compensation offered, outcome | service-coordinator, survey-analyst | service-coordinator |
| `data/surveys/` | Completed survey responses (SRV-YYYY-NNN.json): guest, stay dates, ratings by category, open-text feedback, NPS score | survey-analyst, loyalty-manager | survey-analyst (processes responses) |
| `data/feedback-analysis/` | Weekly/monthly analysis reports: sentiment trends, category scores, recurring issues, improvement recommendations | Management reference | survey-analyst |
| `reports/` | Generated reports: daily arrivals briefing, weekly satisfaction summary, monthly loyalty report | Management reference | Various agents |

## Domain Terminology

**RevPAR (Revenue Per Available Room)** — Key hotel metric. Total room revenue divided by total available rooms. Personalization drives repeat bookings which drives RevPAR.

**NPS (Net Promoter Score)** — Guest satisfaction metric (-100 to +100). Promoters (9-10) minus Detractors (0-6). Hotels aim for NPS > 50.

**ADR (Average Daily Rate)** — Average revenue per occupied room. Upgrades and upsells increase ADR.

**Loyalty Tier** — Guest classification based on stay frequency and spend: Bronze (1-4 stays/year), Silver (5-9), Gold (10-19), Platinum (20+). Higher tiers get better perks and priority.

**Turn** — The process of preparing a room between guests: cleaning, restocking, personalizing amenities based on incoming guest's profile.

**Comp** — Complimentary service offered as service recovery when something goes wrong. E.g., complimentary spa treatment after a noise complaint.

**PMS (Property Management System)** — The hotel's core system of record. In this pipeline, the filesystem-based data model simulates PMS functions.

**Guest Recovery** — The process of turning a negative experience into a positive one through proactive service intervention. The goal is to catch issues before checkout.

**Preference Inference** — Deriving unstated preferences from behavior patterns. E.g., a guest who always orders room service breakfast probably prefers late checkout.

## Key Invariants Agents Must Respect

1. **Privacy first**: Guest profile data is sensitive. Never include personal details in reports beyond first name and loyalty tier. Full profiles stay in `data/guest-profiles/`.

2. **Preference continuity**: Once a preference is recorded in a guest profile, it persists across all future stays unless the guest explicitly changes it. Never overwrite preferences — merge and annotate.

3. **Upgrade fairness**: Room upgrades follow strict priority: loyalty tier first (platinum > gold > silver > bronze), then occasion (honeymoon, birthday, anniversary), then length of stay. Never upgrade a bronze guest over a gold guest.

4. **Service recovery SLA**: Any complaint or negative incident must trigger a recovery action within 2 hours during operating hours (7am-11pm). Escalate to duty manager if unresolved within 4 hours.

5. **Survey timing**: Post-stay surveys go out exactly 24 hours after checkout. Never send during a stay. Never send more than one survey per stay.

6. **Loyalty tier changes**: Tier upgrades take effect immediately. Tier downgrades only happen at annual review (never mid-stay). Always notify the guest of tier changes.

7. **Welcome personalization minimum**: Every welcome package must include at minimum: personalized greeting (using guest name), one preference-based amenity, and one property-specific local recommendation. Generic packages are never acceptable.

8. **Incident documentation**: Every service incident must be logged with: timestamp, category, severity, resolution, and guest satisfaction outcome. Undocumented incidents are compliance violations.

## Agents

| Agent | Model | Role |
|---|---|---|
| **profiler** | claude-sonnet-4-6 | Guest intelligence — builds and maintains guest profiles from booking data, past stays, and preference signals. Infers unstated preferences from patterns. Uses sequential-thinking for complex preference inference. |
| **room-assigner** | claude-haiku-4-5 | Operations — assigns rooms based on guest preferences, loyalty tier, availability, and property constraints. Handles upgrade logic and room-prep instructions. |
| **concierge** | claude-opus-4-6 | Creative brain — generates personalized welcome messages, amenity selections, and local recommendations. Crafts the guest-facing experience. Uses memory MCP to recall cross-stay context. |
| **service-coordinator** | claude-sonnet-4-6 | Real-time ops — manages during-stay service requests, triages incidents by severity, coordinates resolution, triggers recovery actions for negative experiences. |
| **survey-analyst** | claude-haiku-4-5 | Analytics — processes post-stay survey responses, performs sentiment analysis, identifies trends, generates improvement recommendations. |
| **loyalty-manager** | claude-sonnet-4-6 | Relationship management — maintains loyalty tiers, calculates qualification status, updates guest profiles with tier changes, generates loyalty reports. Uses memory MCP for the persistent guest knowledge graph. |

## Workflows

### 1. `daily-arrivals` (scheduled: daily at 06:00)
Process today's arriving guests — build/update profiles, assign rooms, generate welcome packages.

**Phases:**
1. `ingest-bookings` (command) — Scan `data/bookings/` for today's arrivals, validate booking data, output arrival manifest.
2. `build-profiles` (agent: profiler) — For each arriving guest, load or create guest profile. Cross-reference with stay history. Infer preferences from patterns. Update profiles in `data/guest-profiles/`.
3. `assign-rooms` (agent: room-assigner) — Assign specific rooms to each booking based on: guest preferences, loyalty tier (upgrade eligibility), room availability, special requests. Write assignments to `data/room-assignments/YYYY-MM-DD.json`.
4. `review-assignments` (agent: room-assigner, decision) — Review all assignments for conflicts, fairness, and completeness. Verdict: `approved` (all assignments valid), `rework` (conflicts or missing data — reassign), `escalate` (overbooking or unresolvable constraint).
5. `generate-welcome` (agent: concierge) — For each arriving guest, create personalized welcome package: welcome letter, amenity selection (dietary, pillow, minibar), local recommendations, activity suggestions based on occasion/preferences. Write to `data/welcome-packages/`.

### 2. `service-request` (on-demand, triggered by during-stay service needs)
Handle guest service requests and incidents during their stay.

**Phases:**
1. `triage-request` (agent: service-coordinator) — Classify the service request: routine (dining, spa, transport) vs. complaint vs. urgent (safety, health, major service failure). Log to `data/service-log.json`.
2. `assess-severity` (agent: service-coordinator, decision) — Determine priority and response. Verdict: `routine` (standard fulfillment), `priority` (loyalty-tier-appropriate expedited service), `recovery` (negative experience requiring service recovery), `escalate` (duty manager intervention needed).
3. `resolve-service` (agent: service-coordinator) — Execute resolution: fulfill request, coordinate recovery action (comp offer, room change, personal apology), update service log with outcome.
4. `follow-up` (agent: concierge) — For recovery cases, generate a personalized follow-up message. Check if additional compensation or gesture is appropriate based on guest tier and incident severity.

### 3. `post-stay-feedback` (scheduled: daily at 10:00)
Process feedback for guests who checked out yesterday.

**Phases:**
1. `send-surveys` (command) — Identify guests who checked out 24 hours ago, generate personalized survey links, log survey dispatch.
2. `analyze-responses` (agent: survey-analyst) — Process returned survey responses: calculate NPS, categorize feedback by theme (room, service, dining, facilities), identify sentiment in open-text responses. Write analysis to `data/surveys/`.
3. `assess-satisfaction` (agent: survey-analyst, decision) — Evaluate overall satisfaction. Verdict: `delighted` (NPS 9-10, flag for loyalty upgrade consideration), `satisfied` (NPS 7-8, standard follow-up), `at-risk` (NPS 5-6, targeted retention action), `escalate` (NPS 0-4, immediate outreach and service recovery review).
4. `update-profiles` (agent: profiler) — Update guest profiles with stay feedback, satisfaction scores, and any newly revealed preferences. Annotate any service issues for future stay awareness.

### 4. `weekly-satisfaction-review` (scheduled: every Monday at 08:00)
Aggregate feedback analysis and loyalty management.

**Phases:**
1. `aggregate-metrics` (command) — Calculate weekly KPIs: average NPS, satisfaction by category, incident count by severity, recovery success rate, loyalty tier distribution.
2. `analyze-trends` (agent: survey-analyst) — Identify week-over-week trends, recurring issues, standout performances, and at-risk guest segments. Use sequential-thinking for multi-factor analysis.
3. `update-loyalty` (agent: loyalty-manager) — Review guest qualification status, process tier changes (upgrades only mid-year), update guest profiles. Generate loyalty movement report.
4. `compile-report` (agent: concierge) — Generate the weekly guest satisfaction report: NPS dashboard, category breakdown, incident summary, loyalty movement, actionable recommendations.

## Phase Routing Summary

```
daily-arrivals:
  ingest-bookings → build-profiles → assign-rooms → review-assignments → generate-welcome
    review-assignments verdicts:
      approved → generate-welcome
      rework → assign-rooms (reassign with corrections)
      escalate → done (flag for manual intervention, overbooking)

service-request:
  triage-request → assess-severity → resolve-service → follow-up
    assess-severity verdicts:
      routine → resolve-service
      priority → resolve-service (with expedited flag)
      recovery → resolve-service (with compensation authority)
      escalate → done (duty manager takes over)

post-stay-feedback:
  send-surveys → analyze-responses → assess-satisfaction → update-profiles
    assess-satisfaction verdicts:
      delighted → update-profiles (flag for loyalty upgrade)
      satisfied → update-profiles (standard)
      at-risk → update-profiles (retention action needed)
      escalate → done (immediate outreach required)

weekly-satisfaction-review:
  aggregate-metrics → analyze-trends → update-loyalty → compile-report
```

## Supporting Files to Create

### Config files:
- `config/properties.yaml` — 3 properties with room inventory (urban: 120 rooms, coastal: 80 rooms, mountain: 45 rooms), amenity catalogs, operating hours
- `config/room-types.yaml` — Room type definitions with features, capacities, and amenity inclusions
- `config/service-catalog.yaml` — Available services with scheduling windows, lead times, and pricing
- `config/loyalty-tiers.yaml` — 4 tiers with qualification criteria, perks, upgrade/downgrade rules
- `config/survey-templates.yaml` — Survey question sets by category with rating scales

### Scripts:
- `scripts/ingest-bookings.sh` — Scan bookings directory for today's arrivals, validate, output manifest
- `scripts/send-surveys.sh` — Identify yesterday's checkouts, generate survey dispatch log
- `scripts/aggregate-metrics.sh` — Calculate weekly satisfaction KPIs from survey data

### Sample data:
- `data/bookings/BK-2026-001.json` through `BK-2026-012.json` — 12 sample bookings across 3 properties over the next 2 weeks, with varied guest types (first-time, returning, loyalty platinum, honeymoon couple, business traveler)
- `data/guest-profiles/GUEST-001.json` through `GUEST-008.json` — 8 guest profiles with varying history depths (new guest, 3rd visit, 15th visit platinum)
- `data/service-log.json` — Sample service log with 10 entries showing variety (routine, complaint, recovery)
- `data/room-assignments/` — Empty (generated by pipeline)
- `data/welcome-packages/` — Empty (generated by pipeline)
- `data/incidents/INC-2026-001.json` — 1 sample incident (noise complaint with recovery)
- `data/surveys/SRV-2026-001.json` through `SRV-2026-005.json` — 5 completed surveys with varied scores
- `data/feedback-analysis/` — Empty (generated by pipeline)
- `reports/` — Empty (generated by pipeline)

## MCP Servers Used

| Server | Purpose |
|---|---|
| `filesystem` | Read/write all config, data, guest profiles, and report files |
| `memory` | Persistent guest knowledge graph — stores cross-stay preferences, relationship context, and pattern data that agents reference across workflow runs |
| `sequential-thinking` | Complex preference inference (profiler), multi-factor satisfaction trend analysis (survey-analyst) |
