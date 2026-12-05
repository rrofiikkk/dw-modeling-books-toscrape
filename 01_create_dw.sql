/* ============================================================
   Assignment Data Warehouse Modeling - books.toscrape.com
   Dibuat oleh : [Nama kamu]
   Tanggal     : 5 Desember 2026
   Isi file    : membuat schema dan tabel star schema
                 (1 fact + 4 dimensi) di database books_dw
   ============================================================ */

-- staging = tempat data mentah dari CSV, dw = tabel yang sudah rapi
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS dw;


-- ---------- TABEL STAGING ----------
-- semua kolom TEXT dulu, biar import CSV tidak error
-- (harga masih ada simbol pound, stok masih teks "In stock (..)")
DROP TABLE IF EXISTS staging.stg_books_raw;
CREATE TABLE staging.stg_books_raw (
    upc             TEXT,
    title           TEXT,
    category        TEXT,
    rating          TEXT,   -- masih kata: One s/d Five
    price_excl_tax  TEXT,
    price_incl_tax  TEXT,
    tax             TEXT,
    availability    TEXT,   -- contoh: In stock (22 available)
    num_reviews     TEXT,
    product_type    TEXT,
    description     TEXT,
    image_url       TEXT,
    book_url        TEXT,
    scraped_at      TEXT,   -- tanggal scraping
    image_path      TEXT    -- lokasi gambar yang di-download
);


-- ---------- TABEL DIMENSI ----------
-- fact di-drop duluan karena fact nyambung (FK) ke semua dimensi
DROP TABLE IF EXISTS dw.fact_book_snapshot;

-- dim_date: tanggal scraping, supaya bisa bandingkan harga/stok antar waktu
DROP TABLE IF EXISTS dw.dim_date;
CREATE TABLE dw.dim_date (
    date_key     INT PRIMARY KEY,      -- format YYYYMMDD
    full_date    DATE NOT NULL UNIQUE,
    day_of_month INT  NOT NULL,
    month        INT  NOT NULL,
    month_name   VARCHAR(15) NOT NULL,
    quarter      INT  NOT NULL,
    year         INT  NOT NULL,
    is_weekend   BOOLEAN NOT NULL
);

-- dim_category: genre buku
DROP TABLE IF EXISTS dw.dim_category;
CREATE TABLE dw.dim_category (
    category_key  SERIAL PRIMARY KEY,           -- id buatan sendiri
    category_name VARCHAR(100) NOT NULL UNIQUE  -- nama kategori dari web, tidak boleh dobel
);

-- dim_rating: rating dalam bentuk angka (1-5) + label aslinya
DROP TABLE IF EXISTS dw.dim_rating;
CREATE TABLE dw.dim_rating (
    rating_key   SERIAL PRIMARY KEY,
    rating_value SMALLINT NOT NULL UNIQUE CHECK (rating_value BETWEEN 1 AND 5),
    rating_label VARCHAR(10) NOT NULL
);

-- dim_book: info detail buku, UPC dipakai sebagai id asli dari web
DROP TABLE IF EXISTS dw.dim_book;
CREATE TABLE dw.dim_book (
    book_key     SERIAL PRIMARY KEY,
    upc          VARCHAR(32) NOT NULL UNIQUE,
    title        TEXT NOT NULL,
    product_type VARCHAR(50),
    description  TEXT,
    image_url    TEXT,
    image_path   TEXT,
    book_url     TEXT
);


-- ---------- TABEL FACT ----------
-- 1 baris = 1 buku di 1 tanggal scraping
CREATE TABLE dw.fact_book_snapshot (
    snapshot_key   BIGSERIAL PRIMARY KEY,
    date_key       INT NOT NULL REFERENCES dw.dim_date(date_key),
    book_key       INT NOT NULL REFERENCES dw.dim_book(book_key),
    category_key   INT NOT NULL REFERENCES dw.dim_category(category_key),
    rating_key     INT NOT NULL REFERENCES dw.dim_rating(rating_key),
    price_excl_tax NUMERIC(10,2) NOT NULL CHECK (price_excl_tax >= 0),
    price_incl_tax NUMERIC(10,2) NOT NULL CHECK (price_incl_tax >= 0),
    tax_amount     NUMERIC(10,2) NOT NULL DEFAULT 0,
    stock_qty      INT NOT NULL DEFAULT 0,   -- stok jangan dijumlah antar tanggal
    num_reviews    INT NOT NULL DEFAULT 0,
    -- buku yang sama tidak boleh masuk 2x di tanggal yang sama
    CONSTRAINT uq_fact_book_per_day UNIQUE (date_key, book_key)
);

-- index di kolom FK supaya JOIN ke dimensi lebih cepat
CREATE INDEX idx_fact_category ON dw.fact_book_snapshot(category_key);
CREATE INDEX idx_fact_rating   ON dw.fact_book_snapshot(rating_key);
CREATE INDEX idx_fact_book     ON dw.fact_book_snapshot(book_key);

-- keterangan tabel (bisa dilihat di DBeaver)
COMMENT ON TABLE dw.fact_book_snapshot IS 'Grain: 1 buku per tanggal scraping';
COMMENT ON TABLE dw.dim_book     IS 'Data buku, id asli = UPC';
COMMENT ON TABLE dw.dim_category IS 'Kategori / genre buku';
COMMENT ON TABLE dw.dim_rating   IS 'Rating bintang 1-5';
COMMENT ON TABLE dw.dim_date     IS 'Tanggal scraping';