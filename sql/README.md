# Database Setup and SQL Queries (W3)

This folder contains the PostGIS + `pgRouting` database scripts and live query outputs for the **`gece_eczane`** database (PostgreSQL 18, PostGIS 3.6, pgRouting 4.0.1).

## Files

- [schema.sql](./schema.sql) - Creates PostGIS/pgRouting extensions, 7 main tables + `road_edge`/`road_vertex`, all PK/FK/CHECK constraints, GiST/B-tree indexes (including `EPSG:32636` functional GiST indexes), and the `feedback_closed_review` trigger (`FR-11`).
- [load_real_layers.sql](./load_real_layers.sql) - Loads real clipped layers from `data/processed/` (`pharmacy`, `bus_stop`, `pharmacy_bus_stop`, `population_cell`, `road_edge`, `road_vertex`).
- [seed_operational_data.sql](./seed_operational_data.sql) - Adds 6 real e-Devlet pharmacies not mapped in OSM (`is_synthetic = FALSE`), loads 2 real official e-Devlet nights (19-20 Dec 2026) + 28 synthetic nights (30 days total), 500 synthetic KVKK-safe `access_query` rows, and 250 synthetic `feedback` rows.
- [queries.sql](./queries.sql) - Parameterized (`\set threshold_m 2000`) row-count check + 5 main queries (`Q1`-`Q5`) + 1 bonus query (`Q6`).
- [query_results.txt](./query_results.txt) - Output from running `queries.sql` live on `gece_eczane` (runtime: 2.88 s on PostgreSQL 18).

## How to Run

From the repository root folder:

```bash
createdb -U postgres gece_eczane
psql -U postgres -d gece_eczane -f sql/schema.sql
psql -U postgres -d gece_eczane -f sql/load_real_layers.sql
psql -U postgres -d gece_eczane -f sql/seed_operational_data.sql
psql -U postgres -d gece_eczane -f sql/queries.sql
```

## Table Row Counts (>= 200 Rows Verified)

| Table | Total Rows | Real Rows | Synthetic Rows | Source |
|---|---:|---:|---:|---|
| `pharmacy` | 767 | 767 | 0 | OpenStreetMap (761 after dedup) + real e-Devlet geocoded (6) |
| `duty_shift` | 409 | 26 | 383 | Official e-Devlet (19-20 Dec 2026) + 28 synthetic nights |
| `bus_stop` | 2,370 | 2,370 | 0 | EGO bus stops dataset (clipped to study area, cleaned) |
| `pharmacy_bus_stop` | 8,951 | 8,951 | 0 | Straight-line `<= 500 m` pairs in `EPSG:32636` |
| `population_cell` | 3,426 | 3,426 | 0 | WorldPop 2020 100 m raster summed to 500 m hexagons (1,252,184 pop) |
| `access_query` | 500 | 0 | 500 | Synthetic population-weighted queries (includes 18 `NULL` fallback rows) |
| `feedback` | 250 | 0 | 250 | Synthetic citizen issue reports linked to `duty_shift` |
| `road_edge` | 51,233 | 51,233 | 0 | OpenStreetMap vehicle street network (noded for `pgRouting`) |

## Summary of Live Query Findings

- **Q1 (Nearest 3 on-duty pharmacies from Hacettepe Beytepe Campus on 19 Dec 2026, 23:00):** Closest active verified pharmacy is **Özek Eczanesi (Beytepe)** at `2,027.4 m` straight-line and `3,921.9 m` road distance (ratio `1.93`), followed by **Berilya Eczanesi (Ümitköy)** (`6,945.5 m`, ratio `1.65`) and **Taşkent Eczanesi** (`12,412.1 m`, ratio `1.75`).
- **Q2 (Uncovered cells > 2 km road distance on real e-Devlet night 19 Dec 2026):** **664** populated cells (**328,164 people**) in Çankaya and **436** populated cells (**285,577 people**) in Yenimahalle lie outside 2 km road distance (using the 150 m vertex-to-hexagon coverage rule).
- **Q3 (Local SDG 3.8 indicator - 7-night week):** Both real e-Devlet nights (19-20 Dec: `55.97%-58.55%` in Çankaya, `43.65%-44.24%` in Yenimahalle) exceed all 5 synthetic nights (`43.63%-52.50%` in Çankaya, `29.39%-40.78%` in Yenimahalle), about `7.2` percentage points higher on average in both districts. The gap between Çankaya and Yenimahalle ranges from `11.4` to `16.3` percentage points.
- **Q4 (30-day duty counts):** Excluding `Cancelled` (8), `Reassigned` (10), unverified `Planned` (13), and `Disputed` (1) rows leaves `377` valid verified shifts (`261` in Çankaya, `116` in Yenimahalle); `425` pharmacies had 0 shifts, `307` had 1, and `35` had 2.
- **Q5 (SDG 11.2.1 bus stop gaps <= 300 m straight-line):** During the 7-night week, **4** on-duty pharmacies (including real e-Devlet pharmacies **Panora Eczanesi** at `381.1 m` and **Ayçiçek Eczanesi** at `313.3 m`) had no EGO bus stop within 300 m; all 4 fall inside the official UN 500 m threshold.
- **Q6 (Closed reports):** Lists shifts with `"closed"` citizen feedback, including shift `#383` (`UnderReview`, 2 reports) which is filtered out by Q1's `WHERE` clause.
