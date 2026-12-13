# Requirements Specification (Requirements – I & II)

**Project:** Night Pharmacy Access – GIS-Based Night-Time Access to Pharmacies in Ankara
**Course:** GMT 352 Geographical Information Systems · Hacettepe University
**Author:** Talha Doğru (2220674012)

---

## 1. Mini-World Description

The system models night-time access to community pharmacies across **Çankaya** and **Yenimahalle** districts in Ankara. These two districts together cover dense inner-city neighbourhoods as well as peripheral areas such as Beytepe, allowing core-periphery differences to be observed.

On any given night between **19:00 and 08:30**, only a small subset of pharmacies in the study area operate as on-duty pharmacies (*nöbetçi eczane*). The list rotates daily under the authority of the Ankara Chamber of Pharmacists. The mini-world captures five core spatial and operational aspects:

1. **Pharmacies and their rotating duty shifts:** Each pharmacy has a fixed location (point geometry), name, address, and district. Over time, a pharmacy is assigned multiple night-duty shifts (`duty_shift`). Each shift records the date, start and end timestamps, lifecycle status, data source, and verification status.
2. **Population demand:** Residential population from WorldPop (100 m raster) is aggregated into a uniform **500 m hexagonal grid** (`population_cell`). Each cell stores its district and estimated population count.
3. **Public transport links:** EGO bus stops (`bus_stop`) are linked to nearby pharmacies through a many-to-many relation (`pharmacy_bus_stop`) storing walking distance, so transit reachability can be evaluated without recomputing distances on every query.
4. **Road network distance:** Nearest-pharmacy search and 2 km access catchments use road-network distance (via OpenStreetMap roads and `pgRouting`), rather than straight-line distance alone.
5. **Citizen queries and feedback:** When a citizen searches for a nearby on-duty pharmacy, their location is snapped to the containing 500 m `population_cell` before logging (`access_query`). No user ID, exact GPS coordinate, illness, or medicine name is stored. Citizens may also submit categorised feedback (`feedback`, e.g., "closed", "wrong location") tied to a specific `duty_shift`, which flags the shift for review.

**Temporal scope:** One sample week (7 consecutive nights) is used for night-by-night spatial accessibility mapping, while a 30-day duty schedule is stored to evaluate monthly duty-load balance across pharmacies.

**Out of scope:** Prescriptions, medicine stock availability, hospital emergency rooms, real-time traffic conditions, and live bus arrival times.

**Modelling note on districts:** `district` is stored as a constrained text attribute on `pharmacy` and `population_cell` rather than a separate `district` table. The study area contains only two districts (and Ankara as a whole has 25), whereas the project specification requires at least 200 rows in every table.

---

## 2. Stakeholders (Actors) and System Usage

| Stakeholder (Actor) | Role in the Mini-World | How the System Serves Them |
|---|---|---|
| **Citizen** (patient, parent, elderly resident, student) | Needs medicine between 19:00 and 08:30, often without a private car. | Searches for the 3 nearest verified on-duty pharmacies with road-network distances and nearby EGO bus stops; reports a pharmacy that was found closed or had incorrect details. |
| **Pharmacist** | Operates a community pharmacy and takes assigned night shifts. | Checks their upcoming and past duty shifts; submits a shift-change request when unable to cover a scheduled night. |
| **Ankara Chamber of Pharmacists** (*Ankara Eczacı Odası*) | Legally responsible for setting and publishing the night-duty roster. | Enters, verifies, publishes, reassigns, or cancels duty shifts; reviews citizen "closed" reports and pharmacist change requests; checks whether monthly duty loads are balanced across pharmacies. |
| **Provincial Health Directorate** (*Ankara İl Sağlık Müdürlüğü*) | Monitors local access to essential health services and SDG 3.8 progress. | Generates night-by-night and district-level accessibility reports, identifies underserved 500 m cells and affected population counts, and tracks the local night-time access indicator. |
| **EGO Transit Authority** (*EGO Genel Müdürlüğü*) | Plans and operates municipal bus routes and stops in Ankara. | Evaluates which on-duty pharmacies lack a bus stop within 300 m walking distance to spot public-transport gaps during night hours (SDG 11.2.1). |

