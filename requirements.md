# Requirements (Requirements - I and II)

**Project:** Night Pharmacy Access - GIS Project for Ankara
**Course:** GMT 352 Geographical Information Systems | Hacettepe University
**Student:** Talha Doğru (2220674012)

---

## 1. Mini-World

The system covers night-time access to pharmacies in **Çankaya** and **Yenimahalle** districts of Ankara. These two districts have both crowded central neighborhoods and outer areas like Beytepe, so we can compare access in the center and at the edge of the city.

Every night between **19:00 and 08:30**, only a small group of pharmacies are on duty (*nöbetçi eczane*). The list changes daily and is managed by the Ankara Chamber of Pharmacists. The system models five main parts of this mini-world:

1. **Pharmacies and night shifts:** Each pharmacy has a fixed point location, name, address, phone, and district. Over time, a pharmacy gets many night shifts (`duty_shift`). Each shift stores the date, start and end time, current status, data source, and verification status.
2. **Population grid:** WorldPop 100 m population data is summed into **500 m hexagonal cells** (`population_cell`). Each cell stores its district and estimated population.
3. **Bus stops:** EGO bus stops (`bus_stop`) are linked to nearby pharmacies using a many-to-many table (`pharmacy_bus_stop`) that keeps the walking distance. This makes it easy to check public transport access.
4. **Road network:** Nearest-pharmacy searches and 2 km coverage areas use road network distance (from OpenStreetMap and `pgRouting`) instead of only straight-line distance.
5. **User queries and feedback:** When a citizen searches for an open pharmacy, the location is matched to a 500 m `population_cell` before saving (`access_query`). No name, user ID, exact coordinate, illness, or medicine is saved. Citizens can also send simple feedback (`feedback`, such as "closed" or "wrong location") for a duty shift so it can be checked.

**Time window:** 7 nights (1 week) are used for night-by-night access maps, and 30 days of shifts are kept to check monthly duty balance across pharmacies.

**Out of scope:** Prescriptions, medicine stock, hospital emergency departments, live traffic, and live bus times.

**Note about districts:** `district` is kept as a text column inside `pharmacy` and `population_cell` instead of making a separate `district` table. There are only 2 districts in our study area (and 25 in all of Ankara), while the project rules ask for at least 200 rows in every table.

---

## 2. Stakeholders (Actors) and How They Use the System

| Stakeholder (Actor) | Role | How the system serves them |
|---|---|---|
| **Citizen** (patient, parent, elderly person, student) | Needs medicine between 19:00 and 08:30, often without a car. | Finds the 3 closest open and verified on-duty pharmacies with road distances and nearby EGO bus stops. Can also report a pharmacy that was closed or had wrong info. |
| **Pharmacist** | Runs a pharmacy and takes assigned night shifts. | Checks their own upcoming and past duty shifts, and asks for a shift change if they cannot work that night. |
| **Ankara Chamber of Pharmacists** (*Ankara Eczacı Odası*) | Sets and publishes the official night-duty list. | Enters, verifies, publishes, changes, or cancels duty shifts. Reviews shift-change requests and citizen "closed" reports. Checks if monthly shifts are spread fairly. |
| **Provincial Health Directorate** (*Ankara İl Sağlık Müdürlüğü*) | Tracks access to health services and SDG 3.8 indicators. | Gets night-by-night and district-level access reports, sees which 500 m cells are left outside 2 km, and checks how many people live there. |
| **EGO Transit Authority** (*EGO Genel Müdürlüğü*) | Plans and runs municipal bus routes and stops. | Sees which on-duty pharmacies do not have a bus stop within 300 m, to help improve night bus coverage (SDG 11.2.1). |

---

## 3. Requirements - I (Functional and Non-Functional)

### 3.1 Functional Requirements

