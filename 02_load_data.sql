-- =========================================================
-- 02_load_data.sql
-- Assignment DW Modeling - books.toscrape.com
-- Dibuat oleh: [Nama kamu]   Tanggal: 5 Desember 2026
--
-- Isi file ini: ambil data dari staging.stg_books_raw (hasil import CSV),
-- bersihin, lalu masukin ke tabel dimensi dan fakta di schema dw.
-- Catatan: script ini aman di-run berkali-kali, datanya nggak bakal dobel.
-- =========================================================


-- ---------- LANGKAH 1: cek dulu data mentahnya ----------
-- harapannya: total 1000, upc_unik 1000, duplikat 0, upc_kosong 0
SELECT COUNT(*)                                          AS total_baris,
       COUNT(DISTINCT upc)                               AS upc_unik,
       COUNT(*) - COUNT(DISTINCT (upc, scraped_at))      AS baris_duplikat,
       COUNT(*) FILTER (WHERE upc IS NULL OR TRIM(upc) = '') AS upc_kosong
FROM staging.stg_books_raw;


-- ---------- LANGKAH 2: bikin view untuk data yang sudah bersih ----------
-- yang dibersihin:
--   harga  '£51.77'                  -> 51.77
--   stok   'In stock (22 available)' -> 22
--   rating 'Three'                   -> 3
--   spasi di awal/akhir teks dibuang (TRIM)
--   kalau ada upc yang sama di tanggal yang sama, ambil 1 aja

-- drop dulu biar aman kalau sebelumnya sudah pernah bikin view dengan kolom beda
DROP VIEW IF EXISTS staging.v_books_clean;

CREATE VIEW staging.v_books_clean AS
SELECT DISTINCT ON (TRIM(upc), scraped_at::date)
       TRIM(upc)       AS upc,
       TRIM(title)     AS title,
       TRIM(category)  AS category,

       -- rating kata -> angka
       CASE LOWER(TRIM(rating))
            WHEN 'one'   THEN 1
            WHEN 'two'   THEN 2
            WHEN 'three' THEN 3
            WHEN 'four'  THEN 4
            WHEN 'five'  THEN 5
       END AS rating_value,

       -- harga: buang simbol £, sisain angka dan titik
       NULLIF(REGEXP_REPLACE(price_excl_tax, '[^0-9.]', '', 'g'), '')::NUMERIC(10,2) AS price_excl_tax,
       NULLIF(REGEXP_REPLACE(price_incl_tax, '[^0-9.]', '', 'g'), '')::NUMERIC(10,2) AS price_incl_tax,
       -- pajak di website ini 0 semua, kalau kosong isi 0
       COALESCE(NULLIF(REGEXP_REPLACE(tax, '[^0-9.]', '', 'g'), '')::NUMERIC(10,2), 0) AS tax_amount,

       -- stok: ambil angka yang ada di dalam kurung
       COALESCE(SUBSTRING(availability FROM '\((\d+) available\)')::INT, 0) AS stock_qty,
       COALESCE(NULLIF(TRIM(num_reviews), '')::INT, 0)                     AS num_reviews,

       -- teks kosong dijadiin NULL biar jelas memang nggak ada isinya
       NULLIF(TRIM(product_type), '') AS product_type,
       NULLIF(TRIM(description), '')  AS description,
       TRIM(image_url)                AS image_url,
       NULLIF(TRIM(image_path), '')   AS image_path,
       TRIM(book_url)                 AS book_url,
       scraped_at::date               AS scraped_date
FROM staging.stg_books_raw
WHERE upc IS NOT NULL AND TRIM(upc) <> ''       -- tanpa upc = nggak bisa dikenali, buang
  AND title IS NOT NULL AND TRIM(title) <> ''
ORDER BY TRIM(upc), scraped_at::date;

-- cek hasil view
-- SELECT * FROM staging.v_books_clean LIMIT 20;


-- ---------- LANGKAH 3: isi tabel dimensi dulu ----------
-- fakta butuh key dari dimensi, jadi dimensi harus diisi duluan
BEGIN;

