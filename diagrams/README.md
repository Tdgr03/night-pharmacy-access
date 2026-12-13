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
- **Privacy (KVKK 6698):** `access_query` only keeps the 500 m `population_cell` ID (`cell_id`), with no user ID, exact GPS point, or health data.
- **District column:** `district` is kept as a text column (`'Çankaya'`, `'Yenimahalle'`) instead of a separate table, since there are only 2 districts in the study area (25 in Ankara) and each table needs at least 200 rows.
- **Road network:** OpenStreetMap roads (`road_edge`) are loaded separately into PostGIS for `pgRouting` in W3.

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
        int recommended_pharmacy_id FK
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
    PHARMACY ||--o{ ACCESS_QUERY : "recommends"
    PHARMACY ||--o{ DUTY_SHIFT : "assigned to"
    DUTY_SHIFT ||--o{ FEEDBACK : "receives"
    PHARMACY ||--o{ PHARMACY_BUS_STOP : "served via"
    BUS_STOP ||--o{ PHARMACY_BUS_STOP : "links to"
```

---

## 2. Use-Case Diagram

This diagram connects all **5 stakeholders** to the 9 use cases (`UC-01` to `UC-09`), together with required `<<include>>` steps (500 m privacy rounding, road distance, shift verification, finding uncovered cells) and optional `<<extend>>` parts (nearby bus stops and the 112 / official list notice).

![Use-Case Diagram](./use_case_diagram.png)

```mermaid
flowchart LR
    Citizen(["Citizen<br/>(Patient / Family)"])
    Pharmacist(["Pharmacist"])
    Chamber(["Ankara Chamber<br/>of Pharmacists"])
    Health(["Provincial Health<br/>Directorate"])
    EGO(["EGO Transit<br/>Authority"])

    subgraph System["Night Pharmacy Access System"]
        UC01(("UC-01: Find Nearest<br/>On-Duty Pharmacies"))
        INC1(("Round Location to<br/>500 m Cell (KVKK)"))
        INC2(("Calculate Road-Network<br/>Distance (pgRouting)"))
        EXT1(("View Nearby EGO<br/>Bus Stops (<= 300 m)"))
        EXT2(("Show 112 & Official<br/>List Notice"))
        UC02(("UC-02: Report Pharmacy<br/>Issue"))
        UC03(("UC-03: View Own<br/>Duty Schedule"))
        UC04(("UC-04: Request<br/>Shift Change"))
        UC05(("UC-05: Manage<br/>Duty Schedule"))
        INC3(("Verify Duty Record"))
        UC06(("UC-06: Review Shift<br/>Changes & Feedback"))
        UC07(("UC-07: Check Duty<br/>Load Balance"))
        UC08(("UC-08: Generate Night<br/>Access & SDG Report"))
        INC4(("Identify Underserved<br/>Cells (> 2 km)"))
        UC09(("UC-09: Evaluate Bus<br/>Stop Coverage"))
    end

    Citizen --- UC01
    Citizen --- UC02
    Pharmacist --- UC03
    Pharmacist --- UC04
    UC05 --- Chamber
    UC06 --- Chamber
    UC07 --- Chamber
    UC08 --- Health
    UC09 --- EGO

    UC01 -. "<<include>>" .-> INC1
    UC01 -. "<<include>>" .-> INC2
    EXT1 -. "<<extend>>" .-> UC01
    EXT2 -. "<<extend>>" .-> UC01
    UC05 -. "<<include>>" .-> INC3
    UC08 -. "<<include>>" .-> INC4
```

---

## 3. State-Machine Diagram (`DutyShift`)

This diagram shows the 7 possible states of a `duty_shift` record (`Planned`, `Published`, `Active`, `UnderReview`, `Reassigned`, `Cancelled`, `Completed`). Only verified `Active` shifts are shown to citizens as confirmed open pharmacies. If a user reports a pharmacy as closed, the shift moves to `UnderReview` until the Chamber checks it.

![State-Machine Diagram](./state_machine_diagram.png)

```mermaid
stateDiagram-v2
    [*] --> Planned : createShift
    Planned --> Published : publishSchedule [verified = true]
    Published --> Active : startTimeReached [time = 19:00]
    Published --> Reassigned : approveShiftChange / assignReplacement
    Published --> Cancelled : cancelShift [noReplacement]
    Reassigned --> Published : republishShift [verified = true]
    Active --> UnderReview : citizenReportsClosed [openReports >= 1]
    UnderReview --> Active : chamberConfirmsOpen
    UnderReview --> Reassigned : chamberAssignsBackup
    UnderReview --> Cancelled : chamberConfirmsClosed
    Active --> Completed : endTimeReached [time = 08:30]
    Completed --> [*] : archive
    Cancelled --> [*] : archive
```

---

## 4. Sequence Diagram (`UC-01: Find Nearest On-Duty Pharmacies`)

This diagram shows what happens step by step when a citizen searches for an on-duty pharmacy at night. First, the exact location is matched to a 500 m `population_cell` and deleted before logging (KVKK 6698). Then PostGIS finds active and verified candidates with KNN, `pgRouting` calculates road distances, nearby EGO bus stops within 300 m are added, and the top 3 results are shown with the 112 and official-list notice.

![Sequence Diagram](./sequence_diagram.png)

```mermaid
sequenceDiagram
    actor Citizen as :Citizen
    participant UI as :QueryInterface
    participant Privacy as :PrivacyFilter
    participant DB as :PostGISDatabase
    participant Routing as :RoutingEngine

    Citizen->>UI: 1: findNearestPharmacies(rawCoord, currentTime)
    UI->>Privacy: 1.1: anonymiseLocation(rawCoord)
    Privacy->>DB: 1.2: ST_Contains(population_cell, rawCoord)
    DB-->>Privacy: 1.2.1: return cell_id, cellCentroid
    Privacy->>Privacy: 1.3: discardRawCoord() [KVKK 6698]
    Privacy-->>UI: 1.4: return cell_id, cellCentroid

    UI->>DB: 2: queryActiveVerifiedKNN(cellCentroid, currentTime)
    DB-->>UI: 2.1: return candidate pharmacies (Active, Verified)

    alt active, verified on-duty pharmacies found
        UI->>Routing: 3: pgr_dijkstra(cellCentroid, candidatePharmacies)
        Routing-->>UI: 3.1: return top 3 ordered by network_distance_m
        UI->>DB: 4: getBusStopsWithin300m(top3PharmacyIds)
        DB-->>UI: 4.1: return nearby EGO bus stops & route_codes
        UI->>DB: 5: insertAccessQuery(cell_id, top1_id, dist_m, within_2km)
        UI-->>Citizen: 6: showTop3(pharmacies, distances, stops, 112 notice)
    else no active, verified pharmacy found
        UI->>DB: 3b: insertAccessQuery(cell_id, NULL, NULL, within_2km=false)
        UI-->>Citizen: 4b: showFallback(official Chamber list & call 112)
    end
```
