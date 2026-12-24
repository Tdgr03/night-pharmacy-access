-- Night Pharmacy Access - Sample Spatial & Analytical Queries (W3)
-- GMT 352 Geographical Information Systems | Talha Dogru (2220674012)
-- Database: gece_eczane (PostgreSQL 18 + PostGIS + pgRouting)
-- Storage CRS: EPSG:4326 | Metric calculations: EPSG:32636 (UTM 36N)

-- Parameterized road-network distance threshold in meters (default: 2000 m)
\set threshold_m 2000

-- ============================================================================
-- TABLE ROW COUNT CHECK (Verifies >= 200 rows per main table)
-- ============================================================================
SELECT 'pharmacy'          AS table_name, COUNT(*) AS row_count, COUNT(*) FILTER (WHERE is_synthetic) AS synthetic_rows FROM pharmacy
UNION ALL
SELECT 'duty_shift',        COUNT(*), COUNT(*) FILTER (WHERE is_synthetic) FROM duty_shift
UNION ALL
SELECT 'bus_stop',          COUNT(*), 0 FROM bus_stop
UNION ALL
SELECT 'pharmacy_bus_stop', COUNT(*), 0 FROM pharmacy_bus_stop
UNION ALL
SELECT 'population_cell',   COUNT(*), 0 FROM population_cell
UNION ALL
SELECT 'access_query',      COUNT(*), COUNT(*) FILTER (WHERE is_synthetic) FROM access_query
UNION ALL
SELECT 'feedback',          COUNT(*), COUNT(*) FILTER (WHERE is_synthetic) FROM feedback
UNION ALL
SELECT 'road_edge',         COUNT(*), 0 FROM road_edge
ORDER BY table_name;


-- ============================================================================
-- Q1 (UC-01 / FR-03, FR-04, FR-05, NFR-01, NFR-08):
-- Nearest 3 active, verified on-duty pharmacies for a given location & night
-- Uses real location in memory (e.g., Hacettepe Beytepe Campus: 32.7350, 39.8658)
-- PostGIS KNN (<->) shortlist -> pgRouting pgr_dijkstra -> nearby EGO bus stops
-- ============================================================================
WITH user_input AS (
    SELECT
        ST_SetSRID(ST_MakePoint(32.7350, 39.8658), 4326) AS user_geom,
        TIMESTAMP '2026-12-19 23:00:00'                  AS query_ts
),
user_vertex AS (
    SELECT rv.vertex_id AS start_vid
    FROM user_input ui
    CROSS JOIN LATERAL (
        SELECT vertex_id
        FROM road_vertex
        ORDER BY geom <-> ui.user_geom
        LIMIT 1
    ) rv
),
knn_candidates AS (
    SELECT
        p.pharmacy_id,
        p.name,
        p.address,
        p.district,
        p.phone,
        ds.shift_id,
        ds.shift_date,
        ST_Distance(ST_Transform(p.geom, 32636), ST_Transform(ui.user_geom, 32636)) AS straight_m,
        (
            SELECT rv.vertex_id
            FROM road_vertex rv
            ORDER BY rv.geom <-> p.geom
            LIMIT 1
        ) AS end_vid
    FROM pharmacy p
    JOIN duty_shift ds ON ds.pharmacy_id = p.pharmacy_id
    CROSS JOIN user_input ui
    WHERE ds.status = 'Active'
      AND ds.verification_status = 'Verified'
      AND ui.query_ts BETWEEN ds.start_time AND ds.end_time
    ORDER BY p.geom <-> ui.user_geom
    LIMIT 10
),
routed AS (
    SELECT
        d.end_vid,
        ROUND(d.agg_cost::NUMERIC, 1) AS network_distance_m
    FROM pgr_dijkstra(
        'SELECT edge_id AS id, source, target, cost, reverse_cost FROM road_edge',
        (SELECT start_vid FROM user_vertex),
        (SELECT ARRAY_AGG(DISTINCT end_vid) FROM knn_candidates),
        directed := FALSE
    ) d
    WHERE d.edge = -1
),
nearby_stops AS (
    SELECT
        pbs.pharmacy_id,
        COUNT(*) AS stops_within_300m,
        STRING_AGG(bs.stop_name || ' [' || COALESCE(bs.route_codes, '-') || '] (' || ROUND(pbs.walk_distance_m) || ' m)', '; ' ORDER BY pbs.walk_distance_m) AS ego_stops
    FROM pharmacy_bus_stop pbs
    JOIN bus_stop bs ON bs.stop_id = pbs.stop_id
    WHERE pbs.walk_distance_m <= 300
    GROUP BY pbs.pharmacy_id
)
SELECT
    c.pharmacy_id,
    c.name                                AS pharmacy_name,
    c.district,
    c.address,
    ROUND(c.straight_m::NUMERIC, 1)       AS straight_distance_m,
    r.network_distance_m,
    (r.network_distance_m <= :threshold_m) AS within_2km,
    COALESCE(ns.stops_within_300m, 0)     AS bus_stops_300m,
    COALESCE(LEFT(ns.ego_stops, 120), 'No stop within 300 m') AS nearest_bus_stops,
    'Verify with official e-Devlet list. Call 112 in emergencies.' AS legal_notice
