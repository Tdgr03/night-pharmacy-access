# Night Pharmacy Access - GIS Project for Ankara

**GMT 352 Geographical Information Systems - Final Project**
Talha Doğru (2220674012) | Hacettepe University, Department of Geomatics Engineering

---

## 1. Problem Definition

When someone needs medicine late at night, they have to go to an on-duty pharmacy (*nöbetçi eczane*). The duty list changes every night and only a small number of pharmacies stay open across the city. If a person does not have a car (for example, an elderly person, a student living in a dorm, or a parent with a sick child), the closest open pharmacy can be several km away and hard to reach by public transport.

Right now, the duty list is shared only as a plain list of names and addresses. It does not show which neighborhoods are far from open pharmacies, how many people are left without easy access on a given night, or if the duty schedule is balanced between pharmacies.

In this project, I design a GIS database system that:

1. finds the nearest on-duty pharmacies for a given location and night,
2. shows which areas and how many people do not have easy access at night,
3. checks if the night-duty schedule is balanced across pharmacies,
4. produces a simple local metric connected to the UN Sustainable Development Goals (SDGs).

**Study area:** Çankaya and Yenimahalle districts in Ankara. I chose these two districts because they include both the busy city center and outer areas like Beytepe.
**Time frame:** Night duty hours (19:00-08:30). I use 1 week (7 nights) for night-by-night access maps and 30 days to check the monthly duty balance.

## 2. Related UN Sustainable Development Goals (SDGs)

| SDG | Target / Indicator | How this system helps |
|---|---|---|
| **SDG 3** Good Health and Well-being | **Target 3.8** - Access to essential health services and medicines for everyone.<br>**Indicator 3.8.1** - Coverage of essential health services. | Measures how well people can reach pharmacy services outside normal working hours. |
| | **Indicator 3.b.3 (indirect)** - Share of health facilities with essential medicines available. | Indirect link: 3.b.3 measures medicine availability inside facilities, while this system checks whether a pharmacy is reachable at night. |
| **SDG 11** Sustainable Cities and Communities | **Indicator 11.2.1** - Share of population with good access to public transport (official UN threshold: 500 m walking distance). | Links on-duty pharmacies to EGO bus stops using straight-line distance in `EPSG:32636` (300 m stricter check in Q5, compared with 500 m in the report). |

**Local indicator measured by the system:**

> **Night-time pharmacy access rate** = percentage of the population living within 2 km (road network distance) of at least one on-duty pharmacy, calculated for each district and each night.

Query `Q3` recalculates this rate per district and per night whenever a new duty list is loaded.

## 3. Literature Review (Scopus Article)

**Article:** Roubin, S., Holler, J., & Kedron, P. (2025). Urban-rural disparities in spatiotemporal accessibility of pharmacy care: a case study of Vermont, USA. *BMC Health Services Research*, 25, 1484. https://doi.org/10.1186/s12913-025-13653-1

**What the paper found:**
Roubin et al. (2025) studied how pharmacy access changes over both space and time using an adapted E2SFCA (Enhanced Two-Step Floating Catchment Area) method. Instead of assuming every pharmacy is always open, they collected real opening hours and pharmacist staffing data and evaluated access across days and hours of the week. Their results showed clear urban-rural differences: rural areas had significantly lower access than urban and micropolitan areas. Access dropped sharply on Saturdays and Sundays compared to weekdays, and rural areas had proportionately bigger weekend drops than urban areas. At night, almost all residents lacked access to a community pharmacy. Overall, the paper shows that static spatial maps overestimate real-world access when operating hours are ignored.

**How I used these findings in my design:**

- **Separate duty table for time:** Because static pharmacy points do not show real night access, I did not put duty info directly inside the `pharmacy` table. Instead, I created a `duty_shift` table with dates, start/end hours, and status. Every search filters for shifts that are active at that time.
- **District and night comparison:** Since the paper showed that outer areas face bigger gaps in off-hours, I included both central and outer areas (like Beytepe in Çankaya) and calculate the access rate separately for each district and night.
- **Population and supply together (E2SFCA idea):** By storing population in 500 m cells (`population_cell`), active shifts (`duty_shift`), and road distances, the database can calculate both the 2 km coverage rate and supply-to-demand ratios like 2SFCA/E2SFCA.
- **Checking if a pharmacy is really open:** In the paper, the authors checked real operating hours directly instead of trusting websites blindly. In my database, each `duty_shift` has `source` and `verification_status` fields, and citizens can send `feedback` if they find a pharmacy closed.

## 4. Legal Aspects

