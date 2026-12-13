# Night Pharmacy Access – GIS-Based Night-Time Access to Pharmacies in Ankara

**GMT 352 Geographical Information Systems – Final Project**
Talha Doğru (2220674012) · Hacettepe University, Department of Geomatics Engineering

---

## 1. Problem Definition

When someone needs medicine at night, the only option is an on-duty pharmacy (*nöbetçi eczane*). The duty list changes every night, and only a small number of pharmacies are open at the same time across the city. For a person without a car (an elderly resident, a student in a dormitory, a parent with a sick child), the nearest on-duty pharmacy may be several kilometres away and difficult to reach by public transport.

Today the duty list is published as a plain list of names and addresses. It does not show **where** people are left without access, **how many** people are affected on a given night, or whether the duty schedule is spatially balanced.

This project designs a GIS-based database system that:

1. finds the nearest on-duty pharmacies for a given location and night,
2. identifies areas and populations without night-time pharmacy access,
3. evaluates the spatial and temporal balance of the duty schedule,
4. produces an indicator that supports monitoring of the related SDG targets.

**Study area:** Çankaya and Yenimahalle districts, Ankara (covering both dense urban neighbourhoods and peripheral areas such as Beytepe).
**Time frame:** duty hours (19:00–08:30), one sample week for access mapping and a 30-day window for duty-load balance.

## 2. Related UN Sustainable Development Goals

| SDG | Target / indicator | Contribution of the system |
|---|---|---|
| **SDG 3** Good Health and Well-being | **Target 3.8** – universal health coverage, including access to essential medicines for all.<br>**Indicator 3.8.1** – Coverage of essential health services. | Measures the *spatial access* component of essential health services outside working hours. |
| | **Indicator 3.b.3** – Proportion of health facilities that have a core set of relevant essential medicines available and affordable on a sustainable basis. | Shows whether a facility that dispenses medicines is actually reachable at night. |
| **SDG 11** Sustainable Cities and Communities | **Indicator 11.2.1** – Proportion of population that has convenient access to public transport, by sex, age and persons with disabilities. | Links on-duty pharmacies to nearby bus stops to evaluate access for people without a car. |

**Local indicator proposed by this project:**

> *Night-time pharmacy access rate* = share of the population living within 2 km (network distance) of at least one on-duty pharmacy, calculated per district and per night.

This indicator can be reported regularly and compared across districts and nights, which supports SDG 3.8 at the local level.

## 3. Literature Basis (Scopus Article)

**Reference:** Roubin, S., Holler, J., & Kedron, P. (2025). Urban-rural disparities in spatiotemporal accessibility of pharmacy care: a case study of Vermont, USA. *BMC Health Services Research*, 25, 1484. https://doi.org/10.1186/s12913-025-13653-1

**Summary of the paper:**
Roubin et al. (2025) examine how pharmacy access changes across both space and time using an adapted Enhanced Two-Step Floating Catchment Area (E2SFCA) method. Instead of assuming all pharmacies are always open, they collected actual opening hours and pharmacist staffing data and evaluated accessibility hour by hour across the week. Their results show that static spatial maps overestimate access: rural areas already had 28% lower weekday access than non-rural areas, and the gap widened to 31% on Saturdays and 40% on Sundays. Between 22:00 and 07:00, virtually the entire study population lacked access to a community pharmacy.

**How the paper's findings are used in this design:**

- **Time-dependent supply in the schema:** Because static pharmacy points give an unrealistic picture of access, on-duty availability is modelled in a separate `duty_shift` entity with explicit date, start/end timestamps, and lifecycle state. Every citizen query and access calculation filters for active shifts at the requested time.
- **Core vs. periphery and night-by-night comparison:** Following the paper's finding that temporal gaps hit peripheral areas harder, the study area includes both central urban areas and peripheral zones (such as Beytepe in Çankaya) and computes the access indicator separately per district and per night rather than as a single static average.
- **Demand-to-supply structure (E2SFCA-ready):** Storing gridded population (`population_cell`), active shifts (`duty_shift`), and network distances supports both the 2 km coverage indicator and supply-to-population ratios similar to 2SFCA/E2SFCA.
- **Verification of operating status:** Roubin et al. (2025) relied on direct verification of operating hours rather than unverified web listings. To reflect that real-world constraint, each `duty_shift` stores a `source` and `verification_status`, and a `feedback` table lets citizens flag a pharmacy found closed so the schedule can be checked.

