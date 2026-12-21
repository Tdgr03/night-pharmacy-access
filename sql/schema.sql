-- Night Pharmacy Access - PostGIS + pgRouting Database Schema (W3)
-- GMT 352 Geographical Information Systems | Talha Dogru (2220674012)
-- All geometries are stored in WGS 84 (EPSG:4326).
-- Metric distance and buffer calculations use EPSG:32636 (WGS 84 / UTM zone 36N).

CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgrouting;

-- Drop existing tables in dependency order for clean re-runs
DROP TABLE IF EXISTS feedback CASCADE;
DROP TABLE IF EXISTS access_query CASCADE;
DROP TABLE IF EXISTS pharmacy_bus_stop CASCADE;
DROP TABLE IF EXISTS duty_shift CASCADE;
DROP TABLE IF EXISTS population_cell CASCADE;
DROP TABLE IF EXISTS bus_stop CASCADE;
DROP TABLE IF EXISTS pharmacy CASCADE;
DROP TABLE IF EXISTS road_edge CASCADE;
DROP TABLE IF EXISTS road_vertex CASCADE;

-- 1. Pharmacies (real OSM amenity=pharmacy in Cankaya & Yenimahalle)
CREATE TABLE pharmacy (
    pharmacy_id  SERIAL PRIMARY KEY,
    name         VARCHAR(120) NOT NULL,
    address      TEXT NOT NULL,
    district     VARCHAR(20) NOT NULL CHECK (district IN ('Çankaya', 'Yenimahalle')),
    phone        VARCHAR(25),
    is_synthetic BOOLEAN NOT NULL DEFAULT FALSE,
    geom         GEOMETRY(Point, 4326) NOT NULL
);

CREATE INDEX idx_pharmacy_geom ON pharmacy USING GIST (geom);
CREATE INDEX idx_pharmacy_district ON pharmacy (district);

-- 2. Night-duty shifts (separated from static pharmacies, based on Roubin et al., 2025)
CREATE TABLE duty_shift (
    shift_id            SERIAL PRIMARY KEY,
    pharmacy_id         INTEGER NOT NULL REFERENCES pharmacy(pharmacy_id) ON DELETE CASCADE,
    shift_date          DATE NOT NULL,
    start_time          TIMESTAMP NOT NULL,
    end_time            TIMESTAMP NOT NULL,
    status              VARCHAR(20) NOT NULL CHECK (
                            status IN ('Planned', 'Published', 'Active', 'UnderReview', 'Reassigned', 'Cancelled', 'Completed')
                        ),
    verification_status VARCHAR(20) NOT NULL CHECK (
                            verification_status IN ('Unverified', 'Verified', 'Disputed')
                        ),
    source              VARCHAR(40) NOT NULL DEFAULT 'edevlet_list',
    is_synthetic        BOOLEAN NOT NULL DEFAULT FALSE,
    CONSTRAINT chk_shift_time CHECK (end_time > start_time)
);

CREATE INDEX idx_duty_shift_pharmacy ON duty_shift (pharmacy_id);
CREATE INDEX idx_duty_shift_date_status ON duty_shift (shift_date, status, verification_status);

-- 3. EGO bus stops (real course dataset clipped to Cankaya & Yenimahalle)
CREATE TABLE bus_stop (
    stop_id     SERIAL PRIMARY KEY,
    stop_name   VARCHAR(120) NOT NULL,
    route_codes TEXT,
    district    VARCHAR(20) NOT NULL CHECK (district IN ('Çankaya', 'Yenimahalle')),
    geom        GEOMETRY(Point, 4326) NOT NULL
);

CREATE INDEX idx_bus_stop_geom ON bus_stop USING GIST (geom);
CREATE INDEX idx_bus_stop_district ON bus_stop (district);

-- 4. Many-to-many link between pharmacies and nearby EGO bus stops (<= 500 m in EPSG:32636)
CREATE TABLE pharmacy_bus_stop (
    pharmacy_id     INTEGER NOT NULL REFERENCES pharmacy(pharmacy_id) ON DELETE CASCADE,
    stop_id         INTEGER NOT NULL REFERENCES bus_stop(stop_id) ON DELETE CASCADE,
    walk_distance_m NUMERIC(6,2) NOT NULL CHECK (walk_distance_m >= 0),
    PRIMARY KEY (pharmacy_id, stop_id)
);

