# Design Diagrams (W2)

This folder has the Entity-Relationship (ER) diagram and three UML design diagrams for the **Night Pharmacy Access** project. Each diagram is saved in three formats:

- **Mermaid** (shown below directly on GitHub)
- **draw.io (`.drawio`)** files (can be opened and edited at https://app.diagrams.net/)
- **PNG and SVG** images (for the final report)

| Diagram | Editable File | Vector | Image |
|---|---|---|---|
| 1. Entity-Relationship Diagram | [er_diagram.drawio](./er_diagram.drawio) | [er_diagram.svg](./er_diagram.svg) | [er_diagram.png](./er_diagram.png) |
| 2. Use-Case Diagram | [use_case_diagram.drawio](./use_case_diagram.drawio) | [use_case_diagram.svg](./use_case_diagram.svg) | [use_case_diagram.png](./use_case_diagram.png) |
| 3. State-Machine Diagram (`DutyShift`) | [state_machine_diagram.drawio](./state_machine_diagram.drawio) | [state_machine_diagram.svg](./state_machine_diagram.svg) | [state_machine_diagram.png](./state_machine_diagram.png) |
| 4. Sequence Diagram (`UC-01`) | [sequence_diagram.drawio](./sequence_diagram.drawio) | [sequence_diagram.svg](./sequence_diagram.svg) | [sequence_diagram.png](./sequence_diagram.png) |

---

## 1. Entity-Relationship Diagram

The database has **7 tables** (6 main entities + 1 link table `pharmacy_bus_stop` for the many-to-many relation between pharmacies and EGO bus stops).

Main design points:
- **Separate shift table:** Based on Roubin et al. (2025), night duty hours are kept in `duty_shift` instead of inside `pharmacy`, so queries filter active and verified shifts for that night.
- **Optional pharmacy link (`0..1`):** `access_query.recommended_pharmacy_id` is nullable because when no active verified pharmacy is found, the query is still logged with `NULL` (`0..1` on the `pharmacy` side).
- **Privacy (KVKK 6698):** `access_query` only keeps the 500 m `population_cell` ID (`cell_id`), with no user ID, exact GPS point, or health data.
- **District column:** `district` is kept as a text column (`'Çankaya'`, `'Yenimahalle'`) instead of a separate table, since there are only 2 districts in the study area (25 in Ankara) and each table needs at least 200 rows.
- **Road network:** OpenStreetMap roads (`road_edge`) are loaded separately into PostGIS for `pgRouting` in `EPSG:32636` in W3.

![Entity-Relationship Diagram](./er_diagram.png)

```mermaid
erDiagram
    POPULATION_CELL {
        int cell_id PK
        varchar district
        int population
        geometry geom "POLYGON (EPSG:4326)"
    }
    ACCESS_QUERY {
        serial query_id PK
        int cell_id FK
        int recommended_pharmacy_id FK "nullable"
        timestamp query_time
        numeric network_distance_m
        boolean within_2km
        boolean is_synthetic
    }
    PHARMACY {
        serial pharmacy_id PK
        varchar name
        text address
        varchar district
        varchar phone
        boolean is_synthetic
        geometry geom "POINT (EPSG:4326)"
    }
    DUTY_SHIFT {
        serial shift_id PK
        int pharmacy_id FK
        date shift_date
        timestamp start_time
        timestamp end_time
        varchar status
        varchar verification_status
        varchar source
        boolean is_synthetic
    }
    FEEDBACK {
        serial feedback_id PK
        int shift_id FK
        varchar report_type
        text note
        timestamp reported_at
        varchar review_status
        boolean is_synthetic
    }
    PHARMACY_BUS_STOP {
        int pharmacy_id PK,FK
        int stop_id PK,FK
        numeric walk_distance_m
    }
    BUS_STOP {
        serial stop_id PK
        varchar stop_name
        text route_codes
        varchar district
        geometry geom "POINT (EPSG:4326)"
    }

    POPULATION_CELL ||--o{ ACCESS_QUERY : "anonymises"
    PHARMACY |o--o{ ACCESS_QUERY : "recommends"
    PHARMACY ||--o{ DUTY_SHIFT : "assigned to"
    DUTY_SHIFT ||--o{ FEEDBACK : "receives"
    PHARMACY ||--o{ PHARMACY_BUS_STOP : "served by"
    BUS_STOP ||--o{ PHARMACY_BUS_STOP : "links to"
```

---

## 2. Use-Case Diagram

This diagram connects all **5 stakeholders** to the 9 use cases (`UC-01` to `UC-09`), matching the actor table in `docs/requirements.md`:
- `UC-05` connects both the **Ankara Chamber of Pharmacists** (prepares the draft schedule) and the **Provincial Health Directorate** (approves the schedule before e-Devlet publication).
- Mandatory steps (`Log Query to 500 m Cell`, `Calculate Road Distance`, and `Show 112 & Official e-Devlet Notice`) are shown as `<<include>>`.
- Optional nearby bus stops (`FR-05`) are shown as `<<extend>>`.

![Use-Case Diagram](./use_case_diagram.png)

```mermaid
flowchart LR
    Citizen(["Citizen"])
    Pharmacist(["Pharmacist"])
    Chamber(["Ankara Chamber<br/>of Pharmacists"])
    Health(["Provincial Health<br/>Directorate"])
    EGO(["EGO Transit<br/>Authority"])

    subgraph System["Night Pharmacy Access System"]
        UC01(("UC-01: Find Nearest<br/>On-Duty Pharmacies"))
        INC1(("Log Query to 500 m<br/>Cell (KVKK)"))
        INC2(("Calculate Road<br/>Distance (pgRouting)"))
        EXT1(("View Nearby Bus<br/>Stops (<= 300 m)"))
        INC112(("Show 112 & Official<br/>e-Devlet Notice"))
        UC02(("UC-02: Report Pharmacy<br/>Issue"))
        UC03(("UC-03: View Own<br/>Duty Schedule"))
        UC04(("UC-04: Request<br/>Shift Change"))
        UC07(("UC-07: Check Duty<br/>Load Balance (30 d)"))
        UC06(("UC-06: Review Shift<br/>Changes & Feedback"))
        UC05(("UC-05: Prepare & Approve<br/>Duty Schedule"))
        INC3(("Verify Duty Record"))
        UC08(("UC-08: Generate Night<br/>Access & SDG Report"))
        INC4(("Identify Uncovered<br/>Cells (> 2 km)"))
        UC09(("UC-09: Evaluate Bus<br/>Stop Coverage (<= 300 m)"))
    end

    Citizen --- UC01
    Citizen --- UC02
    Pharmacist --- UC03
    Pharmacist --- UC04
    UC07 --- Chamber
    UC06 --- Chamber
    UC05 --- Chamber
    UC05 --- Health
    UC08 --- Health
    UC09 --- EGO

    UC01 -. "<<include>>" .-> INC1
    UC01 -. "<<include>>" .-> INC2
    UC01 -. "<<include>>" .-> INC112
    EXT1 -. "<<extend>>" .-> UC01
    UC05 -. "<<include>>" .-> INC3
    UC08 -. "<<include>>" .-> INC4
```

---

## 3. State-Machine Diagram (`DutyShift`)

This diagram shows the 7 states of a `duty_shift` record (`Planned`, `Published`, `Active`, `UnderReview`, `Reassigned`, `Cancelled`, `Completed`):
- `Planned -> Published` requires `[approved by Directorate]` under Turkish pharmacy regulations.
- `Reassigned`, `Completed`, and `Cancelled` are end states (`archive`). When a shift is reassigned, the replacement pharmacy gets a new `duty_shift` record so it can become `Active` right away even after 19:00.
- If an `UnderReview` shift reaches morning (`endTime [08:30]`), it transitions to `Completed` so it does not stay stuck in review.

![State-Machine Diagram](./state_machine_diagram.png)

```mermaid
stateDiagram-v2
    [*] --> Planned : create
    Planned --> Published : publish [approved by Directorate]
    Published --> Active : startTime [19:00]
    Published --> Reassigned : approveChange [backup shift created]
    Published --> Cancelled : cancelShift [noReplacement]
    Active --> UnderReview : citizenReportClosed [openReports >= 1]
    UnderReview --> Active : chamberConfirmsOpen
    UnderReview --> Reassigned : assignBackup
    UnderReview --> Cancelled : confirmClosed
    UnderReview --> Completed : endTime [08:30]
    Active --> Completed : endTime [08:30]
    Reassigned --> [*] : archive [new shift created]
    Completed --> [*] : archive
    Cancelled --> [*] : archive
```

---

## 4. Sequence Diagram (`UC-01: Find Nearest On-Duty Pharmacies`)

This diagram shows what happens step by step when a citizen searches for an on-duty pharmacy at night. The user's real coordinate (`rawCoord`) is kept only in memory during KNN filtering and `pgRouting` so road distances and rankings stay accurate. Before writing any log row to `access_query`, `:PrivacyFilter` maps `rawCoord` to its containing 500 m `population_cell` (`cell_id`) and deletes `rawCoord` (KVKK 6698).

![Sequence Diagram](./sequence_diagram.png)

```mermaid
sequenceDiagram
    actor Citizen as :Citizen
    participant UI as :QueryInterface
    participant Privacy as :PrivacyFilter
    participant DB as :PostGISDatabase
    participant Routing as :RoutingEngine

    Citizen->>UI: 1: findNearestPharmacies(rawCoord, time)
    UI->>DB: 2: getActiveVerifiedKNN(rawCoord, time) [in memory]
    DB-->>UI: 2.1: return candidate pharmacies (Active, Verified)

    alt active verified pharmacies found
        UI->>Routing: 3: pgr_dijkstra(rawCoord, candidates)
        Routing-->>UI: 3.1: return top 3 ordered by network_distance_m
        UI->>DB: 4: getBusStopsWithin300m(top3Ids) [optional]
        DB-->>UI: 4.1: return nearby EGO bus stops & routes
        UI->>Privacy: 5: roundToCell(rawCoord)
        Privacy->>DB: 5.1: ST_Contains(population_cell, rawCoord)
        DB-->>Privacy: 5.1.1: return cell_id
        Privacy->>Privacy: 5.2: deleteRawCoord() [KVKK]
        Privacy-->>UI: 5.3: return cell_id
        UI->>DB: 6: insertAccessQuery(cell_id, top1_id, dist_m, within_2km)
        UI-->>Citizen: 7: showResults(top3, stops, 112 & e-Devlet notice)
    else no active verified pharmacy found
        UI->>Privacy: 3b: roundToCell(rawCoord)
        Privacy-->>UI: 3b.1: return cell_id [deleteRawCoord]
        UI->>DB: 4b: insertAccessQuery(cell_id, NULL, NULL, false)
        UI-->>Citizen: 5b: showWarning(check official e-Devlet list, call 112)
    end
```
