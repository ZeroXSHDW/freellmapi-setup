# FreeLLMAPI Routing Analysis: `profiles.routing_strategy` → Runtime Model Selection

**Author**: Agnes (M5 Pro local agent)  
**Date**: 2026-12-03  
**Container**: `freellmapi-freellmapi-1` · `@freellmapi/server v0.2.1` · SQLite `freeapi.db` (~13 MB)  
**Source files**: `router.js` (2351 lines), `scoring.js` (434 lines), `profiles.js` routes (603 lines), migration `20261111_000002_profile_routing_strategy.js`

---

## Executive Summary

`profiles.routing_strategy` is a **per-profile enum field** introduced in migration `20261111_000002` that determines which scoring/tiering algorithm the router invokes at request time. It controls every branch downstream of `effectiveRoutingStrategy()` and ultimately shapes which models appear in the fallback chain and in what rank.

**Current production state**: single profile `"Default"` (id = 1), `routing_strategy = NULL`. NULL resolves to `'priority'` via the default-case switch in `effectiveRoutingStrategy()`. 443 rows exist in `fallback_config`, so the priority ranking dominates actual dispatch decisions today.

---

## VALID_STRATEGIES (line ~108–109)

```
['priority', 'balanced', 'smartest', 'fastest', 'reliable', 'custom', 'decision']
```

| Strategy | What it changes | Key code path |
|---|---|---|
| `priority` | Fixed profile-model weight order; no scoring recompute | Lines 1700–1750 |
| `balanced` | Reliability × speed composite with headroom discount | Lines 1750–1850 |
| `smartest` | Quality-capacity weighted sort | Lines 1850–1900 |
| `fastest` | Latency-rank only | Lines 1900–1940 |
| `reliable` | reliability_score desc only | Lines 1940–1955 |
| `custom` | Uses `customWeights` JSON column | Lines 1955–1960 |
| `decision` | Defers to client context `routingStrategy` header/param (default `'balanced'`) | Lines 2340–2352 |

---

## Five-Step End-to-End Flow Diagram

### Step 1 · Profile Resolution & Strategy Selection

```
┌──────────────────────────────────────────────────────────────────────┐
│  CLIENT REQUEST                                                      │
│    { model_group_id?, routingStrategy?, ... }                        │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  getProfileChain(profile_id)                                         │
│    JOIN profile_models → models                                      │
│    UNION ALL fallback_config WHERE model_group_id                    │
│    Returns: Array<{ id, name, platform, model_id, key_id }>          │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  effectiveRoutingStrategy(profile, context)                          │
│    if strategy === 'decision':                                       │
│      ← context?.routingStrategy ?? 'balanced'                        │
│    else:                                                             │
│      ← profile.routing_strategy ?? 'priority'  (NULL guard)          │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Route into strategy switch                                        │
│    priority │ balanced │ smartest │ fastest │ reliable │ custom │…   │
└──────────────────────────────────────────────────────────────────────┘
```

**Relevant lines**: `router.js` 2334–2352 (`effectiveRoutingStrategy`); `routes/profiles.js` PATCH endpoint updates `routing_strategy` atomically.

**DB reality check**:
```sql
SELECT p.id, p.name, p.routing_strategy, COUNT(f.id) AS fallback_rows
FROM profiles p
LEFT JOIN fallback_config f ON f.profile_id = p.id
GROUP BY p.id;
-- Result: id=1, name='Default', routing_strategy=NULL, fallback_rows=443
```

---

### Step 2 · Effective Config Composition

```
┌──────────────────────────────────────────────────────────────────────┐
│  Merge layers (profile > weights > customWeights > strategy defaults) │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
     ┌─────────────────────┼─────────────────────┐
     ▼                     ▼                     ▼
┌──────────┐      ┌────────────────┐    ┌──────────────┐
│ strategy │      │ KEY_SCORE_WEIGHTS│   │ exploreCfg   │
│  enum    │      │ { reliability:  │    │ { enabled,   │
│          │      │   score:        │    │  chance:     │
│          │      │   0.75,         │    │  0.1,        │
│          │      │   speed: 0.25 } │    │  minSamples: │
└────┬─────┘      └────────────────┘    │  5 }         │
     │                                  └──────────────┘
     │                                     ▲
     │     ┌───────────────────────────────┤
     │     │      customWeights (JSON col) │
     │     │      overrides KEY_SCORE_…   │
     │     └───────────────────────────────┘
     │
     ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Build per-model scoring tuple:                                      │
│    { model, reliabilityScore, avgLatencyMs, throughput,             │
│      headroomCfg, exploreEnabled, peakAdjusted, peakHours }         │
└──────────────────────────┬───────────────────────────────────────────┘
```