---

## 3. Requirements – I (Functional and Non-Functional)

### 3.1 Functional Requirements

| ID | Requirement | Primary Actor(s) |
|---|---|---|
| **FR-01** | The system shall store community pharmacies with a unique ID, name, street address, district (`Çankaya` or `Yenimahalle`), phone number, and point geometry. | Chamber of Pharmacists |
| **FR-02** | The system shall store night-duty shifts linked to a pharmacy, including shift date, start and end timestamps, lifecycle status, data source, and verification status. | Chamber of Pharmacists |
| **FR-03** | For any given location and timestamp, the system shall return only duty shifts whose status is `Active` and whose verification status is `Verified`. | Citizen |
| **FR-04** | The system shall identify the 3 nearest active, verified on-duty pharmacies to a query location using road-network distance (KNN candidate filter followed by `pgRouting` shortest path). | Citizen |
| **FR-05** | For each recommended on-duty pharmacy, the system shall list EGO bus stops located within 300 m walking distance along with route information. | Citizen, EGO |
| **FR-06** | The system shall determine, for a selected night, which 500 m population cells lie outside a 2 km road-network distance from all active on-duty pharmacies and sum their population. | Provincial Health Directorate |
| **FR-07** | The system shall calculate the local SDG 3.8 indicator — the percentage of district population within 2 km network distance of at least one active on-duty pharmacy — per district and per night. | Provincial Health Directorate |
| **FR-08** | The system shall compute the number of shifts assigned to each pharmacy over a selected date range (e.g., 30 days) to evaluate duty-load balance. | Chamber of Pharmacists |
| **FR-09** | The system shall identify active on-duty pharmacies that have no EGO bus stop within 300 m. | EGO Transit Authority |
| **FR-10** | The system shall allow citizens to submit categorised feedback (`closed`, `wrong_location`, `outdated_info`) tied to a specific duty shift, and track each report's review status (`open`, `investigating`, `resolved`, `dismissed`). | Citizen, Chamber of Pharmacists |
| **FR-11** | When a citizen submits a `closed` report for an active shift, the system shall transition that shift to `UnderReview` until the Chamber confirms whether it is open, reassigned, or cancelled. | Chamber of Pharmacists |
| **FR-12** | The system shall allow pharmacists to view their assigned shifts and submit a shift-change request for Chamber approval. | Pharmacist, Chamber of Pharmacists |

### 3.2 Non-Functional Requirements

| ID | Category | Requirement |
|---|---|---|
| **NFR-01** | Spatial Reference | All vector geometries shall be stored in PostgreSQL/PostGIS using WGS 84 (`EPSG:4326`), and metric distance/buffer operations shall use a projected CRS suitable for Ankara (`EPSG:32636`, WGS 84 / UTM zone 36N). |
| **NFR-02** | Privacy (KVKK 6698) | The system shall not store personal identifiers, user accounts for citizens, exact citizen GPS coordinates, illness details, medicines, or prescriptions. Logged access queries shall store only the anonymised 500 m `cell_id`. |
| **NFR-03** | Safety & Legal Notice | Every citizen-facing query output shall state that the system displays (and does not replace) the official Ankara Chamber of Pharmacists list, and shall show a reminder to call **112** in an emergency. |
| **NFR-04** | Lifecycle Integrity | Every `duty_shift` record shall hold exactly one of seven permitted states: `Planned`, `Published`, `Active`, `UnderReview`, `Reassigned`, `Cancelled`, or `Completed`, with `end_time > start_time`. |
| **NFR-05** | Data Volume & Provenance | Every main database table shall contain at least 200 rows. Each table mixing real and generated data shall include a provenance flag (`is_synthetic` or `source`) so real-world findings remain distinguishable from synthetic test records. |
| **NFR-06** | Performance & Indexing | All geometry columns shall have PostGIS GiST spatial indexes, and foreign-key columns used in nightly filters (`shift_date`, `status`, `district`) shall have B-tree indexes so spatial queries remain fast and reproducible. |
| **NFR-07** | Licensing & Attribution | Source, collection date, licence (OSM ODbL, WorldPop CC BY 4.0, course EGO dataset), and preprocessing steps shall be documented for every dataset. No automated scraping of news or chamber websites shall be used. |
| **NFR-08** | Verification Rule | Unverified, cancelled, or `UnderReview` duty shifts shall never be returned as confirmed open pharmacies in citizen search results. |