| ID | Requirement | Main Actor(s) |
|---|---|---|
| **FR-01** | The system must store pharmacies with an ID, name, address, district (`Çankaya` or `Yenimahalle`), phone number, and point geometry. | Chamber of Pharmacists |
| **FR-02** | The system must store duty shifts linked to a pharmacy, with date, start time, end time, status, source, and verification status. | Chamber of Pharmacists |
| **FR-03** | For a given location and time, the system must return only shifts that are `Active` and `Verified`. | Citizen |
| **FR-04** | The system must find the 3 nearest active, verified on-duty pharmacies using road network distance (KNN filter first, then `pgRouting` shortest path). | Citizen |
| **FR-05** | For each recommended pharmacy, the system must list EGO bus stops within 300 m walking distance and their bus route codes. | Citizen, EGO |
| **FR-06** | For any selected night, the system must find all 500 m population cells farther than 2 km (road distance) from active pharmacies and sum their total population. | Provincial Health Directorate |
| **FR-07** | The system must calculate the local SDG 3.8 indicator (percentage of district population within 2 km road distance of an active on-duty pharmacy) for each district and night. | Provincial Health Directorate |
| **FR-08** | The system must count how many shifts each pharmacy worked in a chosen date range (for example 30 days) to check duty balance. | Chamber of Pharmacists |
| **FR-09** | The system must list active on-duty pharmacies that have no EGO bus stop within 300 m. | EGO Transit Authority |
| **FR-10** | The system must let citizens send feedback (`closed`, `wrong_location`, `outdated_info`) for a duty shift and track its review status (`open`, `investigating`, `resolved`, `dismissed`). | Citizen, Chamber of Pharmacists |
| **FR-11** | When a citizen sends a `closed` report for an active shift, the system must change that shift's status to `UnderReview` until the Chamber checks it. | Chamber of Pharmacists |
| **FR-12** | The system must let pharmacists view their own shifts and send a shift-change request to the Chamber. | Pharmacist, Chamber of Pharmacists |

### 3.2 Non-Functional Requirements

| ID | Area | Requirement |
|---|---|---|
| **NFR-01** | Coordinate System | All spatial data is stored in PostgreSQL/PostGIS in WGS 84 (`EPSG:4326`). Distance and buffer calculations in meters use `EPSG:32636` (WGS 84 / UTM zone 36N) for Ankara. |
| **NFR-02** | Privacy (KVKK 6698) | The system must not save citizen names, accounts, exact GPS coordinates, illnesses, medicines, or prescriptions. Saved queries store only the 500 m `cell_id`. |
| **NFR-03** | Legal & Safety Notice | Every citizen search result must show a note saying the list does not replace the official Chamber list, plus a warning to call **112** in an emergency. |
| **NFR-04** | Shift Status Rules | Each `duty_shift` must have one of 7 states: `Planned`, `Published`, `Active`, `UnderReview`, `Reassigned`, `Cancelled`, or `Completed`, and `end_time` must be after `start_time`. |
| **NFR-05** | Row Count & Data Source | Every main table must have at least 200 rows. Tables that mix real and generated rows must have an `is_synthetic` (or `source`) column so real data can be separated during analysis. |
| **NFR-06** | Spatial Indexes | All geometry columns must have GiST indexes, and frequently filtered columns (`shift_date`, `status`, `district`) must have normal B-tree indexes so queries stay fast. |
| **NFR-07** | Data Licenses | Source, date, and license (OSM ODbL, WorldPop CC BY 4.0, course EGO data) must be written down for every dataset. No automated website scraping is allowed. |
| **NFR-08** | Verification Rule | Shifts that are `Unverified`, `Cancelled`, or `UnderReview` must never be shown as confirmed open pharmacies in citizen search results. |

---

## 4. Requirements - II (Use-Case Details)

### 4.1 Overview of Use Cases

| ID | Use Case | Main Actor | Other Actor(s) | Related Requirements |
|---|---|---|---|---|
| **UC-01** | Find Nearest On-Duty Pharmacies | Citizen | - | FR-03, FR-04, FR-05, NFR-01, NFR-02, NFR-03, NFR-08 |
| **UC-02** | Report Pharmacy Issue | Citizen | Chamber of Pharmacists | FR-10, FR-11, NFR-02 |
| **UC-03** | View Own Duty Schedule | Pharmacist | - | FR-02, FR-12 |
| **UC-04** | Request Shift Change | Pharmacist | Chamber of Pharmacists | FR-12, NFR-04 |
| **UC-05** | Manage Duty Schedule | Chamber of Pharmacists | - | FR-01, FR-02, NFR-04, NFR-08 |
| **UC-06** | Review Shift Changes & Feedback | Chamber of Pharmacists | Pharmacist | FR-10, FR-11, FR-12, NFR-04 |
| **UC-07** | Check Duty Load Balance | Chamber of Pharmacists | - | FR-08, NFR-05 |
| **UC-08** | Generate Night Access & SDG Report | Provincial Health Directorate | - | FR-06, FR-07, NFR-01, NFR-05 |
| **UC-09** | Evaluate Bus Stop Coverage | EGO Transit Authority | - | FR-05, FR-09, NFR-01 |