**Headroom config** (from `scoring.js`):

```js
// scoring.js line 333
export function headroomFactor(ratio, cfg = {}) {
  const floor  = cfg.floor  ?? RATE_WINDOW_HEADROOM_FLOOR;       // 0.1
  const rampSt = cfg.rampStart ?? RATE_WINDOW_HEADROOM_RAMP_START; // 0.2
  …
}

// scoring.js line 343
export function headroomRamp(windowUsedFraction, headroomCfg) {
  // linear ramp from 1.0 down to floor
}

// scoring.js line 371
export function rateWindowHeadroomFactor(modelUsedFraction, headroomCfg) {
  // applies both rpm/rpd/tpm/tpd windows + headroom
}
```

---

### Step 3 · Candidate Generation via `resolveModelGroupCandidates`

```
┌──────────────────────────────────────────────────────────────────────┐
│  resolveModelGroupCandidates(request, strategy, config)              │
│    [router.js lines 1700 – 1960]                                     │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Phase A: Group-pin routing                                          │
│    • Matches request.model_group_id against row.model_group_id       │
│    • Filters by platform, prompt_tokens <= max_prompt_tokens         │
│    • tiering: pinnedModels → demotedDbIds (modelGroups tier)         │
│    • Strict fit check: rowFitsRequestSize / pinnedModelFitsRequestSize│
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Phase B: Strategy sort                                              │
│                                                                  │
│  priority      → profile order (static)                            │
│  balanced      → weightedComplianceScore × headroom discount        │
│  smartest      → qualityCapacityScore                              │
│  fastest       → speedRankSort (>= SPEED_RANK_MIN_SAMPLES=20)      │
│  reliable      → reliabilityScore DESC                             │
│  custom        → applyReliabilityFloor → customWeights scalar       │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Phase C: Headroom gate (balanced/smartest/fastest/custom)           │
│    windowHeadroom = rateWindowHeadroomFactor(                       │
│      modelModelUsedFraction({platform, model_id, key_id},           │
│        {rpm, rpd, tpm, tpd}), headroomCfg)                         │
│    if windowHeadroom < threshold → model excluded from candidate set │
│                                                                      │
│    Line 919:                                                        │
│      windowHeadroom = rateWindowHeadroomFactor(...)                 │
└──────────────────────────────────────────────────────────────────────┘
```

**Key constants** (`scoring.js`):

```js
RATE_WINDOW_HEADROOM_FLOOR      = 0.1
RATE_WINDOW_HEADROOM_RAMP_START = 0.2
EXPLORE_CHANCE                  = 0.1
EXPLORE_MIN_SAMPLES             = 5
COMMUNITY_PRIOR_MAX_SAMPLES     = 50
SPEED_RANK_MIN_SAMPLES          = 20
KEY_SCORE_WEIGHTS = { reliability: 0.75, speed: 0.25 }
```

---

### Step 4 · Scoring, Thompson Sampling & Exploration

```
┌──────────────────────────────────────────────────────────────────────┐
│  Per-key scoring                                                     │
│    score = w_reliability × reliabilityScore                          │
│         + w_speed × speedComponent                                   │
│    applyReliabilityFloor(scoring, threshold)  // lines 930–970       │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Thompson Sampling (community prior)                                 │
│    Samples Beta(α=successes+1, β=failures+1) for each key            │
│    Requires >= COMMUNITY_PRIOR_MAX_SAMPLES=50  observations          │
│    orderKeysByScore()  ranks after sample                           │
│    Lines ~1228                                                       │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Exploration branch                                                  │
│    Math.random() < EXPLORE_CHANCE (0.1) &&                          │
│    observationCount < EXPLORE_MIN_SAMPLES (5)                       │
│                                                                      │
│    If true: uniformly pick an unmeasured model (not just any)       │
│    Overrides with value=0 permanently exclude model from exploration│
│    Lines ~1988                                                       │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Peak-adjusted scoring (optional)                                    │
│    peakHours parsed from config string "HH-HH"                       │
│    peakAdjustment scored when current hour falls inside peak window  │
│    peakAdjusted flag applied as multiplier                           │
└──────────────────────────────────────────────────────────────────────┘
```

---

### Step 5 · Exhaust / Error Formatting