---

## 4. Requirements – II (Detailed Use-Case Specifications)

### 4.1 Use-Case Summary

| ID | Use Case | Primary Actor | Secondary Actor(s) | Related FR / NFR |
|---|---|---|---|---|
| **UC-01** | Find Nearest On-Duty Pharmacies | Citizen | — | FR-03, FR-04, FR-05, NFR-01, NFR-02, NFR-03, NFR-08 |
| **UC-02** | Report Pharmacy Issue | Citizen | Chamber of Pharmacists | FR-10, FR-11, NFR-02 |
| **UC-03** | View Own Duty Schedule | Pharmacist | — | FR-02, FR-12 |
| **UC-04** | Request Shift Change | Pharmacist | Chamber of Pharmacists | FR-12, NFR-04 |
| **UC-05** | Manage and Verify Duty Schedule | Chamber of Pharmacists | — | FR-01, FR-02, NFR-04, NFR-08 |
| **UC-06** | Review Shift Changes and Feedback | Chamber of Pharmacists | Pharmacist | FR-10, FR-11, FR-12, NFR-04 |
| **UC-07** | Check Duty Load Balance | Chamber of Pharmacists | — | FR-08, NFR-05 |
| **UC-08** | Generate Night Access and SDG Report | Provincial Health Directorate | — | FR-06, FR-07, NFR-01, NFR-05 |
| **UC-09** | Evaluate Bus Stop Coverage | EGO Transit Authority | — | FR-05, FR-09, NFR-01 |

---

### 4.2 Detailed Use-Case Descriptions

#### UC-01: Find Nearest On-Duty Pharmacies
- **Primary Actor:** Citizen
- **Goal:** Find the 3 closest open, verified on-duty pharmacies tonight along with network distances and nearby bus stops.
- **Preconditions:** Active verified duty shifts exist for the current night; OSM road network (`pgRouting`) and EGO bus stops are loaded.
- **Trigger:** Citizen submits their location (or selects a neighbourhood) and current time.
- **Main Success Flow:**
  1. Citizen enters or shares a location inside Çankaya or Yenimahalle.
  2. System passes the location to the privacy filter, maps it to the containing 500 m `population_cell` (`cell_id`), and discards the raw coordinate from storage.
  3. System queries `duty_shift` joined with `pharmacy` for records where `status = 'Active'`, `verification_status = 'Verified'`, and `now() BETWEEN start_time AND end_time`.
  4. System uses a PostGIS KNN index operator (`<->`) to shortlist nearby candidate pharmacies, then computes road-network distances via `pgRouting`.
  5. System selects the 3 closest pharmacies and retrieves linked EGO bus stops within 300 m from `pharmacy_bus_stop`.
  6. System inserts an anonymised record into `access_query` (`cell_id`, `query_time`, `recommended_pharmacy_id`, `network_distance_m`).
  7. System displays the 3 pharmacies, their addresses, network distances, nearby bus stops, the official-list confirmation notice, and the **112** emergency reminder.
- **Alternative / Exception Flows:**
  - *A1 (No active pharmacy within 2 km):* System still returns the nearest active pharmacy outside 2 km, flags the result as outside the 2 km threshold, logs the anonymised query, and highlights the 112 notice.
  - *A2 (Location outside study area):* System informs the user that only Çankaya and Yenimahalle are covered and directs them to the official Ankara Chamber of Pharmacists directory.
  - *A3 (Shift under review):* Any shift currently in `UnderReview` state is excluded from guaranteed results (NFR-08).
- **Postconditions:** An anonymised `access_query` row is saved; citizen sees verified pharmacy and transit options.