### 4.2 Detailed Use Cases

#### UC-01: Find Nearest On-Duty Pharmacies
- **Actor:** Citizen
- **Goal:** Find the 3 closest open, verified on-duty pharmacies tonight with road distances and nearby bus stops.
- **Preconditions:** Active verified shifts for tonight, OSM road network, and EGO bus stops are in the database.
- **Main Steps:**
  1. Citizen enters or shares a location in Çankaya or Yenimahalle.
  2. The privacy filter finds which 500 m `population_cell` contains the point (`cell_id`) and drops the exact coordinate.
  3. The database finds `duty_shift` records joined with `pharmacy` where `status = 'Active'`, `verification_status = 'Verified'`, and the current time is between `start_time` and `end_time`.
  4. PostGIS KNN (`<->`) picks nearby candidates, and `pgRouting` calculates road network distances.
  5. The system selects the 3 closest pharmacies and gets EGO bus stops within 300 m from `pharmacy_bus_stop`.
  6. An anonymous row is saved into `access_query` (`cell_id`, `query_time`, `recommended_pharmacy_id`, `network_distance_m`, `within_2km`).
  7. The system shows the 3 pharmacies, distances, nearby bus stops, the official-list note, and the **112** emergency reminder.
- **Alternative Cases:**
  - *No active pharmacy within 2 km:* The system still shows the nearest open pharmacy outside 2 km, marks `within_2km = false`, and highlights the 112 warning.
  - *Outside study area:* The system tells the user that only Çankaya and Yenimahalle are included and points to the official Ankara Chamber of Pharmacists list.
- **Result:** Citizen sees verified nearby pharmacies and bus stops; one anonymous query row is saved.

#### UC-02: Report Pharmacy Issue
- **Actor:** Citizen
- **Goal:** Report an on-duty pharmacy that was closed, had a wrong map location, or had outdated info.
- **Preconditions:** Citizen is looking at an active shift from the results.
- **Main Steps:**
  1. Citizen picks the shift, chooses a problem type (`closed`, `wrong_location`, or `outdated_info`), and optionally adds a short note.
  2. The system saves a row in `feedback` with `review_status = 'open'` and the current timestamp.
  3. If the report is `closed` and the shift is `Active`, the system changes the shift status to `UnderReview`.
  4. The system confirms the report and reminds the user to try the next nearest pharmacy or call 112 in an emergency.
- **Result:** Feedback is stored for the Chamber to check, and a reported closed pharmacy is temporarily held from confirmed results.

#### UC-03: View Own Duty Schedule & UC-04: Request Shift Change
- **Actor:** Pharmacist
- **Goal:** See assigned shifts and ask for a change if unable to cover a night.
- **Preconditions:** The pharmacy exists in `pharmacy`.
- **Main Steps:**
  1. Pharmacist filters `duty_shift` by their `pharmacy_id` to see upcoming and past nights and their status.
  2. *(UC-04)* If they cannot work a `Published` shift, they send a change request with the `shift_id` and a replacement suggestion or reason.
  3. The request goes to the Chamber; the shift stays `Published` until the Chamber approves a change.
- **Result:** Pharmacist sees their schedule, and any change request waits for Chamber approval.

#### UC-05: Manage Duty Schedule
- **Actor:** Ankara Chamber of Pharmacists
- **Goal:** Add, verify, and publish the official night-duty list.
- **Preconditions:** Pharmacies are stored in `pharmacy`.
- **Main Steps:**
  1. Chamber enters new `duty_shift` rows (`status = 'Planned'`, `verification_status = 'Unverified'`).
  2. Chamber checks the records against the official list (`verification_status = 'Verified'`) and makes sure the same pharmacy is not booked twice on the same night.
  3. Chamber publishes the list (`status = 'Published'`).
  4. At 19:00 the shifts become `Active`; at 08:30 the next morning they become `Completed`.