FROM knn_candidates c
JOIN routed r ON r.end_vid = c.end_vid
LEFT JOIN nearby_stops ns ON ns.pharmacy_id = c.pharmacy_id
ORDER BY r.network_distance_m ASC
LIMIT 3;


-- ============================================================================
-- Q2 (UC-08 / FR-06, NFR-01):
-- Uncovered 500 m population cells (> 2 km road distance) and affected population
-- for a real e-Devlet night (2026-12-19)
-- ============================================================================
WITH active_pharmacy_vertices AS (
    SELECT DISTINCT
        (
            SELECT rv.vertex_id
            FROM road_vertex rv
            ORDER BY rv.geom <-> p.geom
            LIMIT 1
        ) AS vid
    FROM pharmacy p
    JOIN duty_shift ds ON ds.pharmacy_id = p.pharmacy_id
    WHERE ds.shift_date = DATE '2026-12-19'
      AND ds.status IN ('Active', 'Completed', 'Published')
      AND ds.verification_status = 'Verified'
),
reachable_vertices AS (
    SELECT DISTINCT dd.node AS vertex_id
    FROM pgr_drivingDistance(
        'SELECT edge_id AS id, source, target, cost, reverse_cost FROM road_edge',
        (SELECT ARRAY_AGG(vid) FROM active_pharmacy_vertices),
        :threshold_m,
        directed := FALSE
    ) dd
),
covered_cells AS (
    SELECT DISTINCT pc.cell_id
    FROM population_cell pc
    JOIN road_vertex rv ON ST_DWithin(ST_Transform(pc.geom, 32636), ST_Transform(rv.geom, 32636), 150)
    JOIN reachable_vertices r ON r.vertex_id = rv.vertex_id
),
uncovered AS (
    SELECT pc.cell_id, pc.district, pc.population
    FROM population_cell pc
    WHERE pc.population > 0
      AND pc.cell_id NOT IN (SELECT cell_id FROM covered_cells)
)
-- Top 15 most populated uncovered cells + district summary
SELECT
    district,
    COUNT(*)        AS uncovered_populated_cells,
    SUM(population) AS uncovered_population,
    MAX(population) AS max_cell_population
FROM uncovered
GROUP BY district
ORDER BY uncovered_population DESC;


-- ============================================================================
-- Q3 (UC-08 / FR-07, NFR-01, NFR-05):
-- Local SDG 3.8 Indicator: % of population within 2 km road distance
-- calculated per district and per night across the 7-night study week
-- ============================================================================
WITH study_nights AS (
    SELECT DISTINCT
        ds.shift_date,
        BOOL_AND(NOT ds.is_synthetic) AS is_real_edevlet_night
    FROM duty_shift ds
    WHERE ds.shift_date BETWEEN DATE '2026-12-14' AND DATE '2026-12-20'
      AND ds.status IN ('Active', 'Completed', 'Published')
      AND ds.verification_status = 'Verified'
    GROUP BY ds.shift_date
),
night_vertices AS (
    SELECT
        ds.shift_date,
        ARRAY_AGG(DISTINCT (
            SELECT rv.vertex_id
            FROM road_vertex rv
            ORDER BY rv.geom <-> p.geom
            LIMIT 1
        )) AS start_vids,
        COUNT(DISTINCT p.pharmacy_id) AS on_duty_count
    FROM duty_shift ds
    JOIN pharmacy p ON p.pharmacy_id = ds.pharmacy_id
    WHERE ds.shift_date BETWEEN DATE '2026-12-14' AND DATE '2026-12-20'
      AND ds.status IN ('Active', 'Completed', 'Published')
      AND ds.verification_status = 'Verified'
    GROUP BY ds.shift_date
),
reachable_per_night AS (
    SELECT
        nv.shift_date,
        dd.node AS vertex_id
    FROM night_vertices nv
    CROSS JOIN LATERAL pgr_drivingDistance(
        'SELECT edge_id AS id, source, target, cost, reverse_cost FROM road_edge',
        nv.start_vids,
        :threshold_m,
        directed := FALSE
    ) dd
),
covered_per_night AS (
    SELECT DISTINCT
        rpn.shift_date,
        pc.cell_id
    FROM reachable_per_night rpn
    JOIN road_vertex rv ON rv.vertex_id = rpn.vertex_id
    JOIN population_cell pc ON ST_DWithin(ST_Transform(pc.geom, 32636), ST_Transform(rv.geom, 32636), 150)
)
SELECT
    sn.shift_date,
    CASE WHEN sn.is_real_edevlet_night THEN 'Real (e-Devlet)' ELSE 'Synthetic' END AS data_origin,
    pc.district,
    COUNT(pc.cell_id) FILTER (WHERE pc.population > 0)                           AS populated_cells,
    COUNT(cpn.cell_id) FILTER (WHERE pc.population > 0)                          AS covered_cells,
    SUM(pc.population)                                                           AS total_pop,
    COALESCE(SUM(pc.population) FILTER (WHERE cpn.cell_id IS NOT NULL), 0)       AS covered_pop,
    ROUND(
        100.0 * COALESCE(SUM(pc.population) FILTER (WHERE cpn.cell_id IS NOT NULL), 0)
        / NULLIF(SUM(pc.population), 0),
        2
    ) AS access_rate_pct