CREATE INDEX idx_pbs_walk_dist ON pharmacy_bus_stop (walk_distance_m);
CREATE INDEX idx_pbs_stop ON pharmacy_bus_stop (stop_id);

-- 5. 500 m hexagonal population cells (aggregated from WorldPop 100 m raster)
CREATE TABLE population_cell (
    cell_id    INTEGER PRIMARY KEY,
    district   VARCHAR(20) NOT NULL CHECK (district IN ('Çankaya', 'Yenimahalle')),
    population INTEGER NOT NULL CHECK (population >= 0),
    geom       GEOMETRY(Polygon, 4326) NOT NULL
);

CREATE INDEX idx_pop_cell_geom ON population_cell USING GIST (geom);
CREATE INDEX idx_pop_cell_geom_32636 ON population_cell USING GIST (ST_Transform(geom, 32636));
CREATE INDEX idx_pop_cell_district ON population_cell (district);

-- 6. Anonymous citizen access queries (KVKK 6698: only 500 m cell_id is stored, no PII)
-- recommended_pharmacy_id is nullable (0..1) when no active verified pharmacy is found
CREATE TABLE access_query (
    query_id                SERIAL PRIMARY KEY,
    cell_id                 INTEGER NOT NULL REFERENCES population_cell(cell_id) ON DELETE RESTRICT,
    recommended_pharmacy_id INTEGER NULL REFERENCES pharmacy(pharmacy_id) ON DELETE SET NULL,
    query_time              TIMESTAMP NOT NULL,
    network_distance_m      NUMERIC(8,2) CHECK (network_distance_m IS NULL OR network_distance_m >= 0),
    within_2km              BOOLEAN NOT NULL,
    is_synthetic            BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX idx_access_query_cell ON access_query (cell_id);
CREATE INDEX idx_access_query_pharm ON access_query (recommended_pharmacy_id);
CREATE INDEX idx_access_query_time ON access_query (query_time);

-- 7. Citizen feedback reports linked to specific duty shifts
CREATE TABLE feedback (
    feedback_id   SERIAL PRIMARY KEY,
    shift_id      INTEGER NOT NULL REFERENCES duty_shift(shift_id) ON DELETE CASCADE,
    report_type   VARCHAR(25) NOT NULL CHECK (report_type IN ('closed', 'wrong_location', 'outdated_info')),
    note          TEXT,
    reported_at   TIMESTAMP NOT NULL,
    review_status VARCHAR(20) NOT NULL CHECK (review_status IN ('open', 'investigating', 'resolved', 'dismissed')),
    is_synthetic  BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX idx_feedback_shift ON feedback (shift_id);
CREATE INDEX idx_feedback_type_status ON feedback (report_type, review_status);

-- Routing infrastructure layers (OpenStreetMap street network for pgRouting)
CREATE TABLE road_edge (
    edge_id      INTEGER PRIMARY KEY,
    osm_id       VARCHAR(30),
    name         VARCHAR(120),
    highway      VARCHAR(30),
    oneway       VARCHAR(10),
    source       INTEGER NOT NULL,
    target       INTEGER NOT NULL,
    length_m     NUMERIC(10,2) NOT NULL CHECK (length_m > 0),
    cost         DOUBLE PRECISION NOT NULL,
    reverse_cost DOUBLE PRECISION NOT NULL,
    geom         GEOMETRY(LineString, 4326) NOT NULL
);

CREATE INDEX idx_road_edge_geom ON road_edge USING GIST (geom);
CREATE INDEX idx_road_edge_source ON road_edge (source);
CREATE INDEX idx_road_edge_target ON road_edge (target);

CREATE TABLE road_vertex (
    vertex_id INTEGER PRIMARY KEY,
    geom      GEOMETRY(Point, 4326) NOT NULL
);

CREATE INDEX idx_road_vertex_geom ON road_vertex USING GIST (geom);
CREATE INDEX idx_road_vertex_geom_32636 ON road_vertex USING GIST (ST_Transform(geom, 32636));

-- FR-11 trigger: move an Active shift to UnderReview when a 'closed' report is inserted
CREATE OR REPLACE FUNCTION closed_report_to_review() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.report_type = 'closed' THEN
        UPDATE duty_shift
           SET status = 'UnderReview',
               verification_status = 'Disputed'
         WHERE shift_id = NEW.shift_id
           AND status = 'Active';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER feedback_closed_review
AFTER INSERT ON feedback
FOR EACH ROW EXECUTE FUNCTION closed_report_to_review();