- **Personal data (KVKK, Law No. 6698):** Searching for medicine at night together with an exact location is sensitive personal data. Because of this, the system does not save user accounts, names, illnesses, medicine names, or prescriptions. The user's exact location is used only in memory during the search so distances stay accurate; when the query is saved to the database (`access_query`), only the 500 m grid cell (`cell_id`) is stored and the exact coordinate is deleted.
- **Official duty list and approval process:** Under Turkish pharmacy regulations (*Eczacılar ve Eczaneler Hakkında Yönetmelik* and the *Nöbetçi Eczanelerin Belirlenmesine İlişkin Kılavuz*, ECZ-KLVZ-09), the regional **Chamber of Pharmacists** (Ankara Eczacı Odası) decides the draft list of on-duty pharmacies and submits it to the **District and Provincial Health Directorate** (*İlçe ve İl Sağlık Müdürlüğü*) for approval. The duty schedule takes effect only after the Provincial Health Directorate approves it, and the approved list is published officially through **e-Devlet**. This system only displays the approved official list and does not replace it. Users are reminded to check the official e-Devlet list.
- **Data licenses:**
  - OpenStreetMap (pharmacies and roads): ODbL license, attribution will be given.
  - WorldPop (population): open license (CC BY 4.0), attribution will be given.
  - EGO bus stops: taken from the course dataset.
  - Duty lists: sample nights are collected manually from the official **e-Devlet** on-duty pharmacy list (not scraped from news websites).

## 5. Ethical Aspects

- **Privacy:** Only the minimum needed data is saved, and saved query locations are kept anonymous in 500 m cells.
- **Avoiding harm from wrong info:** Wrong information at night can put a sick person in a hard situation. Each shift has a verification status, and users can report if an on-duty pharmacy was actually closed.
- **Fairness:** The duty-load query is only for checking if shifts are spread fairly across pharmacies, not to rank or blame pharmacists.
- **Emergencies:** This system is not for emergencies. Every search result shows a clear warning to call **112** in an emergency.
- **Equal access:** Access results are looked at together with population counts, so crowded areas with poor night coverage stand out in maps and tables.

## 6. Scope and Limitations

- **Included:** pharmacy locations, night-duty schedule, population grid, EGO bus stops, road network distance, and user feedback about closed pharmacies.
- **Not included:** prescriptions, medicine stock, hospital emergency rooms, live traffic, and bus timetable (GTFS) data.
- **Note on EGO bus stops at night:** Duty hours run from 19:00 to 08:30 (and all day on Sundays), so regular EGO bus lines still operate during the evening (19:00-24:00) and early morning (06:00-08:30). However, most bus lines in Ankara stop running between 00:00 and 06:00. Because the EGO dataset only includes static stop locations and route codes (no GTFS schedules), the 300 m straight-line check measures physical stop infrastructure instead of post-midnight bus frequency. Adding GTFS night-line schedules is planned for future work.

## 7. Planned Data Sources

| Data | Source | Real or Synthetic? |
|---|---|---|
| Pharmacies | OpenStreetMap (`amenity=pharmacy`) | Real |
| Bus stops | EGO bus stop dataset | Real |
| Population | WorldPop 100 m raster summed into 500 m hexagons | Real |
| Road network | OpenStreetMap (for `pgRouting`) | Real |
| Night-duty schedule | Manual sample from official **e-Devlet** lists + generated nights to reach 30 days | Real + synthetic |
| Access queries and feedback | Generated for testing | Synthetic |

## 8. Repository Structure

```
night-pharmacy-access/
├── README.md                    Problem, SDGs, Scopus paper, legal and ethical notes (W1)
├── docs/
│   └── requirements.md          Mini-world, stakeholders, Requirements I and II (W1-W2)
├── diagrams/
│   ├── README.md                Diagram explanations and Mermaid versions (W2)
│   ├── er_diagram.*             ER diagram (.drawio, .svg, .png)
│   ├── use_case_diagram.*       Use-case diagram (.drawio, .svg, .png)
│   ├── state_machine_diagram.*  State-machine diagram for DutyShift (.drawio, .svg, .png)
│   └── sequence_diagram.*       Sequence diagram for nearest pharmacy search (.drawio, .svg, .png)
├── data/
│   └── processed/               Clipped real GIS layers (pharmacies, EGO stops, 500 m hex grid, roads) (W3)
├── qgis/
│   └── night_pharmacy_access.qgz QGIS project connected to local PostGIS database gece_eczane (no saved password)
├── sql/
│   ├── README.md                Database setup steps, row counts and query findings (W3)
│   ├── schema.sql               PostGIS + pgRouting table definitions and indexes (W3)
│   ├── load_real_layers.sql     Loader for real OSM, EGO and WorldPop layers (W3)
│   ├── seed_operational_data.sql 2 real e-Devlet nights + 28 synthetic nights, queries and feedback (W3)
│   ├── queries.sql              Row check + Q1-Q6 spatial and analytical queries (W3)
│   └── query_results.txt        Live PostgreSQL 18 / PostGIS 3.6 / pgRouting 4.0.1 output (W3)
└── report/
    ├── GMT352_Final_Report_Talha_Dogru_2220674012.pdf  Final report (9 pages, ready for submission)
    ├── final_report.html                               Editable HTML source (opens in browser or Word)
    └── figures/                                        19 Dec access map and 7-night SDG chart (PNG)
```

## 9. Schedule

| Week | Date | Task | Status |
|---|---|---|---|
| W1 | 8 December | GitHub repo, SDGs, Scopus paper, problem definition, legal/ethical notes, Requirements - I | Done |
| W2 | 15 December | Requirements - II, ER diagram and 3 UML diagrams | Done |
| W3 | 22 December | Database setup in PostGIS and sample queries | Done |
| Final | 27 December | Final report (max 10 pages) | Done (9 pages) |

