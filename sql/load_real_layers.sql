-- Load real GIS layers into gece_eczane (run with psql from repository root)
-- Example: psql -U postgres -d gece_eczane -f sql/load_real_layers.sql

\set ON_ERROR_STOP on

-- 1. pharmacy
CREATE TEMP TABLE stg_pharmacy (
    pharmacy_id INTEGER, name VARCHAR(120), address TEXT,
    district VARCHAR(20), phone VARCHAR(25), is_synthetic BOOLEAN, wkt TEXT
);
\copy stg_pharmacy FROM 'data/processed/csv/pharmacy.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
INSERT INTO pharmacy (pharmacy_id, name, address, district, phone, is_synthetic, geom)
SELECT pharmacy_id, name, address, district, NULLIF(phone, ''), is_synthetic, ST_GeomFromText(wkt, 4326)
FROM stg_pharmacy;
SELECT setval(pg_get_serial_sequence('pharmacy', 'pharmacy_id'), (SELECT MAX(pharmacy_id) FROM pharmacy));

-- 2. bus_stop
CREATE TEMP TABLE stg_bus_stop (
    stop_id INTEGER, stop_name VARCHAR(120), route_codes TEXT, district VARCHAR(20), wkt TEXT
);
\copy stg_bus_stop FROM 'data/processed/csv/bus_stop.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
INSERT INTO bus_stop (stop_id, stop_name, route_codes, district, geom)
SELECT stop_id, stop_name, NULLIF(route_codes, ''), district, ST_GeomFromText(wkt, 4326)
FROM stg_bus_stop;
SELECT setval(pg_get_serial_sequence('bus_stop', 'stop_id'), (SELECT MAX(stop_id) FROM bus_stop));

-- 3. pharmacy_bus_stop (real pairs <= 500 m in EPSG:32636)
\copy pharmacy_bus_stop (pharmacy_id, stop_id, walk_distance_m) FROM 'data/processed/pharmacy_bus_stop.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');

-- 4. population_cell (500 m hexagons with WorldPop 100 m population)
CREATE TEMP TABLE stg_population_cell (
    cell_id INTEGER, district VARCHAR(20), population INTEGER, wkt TEXT
);
\copy stg_population_cell FROM 'data/processed/csv/population_cell.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
INSERT INTO population_cell (cell_id, district, population, geom)
SELECT cell_id, district, population, ST_Force2D(ST_GeomFromText(wkt, 4326))
FROM stg_population_cell;

-- 5. road_edge (OSM street network for pgRouting)
CREATE TEMP TABLE stg_road_edge (
    edge_id INTEGER, osm_id VARCHAR(30), name VARCHAR(120), highway VARCHAR(30),
    oneway VARCHAR(10), source INTEGER, target INTEGER, length_m NUMERIC(10,2),
    cost DOUBLE PRECISION, reverse_cost DOUBLE PRECISION, wkt TEXT
);
\copy stg_road_edge FROM 'data/processed/csv/road_edge.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
INSERT INTO road_edge (edge_id, osm_id, name, highway, oneway, source, target, length_m, cost, reverse_cost, geom)
SELECT edge_id, osm_id, NULLIF(name, ''), highway, oneway, source, target, length_m, cost, reverse_cost, ST_GeomFromText(wkt, 4326)
FROM stg_road_edge;

-- 6. road_vertex
CREATE TEMP TABLE stg_road_vertex (vertex_id INTEGER, wkt TEXT);
\copy stg_road_vertex FROM 'data/processed/csv/road_vertex.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
INSERT INTO road_vertex (vertex_id, geom)
SELECT vertex_id, ST_GeomFromText(wkt, 4326)
FROM stg_road_vertex;

-- Refresh planner statistics
ANALYZE pharmacy;
ANALYZE bus_stop;
ANALYZE pharmacy_bus_stop;
ANALYZE population_cell;
ANALYZE road_edge;
ANALYZE road_vertex;

-- Quick count summary
SELECT 'pharmacy' AS tbl, COUNT(*) AS rows FROM pharmacy
UNION ALL SELECT 'bus_stop', COUNT(*) FROM bus_stop
UNION ALL SELECT 'pharmacy_bus_stop', COUNT(*) FROM pharmacy_bus_stop
UNION ALL SELECT 'population_cell', COUNT(*) FROM population_cell
UNION ALL SELECT 'road_edge', COUNT(*) FROM road_edge
UNION ALL SELECT 'road_vertex', COUNT(*) FROM road_vertex;