#### UC-02: Report Pharmacy Issue
- **Primary Actor:** Citizen
- **Goal:** Flag an on-duty pharmacy that was found closed, had a wrong map pin, or showed outdated information.
- **Preconditions:** Citizen has viewed an active `duty_shift` from search results.
- **Main Success Flow:**
  1. Citizen selects the affected duty shift and chooses a report category (`closed`, `wrong_location`, or `outdated_info`) with an optional short note (no personal or health data allowed).
  2. System records a new row in `feedback` with `review_status = 'open'` and current timestamp.
  3. If `report_type = 'closed'` and the shift is currently `Active`, the system changes the shift's status to `UnderReview` (FR-11).
  4. System confirms receipt and reminds the citizen to check the next nearest pharmacy or call 112 if urgent.
- **Alternative Flow:**
  - *A1 (Duplicate rapid report):* System stores the report against the same `shift_id` without resetting an already `UnderReview` shift.
- **Postconditions:** `feedback` record is stored and queued for the Chamber of Pharmacists.

#### UC-03: View Own Duty Schedule & UC-04: Request Shift Change
- **Primary Actor:** Pharmacist
- **Goal:** Check assigned night shifts and request a swap/reassignment when necessary.
- **Preconditions:** Pharmacist's `pharmacy_id` exists in the system.
- **Main Success Flow:**
  1. Pharmacist queries upcoming shifts filtered by their `pharmacy_id`.
  2. System displays shift dates, hours, and current lifecycle state (`Planned`, `Published`, `Active`, `Completed`).
  3. *(UC-04)* If the pharmacist cannot cover a `Published` shift, they submit a change request referencing `shift_id` and a proposed replacement pharmacy or reason.
  4. System notifies the Chamber of Pharmacists for review; the shift remains `Published` until officially updated.
- **Postconditions:** Pharmacist has up-to-date visibility; any change request awaits Chamber approval.

#### UC-05: Manage and Verify Duty Schedule
- **Primary Actor:** Ankara Chamber of Pharmacists
- **Goal:** Enter, verify, and publish the official night-duty roster.
- **Preconditions:** Pharmacy records exist in `pharmacy`.
- **Main Success Flow:**
  1. Chamber operator creates draft `duty_shift` records (`status = 'Planned'`, `verification_status = 'Unverified'`, `source = 'chamber_list'`).
  2. Operator verifies each shift against the official list (`verification_status = 'Verified'`) and checks that no pharmacy has overlapping shifts on the same night.
  3. Operator publishes the schedule (`status = 'Published'`).
  4. At 19:00 on the shift date, published shifts transition to `Active`; at 08:30 the following morning, active shifts transition to `Completed`.
- **Alternative Flow:**
  - *A1 (Unverified record):* System prevents publishing shifts with `verification_status != 'Verified'`.
- **Postconditions:** Verified shifts become active during duty hours and visible to citizens.

#### UC-06: Review Shift Changes and Feedback
- **Primary Actor:** Ankara Chamber of Pharmacists
- **Goal:** Resolve pharmacist change requests and citizen "closed" reports without leaving a neighbourhood uncovered.
- **Preconditions:** An open `feedback` entry or shift-change request exists.
- **Main Success Flow:**
  1. Chamber operator views all shifts in `UnderReview` state and open `feedback` rows.
  2. Operator contacts the pharmacy to verify actual status.
  3. Based on the check, the operator chooses one outcome:
     - *Pharmacy is open:* Shift returns to `Active`; feedback is marked `resolved` or `dismissed`.
     - *Replacement assigned:* Current shift moves to `Reassigned`, replacement shift is published (`Published`/`Active`), feedback is marked `resolved`.
     - *Pharmacy closed with no replacement:* Shift moves to `Cancelled`; feedback is marked `resolved`.
- **Postconditions:** Duty schedule reflects verified ground truth; feedback item is closed.