- **Alternative Case:** Shifts that are still `Unverified` cannot be published.
- **Result:** Verified shifts are ready for citizen queries during duty hours.

#### UC-06: Review Shift Changes & Feedback
- **Actor:** Ankara Chamber of Pharmacists
- **Goal:** Check pharmacist change requests and citizen "closed" reports and update the schedule.
- **Preconditions:** There is an open `feedback` entry or a shift-change request.
- **Main Steps:**
  1. Chamber lists shifts in `UnderReview` status and open `feedback` rows.
  2. Chamber contacts the pharmacy to verify what happened.
  3. Chamber updates the shift in one of three ways:
     - *Pharmacy is actually open:* status goes back to `Active`; feedback becomes `resolved` or `dismissed`.
     - *Backup pharmacy assigned:* status moves to `Reassigned`, replacement shift is verified and published; feedback becomes `resolved`.
     - *Pharmacy is closed and no backup exists:* status moves to `Cancelled`; feedback becomes `resolved`.
- **Result:** The database matches reality and the feedback ticket is closed.

#### UC-07: Check Duty Load Balance
- **Actor:** Ankara Chamber of Pharmacists
- **Goal:** Check if night shifts are shared fairly across pharmacies over 30 days.
- **Preconditions:** 30 days of shifts are loaded in `duty_shift`.
- **Main Steps:**
  1. Chamber picks a date range and district (`Çankaya`, `Yenimahalle`, or both).
  2. The system counts non-cancelled shifts for each pharmacy and calculates min, max, and average shift counts per district.
  3. The system returns a summary table to help plan next month's schedule.
- **Result:** Over-booked or under-booked pharmacies can be spotted before making the next roster.

#### UC-08: Generate Night Access & SDG Report
- **Actor:** Provincial Health Directorate
- **Goal:** Find underserved areas and calculate the local SDG 3.8 indicator per district and per night.
- **Preconditions:** `population_cell`, `duty_shift`, `pharmacy`, and road network data are ready.
- **Main Steps:**
  1. Analyst selects the 7-night week and the 2 km road distance threshold.
  2. For each night, the system takes active verified pharmacies and checks which `population_cell` hexagons are within 2 km on the road network (evaluating night by night, following Roubin et al., 2025).
  3. The system calculates covered population, uncovered population, and the **Night-time pharmacy access rate** (`covered_pop / total_pop * 100`) per district and per night.
  4. Uncovered cells are ordered by population so the biggest gaps are easy to see.
- **Result:** District-by-night SDG 3.8 report and a list of underserved cells.

#### UC-09: Evaluate Bus Stop Coverage
- **Actor:** EGO Transit Authority
- **Goal:** Find on-duty pharmacies that do not have a bus stop within 300 m (SDG 11.2.1).
- **Preconditions:** `pharmacy`, `duty_shift`, `bus_stop`, and `pharmacy_bus_stop` are loaded.
- **Main Steps:**
  1. EGO planner picks a night or the full week and uses the 300 m threshold.
  2. The system joins active `duty_shift` rows with `pharmacy_bus_stop` and finds pharmacies with zero bus stops within 300 m.
  3. The system lists those pharmacies, their district, and the distance to the closest stop.
- **Result:** EGO gets a clear list of on-duty pharmacies with weak bus access.

---

## 5. Tables and Data Rules (Link to ER Diagram and W3)

The database has **7 tables** (6 main entities + 1 link table for the many-to-many relationship between pharmacies and bus stops). This satisfies the "at least 5 entities" rule and lets every table hold at least 200 rows in W3.