FROM study_nights sn
CROSS JOIN population_cell pc
LEFT JOIN covered_per_night cpn
       ON cpn.shift_date = sn.shift_date AND cpn.cell_id = pc.cell_id
GROUP BY sn.shift_date, sn.is_real_edevlet_night, pc.district
ORDER BY sn.shift_date, pc.district;


-- ============================================================================
-- Q4 (UC-07 / FR-08, NFR-04):
-- Monthly duty-load balance (30-day shift count per pharmacy by district)
-- Excludes Cancelled and Reassigned shifts
-- ============================================================================
WITH counts_per_pharmacy AS (
    SELECT
        p.pharmacy_id,
        p.name,
        p.district,
        COUNT(ds.shift_id) FILTER (
            WHERE ds.status NOT IN ('Cancelled', 'Reassigned')
              AND ds.verification_status = 'Verified'
        ) AS shift_count
    FROM pharmacy p
    LEFT JOIN duty_shift ds ON ds.pharmacy_id = p.pharmacy_id
    GROUP BY p.pharmacy_id, p.name, p.district
)
SELECT
    district,
    COUNT(*)                                           AS total_pharmacies,
    COUNT(*) FILTER (WHERE shift_count > 0)            AS pharmacies_with_duty,
    SUM(shift_count)                                   AS total_valid_shifts,
    MIN(shift_count) FILTER (WHERE shift_count > 0)    AS min_shifts_among_active,
    MAX(shift_count)                                   AS max_shifts,
    ROUND(AVG(shift_count)::NUMERIC, 2)                AS avg_shifts_all,
    ROUND(STDDEV_POP(shift_count)::NUMERIC, 2)         AS stddev_shifts
FROM counts_per_pharmacy
GROUP BY district
ORDER BY district;


-- ============================================================================
-- Q5 (UC-09 / FR-09, NFR-01):
-- Active/scheduled on-duty pharmacies with NO EGO bus stop within 300 m (SDG 11.2.1)
-- ============================================================================
WITH duty_pharmacies_week AS (
    SELECT DISTINCT
        p.pharmacy_id,
        p.name,
        p.district,
        p.address,
        p.geom
    FROM pharmacy p
    JOIN duty_shift ds ON ds.pharmacy_id = p.pharmacy_id
    WHERE ds.shift_date BETWEEN DATE '2026-12-14' AND DATE '2026-12-20'
      AND ds.status NOT IN ('Cancelled', 'Reassigned')
)
SELECT
    dp.pharmacy_id,
    dp.name                                 AS pharmacy_name,
    dp.district,
    dp.address,
    nearest.stop_name                       AS nearest_ego_stop,
    ROUND(nearest.dist_m::NUMERIC, 1)       AS nearest_stop_distance_m
FROM duty_pharmacies_week dp
CROSS JOIN LATERAL (
    SELECT
        bs.stop_name,
        ST_Distance(ST_Transform(dp.geom, 32636), ST_Transform(bs.geom, 32636)) AS dist_m
    FROM bus_stop bs
    ORDER BY ST_Distance(ST_Transform(dp.geom, 32636), ST_Transform(bs.geom, 32636))
    LIMIT 1
) nearest
WHERE NOT EXISTS (
    SELECT 1
    FROM pharmacy_bus_stop pbs
    WHERE pbs.pharmacy_id = dp.pharmacy_id
      AND pbs.walk_distance_m <= 300
)
ORDER BY nearest.dist_m DESC;


-- ============================================================================
-- Q6 (Bonus - UC-02, UC-06 / FR-10, FR-11, NFR-08):
-- Duty shifts that received 'closed' citizen feedback and their review status
-- ============================================================================
SELECT
    ds.shift_id,
    ds.shift_date,
    p.name                                                           AS pharmacy_name,
    p.district,
    ds.status                                                        AS current_shift_status,
    COUNT(f.feedback_id)                                             AS closed_reports,
    COUNT(f.feedback_id) FILTER (WHERE f.review_status = 'open')     AS open_tickets,
    COUNT(f.feedback_id) FILTER (WHERE f.review_status = 'resolved') AS resolved_tickets,
    MIN(f.reported_at)                                               AS first_report_time
FROM feedback f
JOIN duty_shift ds ON ds.shift_id = f.shift_id
JOIN pharmacy p    ON p.pharmacy_id = ds.pharmacy_id
WHERE f.report_type = 'closed'
GROUP BY ds.shift_id, ds.shift_date, p.name, p.district, ds.status
ORDER BY closed_reports DESC, ds.shift_date DESC
LIMIT 20;