## 4. Legal Aspects

- **Personal data (KVKK, Law No. 6698):** A location searched at night together with the need for medicine is sensitive. The system does not store any health information (illness, medicine, prescription). Query locations are generalised to a 500 m grid cell, and no user identity is stored.
- **Duty schedule:** Night-duty schedules are set by the regional chamber of pharmacists (Ankara Chamber of Pharmacists) under national pharmacy regulations. The system **displays** the official schedule; it does not create or replace it. Users are told to confirm with the official list.
- **Data licences:**
  - OpenStreetMap data (pharmacies, roads): ODbL, attribution required.
  - WorldPop population data: open licence (CC BY 4.0), attribution required.
  - EGO bus stop data: provided by the course.
  - Duty lists are collected manually from published lists; no automated scraping of websites is performed.

## 5. Ethical Aspects

- **Privacy by design:** minimum data is collected; locations are anonymised to 500 m cells (see Section 4).
- **Accuracy and harm:** wrong information at night can cause real harm. Every duty record carries a verification status, and users can report a pharmacy that was found closed.
- **Fairness:** the duty-load analysis is used to support a balanced schedule, not to rank or shame individual pharmacists.
- **Emergencies:** the system is not an emergency service. It always shows a reminder to call **112** in an emergency.
- **Equity:** results are evaluated together with population, so that areas with many residents and no access are made visible.

## 6. Scope and Limitations

**Included:** pharmacy locations, night-duty schedule, population distribution, bus stops, road network distance, citizen feedback on closed pharmacies.

**Not included:** prescriptions, medicine stock, hospital emergency departments, real-time traffic.

## 7. Planned Data Sources

| Data | Source | Type |
|---|---|---|
| Pharmacy locations | OpenStreetMap (`amenity=pharmacy`) | Real |
| Bus stops | EGO bus stops dataset | Real |
| Population | WorldPop 100 m raster, aggregated to a 500 m hexagonal grid | Real |
| Road network | OpenStreetMap (for `pgRouting`) | Real |
| Night-duty schedule | Published daily lists for sample nights + generated records | Real + artificial |
| Access queries, feedback | Generated for testing | Artificial |

## 8. Repository Structure

```
night-pharmacy-access/
├── README.md              Problem definition, SDGs, Scopus paper, legal and ethical aspects (W1)
├── docs/
│   └── requirements.md    Mini-world, stakeholders, Requirements-I and Requirements-II (W1–W2)
├── diagrams/
│   ├── README.md          Overview and Mermaid versions of all four diagrams (W2)
│   ├── er_diagram.*       Entity-Relationship diagram (.drawio, .svg, .png)
│   ├── use_case_diagram.* Use-case diagram (.drawio, .svg, .png)
│   ├── state_machine_diagram.* State-machine diagram for DutyShift (.drawio, .svg, .png)
│   └── sequence_diagram.* Sequence diagram for nearest-pharmacy search (.drawio, .svg, .png)
├── data/                  Raw and processed datasets (W3)
├── sql/                   Schema, sample data and queries (W3)
└── report/                Final report (max. 10 pages)
```

## 9. Timeline

| Week | Date | Deliverable | Status |
|---|---|---|---|
| W1 | 8 December | Repository, SDG investigation, Scopus paper, problem definition, legal/ethical aspects, Requirements – I | Done |
| W2 | 15 December | Requirements – II, ER diagram and three UML design diagrams | Done |
| W3 | 22 December | Database realisation (PostGIS) and sample queries | Planned |
| Final | 27 December | Final report (max. 10 pages) | Planned |