| Table | Role | Primary Key | Foreign Key(s) | Geometry (SRID 4326) | Notes & Expected W3 Size |
|---|---|---|---|---|---|
| `pharmacy` | Main entity | `pharmacy_id` | - | `Point` | `district IN ('Çankaya', 'Yenimahalle')`; real OSM pharmacies (topped up and marked `is_synthetic` if under 200). |
| `duty_shift` | Main entity | `shift_id` | `pharmacy_id` -> `pharmacy` | - | `end_time > start_time`; 7 status values (NFR-04); `verification_status` (`Unverified`, `Verified`, `Disputed`); 336+ rows. |
| `bus_stop` | Main entity | `stop_id` | - | `Point` | Real EGO bus stops inside Çankaya and Yenimahalle (hundreds of rows). |
| `population_cell` | Main entity | `cell_id` | - | `Polygon` | 500 m hexagons clipped to the study area with WorldPop population >= 0 (hundreds of rows). |
| `access_query` | Main entity | `query_id` | `cell_id` -> `population_cell`<br>`recommended_pharmacy_id` -> `pharmacy` | - | Anonymous query log (500 generated rows); no personal or health data. |
| `feedback` | Main entity | `feedback_id` | `shift_id` -> `duty_shift` | - | Citizen reports (250 generated rows); `report_type` and `review_status` checked by constraint. |
| `pharmacy_bus_stop` | M:N link table | `(pharmacy_id, stop_id)` | `pharmacy_id` -> `pharmacy`<br>`stop_id` -> `bus_stop` | - | Pharmacy-stop pairs within 500 m with `walk_distance_m >= 0` (hundreds of rows). |

**Note on roads:** OpenStreetMap road edges (`road_edge`) will also be loaded into PostGIS in W3 so `pgRouting` can compute road distances. Because it is a routing layer rather than a business entity, it is not drawn as a box in the ER diagram.

---

## 6. Planned W3 Queries and Acceptance Checks

| Planned W3 Query | Use Case | Requirements | SDG / Paper Connection | What a correct result looks like |
|---|---|---|---|---|
| **Q1:** 3 nearest active, verified on-duty pharmacies tonight | UC-01 | FR-03, FR-04, NFR-01, NFR-08 | SDG 3.8.1; Roubin et al. (2025) time-filtered supply | Returns at most 3 rows, all `Active` and `Verified`, sorted by road distance in meters. |
| **Q2:** Uncovered 500 m cells (> 2 km) and total affected population for a night | UC-08 | FR-06, NFR-01 | SDG 3.8.1; Roubin et al. (2025) night gaps | Returns uncovered cell IDs, cell count, and total population for that night. |
| **Q3:** Local SDG indicator (% population within 2 km by district and night) | UC-08 | FR-07, NFR-01, NFR-05 | SDG 3.8 / 3.8.1 & 3.b.3; center vs. outer areas | Returns `district`, `shift_date`, `covered_pop`, `total_pop`, and `access_rate_pct` (0-100%). |
| **Q4:** Monthly duty balance (shift count per pharmacy in 30 days) | UC-07 | FR-08, NFR-04 | Fairness (Ethics) | Ignores `Cancelled` shifts; returns shift counts per pharmacy and district averages. |
| **Q5:** Active on-duty pharmacies with no EGO bus stop within 300 m | UC-09 | FR-05, FR-09, NFR-01 | SDG 11.2.1 (public transport) | Lists pharmacies that have 0 linked bus stops <= 300 m in `pharmacy_bus_stop`. |
| **Q6 (Bonus):** Shifts that got "closed" reports and their review status | UC-02, UC-06 | FR-10, FR-11, NFR-08 | Roubin et al. (2025) verified hours | Shows reported shifts, number of reports, and current shift/review status. |

---

## 7. Main Assumptions

1. **2 km road distance:** Used as a practical night access limit for someone without a car (about 25-30 minutes walking or a short ride). It is an analysis choice for this project, not an official medical standard.
2. **300 m bus stop distance:** Commonly used walking distance to a bus stop in city planning (fits SDG 11.2.1).
3. **500 m hexagons:** Hexagons fit WorldPop 100 m raster aggregation well and are wide enough to hide a person's exact home address for KVKK privacy.
4. **Real vs. synthetic records:** Real OSM, EGO, WorldPop, and sampled duty lists are used first. Extra generated rows needed to reach 200 rows per table are marked with `is_synthetic` so results stay honest.
5. **E2SFCA option:** Even though the main report uses a simple 2 km threshold so it is easy to read, keeping `population_cell`, active `duty_shift`, and road distances in the same database allows calculating an E2SFCA score (like Roubin et al., 2025) later without changing the tables.
