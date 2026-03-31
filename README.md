# Guest Experience Pipeline

Automated hospitality guest experience pipeline for a boutique hotel group — preference tracking, personalized room assignment, welcome package generation, real-time service coordination, and feedback-driven loyalty management across 3 properties.

## Workflow Diagram

```
┌─────────────────────────────────────────────────────────────────────┐
│                    DAILY ARRIVALS  (06:00 daily)                     │
│                                                                       │
│  ingest-bookings → build-profiles → assign-rooms → review-assignments│
│       (cmd)           (profiler)    (room-assigner) (room-assigner)  │
│                                          ↑               │           │
│                                          └── rework ──────┘           │
│                                                          │ approved   │
│                                                    generate-welcome   │
│                                                      (concierge)     │
└─────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────┐
│               SERVICE REQUEST  (on-demand trigger)                   │
│                                                                       │
│  triage-request → assess-severity ──────────────→ resolve-service    │
│ (service-coord)  (service-coord)  routine/priority  (service-coord)  │
│                       │                                   │          │
│                  recovery │                          follow-up       │
│                       │   │                          (concierge)     │
│                  escalate→done                                        │
└─────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────┐
│              POST-STAY FEEDBACK  (10:00 daily)                       │
│                                                                       │
│  send-surveys → analyze-responses → assess-satisfaction ──────────┐  │
│     (cmd)       (survey-analyst)    (survey-analyst)              │  │
│                                          │ delighted/satisfied/   │  │
│                                          │ at-risk               │  │
│                                    update-profiles-post-stay      │  │
│                                          (profiler)               │  │
│                                                    escalate → done │  │
└─────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────┐
│           WEEKLY SATISFACTION REVIEW  (Monday 08:00)                 │
│                                                                       │
│  aggregate-metrics → analyze-trends → update-loyalty → compile-report│
│       (cmd)          (survey-analyst) (loyalty-mgr)   (concierge)   │
└─────────────────────────────────────────────────────────────────────┘
```

## Quick Start

```bash
cd examples/guest-experience
ao daemon start

# Workflows run automatically on schedule, or trigger manually:
ao workflow run daily-arrivals
ao workflow run service-request   # For on-demand service requests
ao workflow run post-stay-feedback
ao workflow run weekly-satisfaction-review

# Watch live
ao daemon stream --pretty
```

## Agents

| Agent | Model | Role |
|---|---|---|
| **profiler** | claude-sonnet-4-6 | Builds and maintains guest profiles; infers preferences from stay patterns using sequential-thinking |
| **room-assigner** | claude-haiku-4-5 | Assigns rooms by loyalty tier, preferences, and availability; handles upgrade priority logic |
| **concierge** | claude-opus-4-6 | Generates personalized welcome packages and service recovery messages; maintains cross-stay relationship memory |
| **service-coordinator** | claude-sonnet-4-6 | Triages and resolves during-stay requests; manages service recovery with comp authority by tier |
| **survey-analyst** | claude-haiku-4-5 | Processes post-stay surveys, calculates NPS, identifies satisfaction trends with sequential-thinking |
| **loyalty-manager** | claude-sonnet-4-6 | Manages loyalty tier qualification, upgrades, milestone recognition, and relationship history |

## AO Features Demonstrated

- **Decision routing** — `review-assignments` verdict routes to `assign-rooms` (rework), `generate-welcome` (approved), or done (escalate)
- **Verdict-gated escalation** — `assess-severity` and `assess-satisfaction` route to `done` on critical issues, bypassing standard pipeline
- **Rework loops** — Room assignments loop back on conflicts, with `max_rework_attempts: 2`
- **Scheduled workflows** — 3 distinct cron schedules (daily arrivals, daily feedback, weekly review)
- **Mixed phase types** — Command phases for data ingestion/aggregation, agent phases for intelligence work, decision phases for routing
- **Multi-agent pipelines** — 6 specialized agents with distinct models (Opus for creative, Haiku for fast analytics, Sonnet for coordination)
- **Persistent memory** — `@modelcontextprotocol/server-memory` used for cross-workflow guest knowledge graph
- **Structured reasoning** — `@modelcontextprotocol/server-sequential-thinking` for complex preference inference and trend analysis

## Properties

| Property | Location | Rooms | Character |
|---|---|---|---|
| **The Meridian** | Chicago, IL | 120 | Urban luxury, business & culture |
| **Coastal Haven** | Malibu, CA | 80 | Coastal resort, romance & wellness |
| **Summit Lodge** | Aspen, CO | 45 | Mountain lodge, ski & adventure |

## Requirements

**No external API keys required** — this pipeline uses only filesystem MCP for data access and local scripts for computation.

**MCP Servers (auto-installed via npx):**
- `@modelcontextprotocol/server-filesystem` — read/write all guest data and reports
- `@modelcontextprotocol/server-memory` — persistent guest knowledge graph
- `@modelcontextprotocol/server-sequential-thinking` — complex reasoning chains

**System requirements:**
- Python 3 (for ingestion and aggregation scripts)
- Node.js + npx (for MCP servers)
- `ao daemon` running

## Data Model

```
data/
├── bookings/          BK-YYYY-NNN.json     Incoming reservations
├── guest-profiles/    GUEST-NNN.json       Rich guest profiles with preferences
├── room-assignments/  YYYY-MM-DD.json      Daily room assignment manifests
├── welcome-packages/  BK-YYYY-NNN.json     Personalized welcome content
├── service-log.json                        Running during-stay request log
├── incidents/         INC-YYYY-NNN.json    Service incidents with resolution
├── surveys/           SRV-YYYY-NNN.json    Post-stay survey responses
└── feedback-analysis/ analysis-YYYY-WNN.json  Weekly trend analysis

config/
├── properties.yaml        3 hotel properties with room inventory
├── room-types.yaml        Room type definitions and amenity inclusions
├── service-catalog.yaml   Available services with lead times and pricing
├── loyalty-tiers.yaml     Tier qualification, perks, and rules
└── survey-templates.yaml  Post-stay survey question sets

reports/
├── weekly-metrics-*.json      KPI aggregations
├── loyalty-movement-*.json    Weekly tier changes
└── satisfaction-report-*.md   GM-ready weekly report
```

## Hospitality Domain Concepts

- **NPS (Net Promoter Score)** — Guest satisfaction metric: Promoters (9-10) minus Detractors (0-6). Target: 65+
- **RevPAR** — Revenue per available room. Personalization drives repeat bookings which drives RevPAR
- **Service Recovery** — Turning a negative experience into a positive one through proactive intervention
- **Loyalty Tiers** — Bronze (1-4 stays), Silver (5-9), Gold (10-19), Platinum (20+ stays/year)
- **Preference Inference** — Deriving unstated preferences from behavioral patterns across stays