#### UC-07: Check Duty Load Balance
- **Primary Actor:** Ankara Chamber of Pharmacists
- **Goal:** Inspect how evenly night duties are distributed across pharmacies over a 30-day window.
- **Preconditions:** At least 30 days of duty shifts are loaded in `duty_shift`.
- **Main Success Flow:**
  1. Chamber operator selects a date range and optional district filter (`Çankaya`, `Yenimahalle`, or both).
  2. System counts non-cancelled shifts per pharmacy and computes minimum, maximum, mean, and standard deviation by district.
  3. System returns the summary table (used for fair scheduling, never as a public ranking — see README Section 5).
- **Postconditions:** Chamber can spot over- or under-scheduled pharmacies before planning next month's roster.

#### UC-08: Generate Night Access and SDG Report
- **Primary Actor:** Provincial Health Directorate
- **Goal:** Measure underserved areas and compute the local SDG 3.8 indicator per district and per night.
- **Preconditions:** `population_cell`, `duty_shift`, `pharmacy`, and road network data are loaded.
- **Main Success Flow:**
  1. Analyst selects a date range (e.g., the 7-night study week) and distance threshold (default: 2 km network distance).
  2. For each night, the system selects all active, verified pharmacies and identifies every `population_cell` within 2 km along the road network (following Roubin et al., 2025, evaluating spatiotemporal access night by night rather than statically).
  3. System calculates covered population, uncovered population, and the **Night-time pharmacy access rate** (`covered_pop / total_pop * 100`) per district and per night.
  4. System lists uncovered cells ranked by population so priority gaps (e.g., peripheral areas) are visible.
- **Postconditions:** District-by-night SDG 3.8 access report and map-ready cell table are produced.

#### UC-09: Evaluate Bus Stop Coverage
- **Primary Actor:** EGO Transit Authority
- **Goal:** Find on-duty pharmacies that lack a nearby bus stop (300 m threshold) to support SDG 11.2.1 transit planning.
- **Preconditions:** `pharmacy`, `duty_shift`, `bus_stop`, and `pharmacy_bus_stop` are populated.
- **Main Success Flow:**
  1. EGO planner selects a night or week of duty shifts and walking-distance threshold (default: 300 m).
  2. System joins active `duty_shift` records with `pharmacy_bus_stop` and flags pharmacies with zero linked stops within 300 m.
  3. System outputs the list of poorly connected on-duty pharmacies, their districts, and nearest stop distance.
- **Postconditions:** EGO receives actionable locations where night-bus stop coverage is weak.

---

## 5. Data Model Summary and Entity Rules

The conceptual model consists of **7 tables** (6 core entities + 1 associative entity for the many-to-many pharmacy–bus stop link). This satisfies the requirement of at least 5 entities and allows every table to hold at least 200 rows in W3.

| Table / Entity | Type | Primary Key | Foreign Key(s) | Geometry (SRID 4326) | Key Constraints & Notes |
|---|---|---|---|---|---|
| `pharmacy` | Core entity | `pharmacy_id` | — | `Point` | `district IN ('Çankaya', 'Yenimahalle')`; real OSM pharmacies (`amenity=pharmacy`), supplemented if below 200 and flagged via `is_synthetic`. |
| `duty_shift` | Core entity | `shift_id` | `pharmacy_id` -> `pharmacy` | — | `end_time > start_time`; 7 permitted `status` values (NFR-04); `verification_status IN ('Unverified', 'Verified', 'Disputed')`; ~336+ rows across 7 nights / 30 days. |
| `bus_stop` | Core entity | `stop_id` | — | `Point` | Real EGO bus stops in study area (hundreds of rows); stores `stop_name`, `route_codes`, `district`. |
| `population_cell` | Core entity | `cell_id` | — | `Polygon` | 500 m hexagonal grid clipped to Çankaya & Yenimahalle; `population >= 0` aggregated from WorldPop 100 m raster (hundreds of rows). |
| `access_query` | Core entity | `query_id` | `cell_id` -> `population_cell`<br>`recommended_pharmacy_id` -> `pharmacy` | — | Anonymised citizen query log (500 synthetic rows); stores `query_time`, `network_distance_m`, `within_2km`; zero PII. |
| `feedback` | Core entity | `feedback_id` | `shift_id` -> `duty_shift` | — | Citizen issue reports (250 synthetic rows); `report_type IN ('closed', 'wrong_location', 'outdated_info')`, `review_status IN ('open', 'investigating', 'resolved', 'dismissed')`. |
| `pharmacy_bus_stop` | Associative (M:N) | `(pharmacy_id, stop_id)` | `pharmacy_id` -> `pharmacy`<br>`stop_id` -> `bus_stop` | — | Precomputed pharmacy-to-stop pairs within 500 m (`walk_distance_m >= 0`); supports instant 300 m transit queries (hundreds of rows). |