```
┌──────────────────────────────────────────────────────────────────────┐
│  Route exhaust detected (no viable candidate)                        │
│    Lines 2200–2300                                                   │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  exhaustiveFailoverReason()                                          │
│    Collects per-model status codes                                   │
│    Formats reason strings like:                                      │
│      "MODEL_GROUP_EMPTY", "ALL_KEYS_RATE_LIMITED",                  │
│      "HEADROOM_EXHAUSTED", "RELIABILITY_FLOOR_VIOLATED"             │
└──────────────────────────┬───────────────────────────────────────────┘
                           │
                           ▼
┌──────────────────────────────────────────────────────────────────────┐
│  Response                                                          │
│    { error: true, code, message, exhaustiveFailoverReason,          │
│      attemptedModels: [...], strategyUsed, profileId }              │
└──────────────────────────────────────────────────────────────────────┘
```

---

## Decision Matrix: Strategy → Behavior Map

| `routing_strategy` | Sorting criterion | Headroom gated? | Thompson sampled? | Exploratory? |
|---|---|---|---|---|
| `null` / `'priority'` | Static profile weight order | No | No | No |
| `'balanced'` | `w_rel·score + w_spd·speed` × headroom discount | Yes | Yes (>50 obs) | Yes (<5 obs, 10% chance) |
| `'smartest'` | Quality × capacity | Yes | No | Conditional |
| `'fastest'` | Speed rank (requires ≥20 samples) | Yes | No | No |
| `'reliable'` | Reliability score DESC | No | No | No |
| `'custom'` | Custom weights JSON scalar | Partial | No | No |
| `'decision'` | Defer to client context | Same as chosen | Same as chosen | Same as chosen |

---

## Configuration Surface (PATCH / PUT)

Profiles endpoint (`/app/server/dist/routes/profiles.js`):

```
PATCH /api/v1/profiles/:id
  Body allows updating:
    - routing_strategy (enum, nullable)
    - customWeights (JSON)
    - exploreEnabled (boolean)
    - weights.reliabilityScore (number)
    - weights.speedScore (number)
    - peakAdjusted (boolean)
    - peakHours (string "HH-HH")
```

Migration adds column:
```sql
ALTER TABLE profiles ADD COLUMN routing_strategy TEXT NULL;
ALTER TABLE profiles ADD COLUMN custom_weights TEXT NULL;
ALTER TABLE profiles ADD COLUMN explore_enabled INTEGER NOT NULL DEFAULT 0;
ALTER TABLE profiles ADD COLUMN weights TEXT NULL;
ALTER TABLE profiles ADD COLUMN peak_adjusted INTEGER NOT NULL DEFAULT 0;
ALTER TABLE profiles ADD COLUMN peak_hours TEXT NULL;
```

---

## Observations & Recommendations

### Observations
1. **Single profile dominates**: All traffic goes through profile id=1 with `routing_strategy=NULL → 'priority'`, meaning headroom/gating is effectively disabled today. 443 fallback_config rows provide static ordering.

2. **Headroom logic exists but unused under default**: The entire `rateWindowHeadroomFactor` + `headroomRamp` machinery (scoring.js lines 325–434) is only invoked by `balanced`/`smartest`/`fastest`/`custom` strategies. Priority mode bypasses it entirely.

3. **Thompson sampling requires 50+ observations** before community prior kicks in (`COMMUNITY_PRIOR_MAX_SAMPLES`). Most keys likely sit below this, falling back to deterministic scores.

4. **Exploration is rare**: 10% chance × fewer than 5 observations creates a narrow early-window for model discovery.

5. **'decision' strategy adds indirection**: Useful for multi-tenant SaaS where different clients opt into different strategies without changing profiles.

### Recommendations
- Set `routing_strategy = 'balanced'` on Default profile to activate headroom protection immediately.
- Ensure Prometheus scrape interval captures the rate windows used by `modelWindowUsedFraction` (likely 60s).
- Monitor `observationCount` per key; set up alerts when < 5 (exploration active) or > 50 (Thompson prior should engage).
- Consider adding a fifth constant `EXPLORE_MAX_SAMPLES` to cap exploration duration beyond the current hard-coded `< 5`.
- Document `peakHours` format clearly in API docs (`"08-20"` for UTC business hours example).

---

## Appendix: File Locations Inside Container

| Path | Purpose |
|---|---|
| `/app/server/dist/services/router.js` | Main routing logic (2351 lines) |
| `/app/server/dist/services/scoring.js` | Score functions, headroom factors (434 lines) |
| `/app/server/dist/services/ratelimit.js` | Rate window fraction calculator |
| `/app/server/dist/routes/profiles.js` | CRUD REST endpoints (603 lines) |
| `/app/server/dist/db/migrations/20261111_000002_profile_routing_strategy.js` | Schema migration |
| `/app/server/data/freeapi.db` | SQLite persistence |

---

*Generated by Agnes (Sapiens AI) on 2026-12-03 from live container inspection.*