-- 3a. dim_date (dari tanggal scraping)
INSERT INTO dw.dim_date
SELECT DISTINCT
       TO_CHAR(scraped_date, 'YYYYMMDD')::INT,      -- date_key, contoh 20261205
       scraped_date,
       EXTRACT(DAY FROM scraped_date),
       EXTRACT(MONTH FROM scraped_date),
       (ARRAY['Januari','Februari','Maret','April','Mei','Juni','Juli','Agustus',
              'September','Oktober','November','Desember'])[EXTRACT(MONTH FROM scraped_date)],
       EXTRACT(QUARTER FROM scraped_date),
       EXTRACT(YEAR FROM scraped_date),
       EXTRACT(ISODOW FROM scraped_date) IN (6, 7)  -- sabtu/minggu = weekend
FROM staging.v_books_clean
ON CONFLICT (date_key) DO NOTHING;

-- 3b. dim_rating (isinya tetap, 1 sampai 5)
INSERT INTO dw.dim_rating (rating_value, rating_label) VALUES
    (1, 'One'), (2, 'Two'), (3, 'Three'), (4, 'Four'), (5, 'Five')
ON CONFLICT (rating_value) DO NOTHING;

-- 3c. dim_category
INSERT INTO dw.dim_category (category_name)
SELECT DISTINCT category
FROM staging.v_books_clean
ON CONFLICT (category_name) DO NOTHING;

-- 3d. dim_book
-- kalau upc sudah ada, datanya di-update (bukan nambah baris baru)
INSERT INTO dw.dim_book (upc, title, product_type, description, image_url, image_path, book_url)
SELECT DISTINCT ON (upc)
       upc, title, product_type, description, image_url, image_path, book_url
FROM staging.v_books_clean
ORDER BY upc, scraped_date DESC                -- ambil data paling baru
ON CONFLICT (upc) DO UPDATE
   SET title        = EXCLUDED.title,
       product_type = EXCLUDED.product_type,
       description  = EXCLUDED.description,
       image_url    = EXCLUDED.image_url,
       image_path   = EXCLUDED.image_path,
       book_url     = EXCLUDED.book_url;


-- ---------- LANGKAH 4: isi tabel fakta ----------
-- upc / nama kategori / rating diganti jadi key dari tabel dimensi lewat JOIN
INSERT INTO dw.fact_book_snapshot
      (date_key, book_key, category_key, rating_key,
       price_excl_tax, price_incl_tax, tax_amount, stock_qty, num_reviews)
SELECT TO_CHAR(c.scraped_date, 'YYYYMMDD')::INT,
       b.book_key,
       k.category_key,
       r.rating_key,
       c.price_excl_tax,
       c.price_incl_tax,
       c.tax_amount,
       c.stock_qty,
       c.num_reviews
FROM staging.v_books_clean c
JOIN dw.dim_book     b ON b.upc           = c.upc
JOIN dw.dim_category k ON k.category_name = c.category
JOIN dw.dim_rating   r ON r.rating_value  = c.rating_value
ON CONFLICT (date_key, book_key) DO NOTHING;   -- kalau di-run ulang, yang sudah ada dilewati

COMMIT;


-- ---------- LANGKAH 5: validasi (hasilnya di-screenshot buat laporan) ----------

-- 5a. jumlah baris tiap tabel
SELECT 'dim_date' AS tabel, COUNT(*) AS jumlah FROM dw.dim_date
UNION ALL SELECT 'dim_category', COUNT(*) FROM dw.dim_category
UNION ALL SELECT 'dim_rating',   COUNT(*) FROM dw.dim_rating
UNION ALL SELECT 'dim_book',     COUNT(*) FROM dw.dim_book
UNION ALL SELECT 'fact_book_snapshot', COUNT(*) FROM dw.fact_book_snapshot;

-- 5b. jumlah data bersih di staging harus sama dengan jumlah baris di fakta
SELECT (SELECT COUNT(*) FROM staging.v_books_clean) AS baris_bersih_staging,
       (SELECT COUNT(*) FROM dw.fact_book_snapshot) AS baris_fact;

-- 5c. cek duplikat di fakta (hasilnya harus kosong)
SELECT date_key, book_key, COUNT(*)
FROM dw.fact_book_snapshot
GROUP BY date_key, book_key
HAVING COUNT(*) > 1;

-- 5d. cek ada yang gagal dikonversi atau nggak (harus 0)
SELECT COUNT(*) AS rating_atau_harga_null
FROM staging.v_books_clean
WHERE rating_value IS NULL OR price_excl_tax IS NULL;