**Note on the road network:** OSM road segments (`road_edge`) will also be loaded into PostGIS in W3 for `pgRouting` shortest-path calculations. Because `road_edge` is a routing infrastructure layer rather than a business entity, it is kept separate from the conceptual ER model (and noted in the ER diagram documentation).

---

## 6. Acceptance Criteria and Traceability Matrix

| Planned W3 Query | Linked Use Case(s) | Linked Requirements | SDG / Paper Link | Acceptance Criterion |
|---|---|---|---|---|
| **Q1:** Nearest 3 active, verified on-duty pharmacies tonight (KNN + network distance) | UC-01 | FR-03, FR-04, NFR-01, NFR-08 | SDG 3.8.1; Roubin et al. (2025) time-filtered supply | Returns <= 3 rows, all `Active` & `Verified`, ordered by network distance in metres. |
| **Q2:** Uncovered 500 m cells (> 2 km network distance) and affected population for a given night | UC-08 | FR-06, NFR-01 | SDG 3.8.1; Roubin et al. (2025) nighttime deserts | Returns uncovered cell count, cell IDs, and total affected population for the selected night. |
| **Q3:** Local SDG indicator — % population within 2 km by district and night | UC-08 | FR-07, NFR-01, NFR-05 | SDG 3.8 / 3.8.1 & 3.b.3; core vs. periphery | Returns `district`, `shift_date`, `covered_pop`, `total_pop`, and `access_rate_pct` between 0 and 100. |
| **Q4:** Monthly duty-load balance (shift count per pharmacy over 30 days) | UC-07 | FR-08, NFR-04 | Operational fairness (Ethics) | Excludes `Cancelled` shifts; returns shift counts per pharmacy and district summary stats. |
| **Q5:** Active on-duty pharmacies with no EGO bus stop within 300 m | UC-09 | FR-05, FR-09, NFR-01 | SDG 11.2.1 (public transport access) | Correctly identifies pharmacies with 0 stops <= 300 m in `pharmacy_bus_stop`. |
| **Q6 (Bonus):** Duty shifts that received `"closed"` citizen feedback and their review status | UC-02, UC-06 | FR-10, FR-11, NFR-08 | Roubin et al. (2025) verified operating hours | Lists flagged shifts, report counts, and current `duty_shift.status` / `feedback.review_status`. |

---

## 7. Key Assumptions and Design Decisions

1. **2 km network threshold:** Chosen as an explicit analytical threshold for practical night-time reachability without a car (approx. 25–30 minutes on foot or a short taxi/bus hop); it is not claimed as an official clinical standard.
2. **300 m bus-stop threshold:** Standard urban-planning walking radius for convenient transit access, aligning with SDG 11.2.1.
3. **500 m hexagonal cells:** Hexagons reduce edge distortion compared to squares, fit WorldPop 100 m raster aggregation cleanly, and provide enough spatial aggregation to satisfy KVKK anonymisation (NFR-02).
4. **Separating real and synthetic data:** Real OSM, EGO, WorldPop, and sampled chamber duty lists are used wherever available. Synthetic records added to satisfy the 200-row table rule (e.g., `access_query`, `feedback`, and extra nights of `duty_shift`) are tagged so real-data results stay transparent.
5. **E2SFCA readiness:** Although the primary local indicator uses a 2 km catchment threshold for clarity in policy reporting, storing `population_cell` demand, active `duty_shift` supply, and road-network distances allows an E2SFCA score (as in Roubin et al., 2025) to be derived from the same schema without changing any tables.
