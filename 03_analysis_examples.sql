-- =========================================================
-- 03_analysis_examples.sql
-- Contoh query analisis, buat ngecek data warehouse-nya sudah bisa dipakai
-- Dibuat oleh: [Nama kamu]   Tanggal: 5 Desember 2026
-- =========================================================

-- 1. Jumlah buku, rata-rata harga, dan total stok per kategori (top 10)
SELECT k.category_name,
       COUNT(*)                        AS jumlah_buku,
       ROUND(AVG(f.price_incl_tax), 2) AS avg_price_gbp,
       SUM(f.stock_qty)                AS total_stok
FROM dw.fact_book_snapshot f
JOIN dw.dim_category k ON k.category_key = f.category_key
JOIN dw.dim_date d     ON d.date_key     = f.date_key
WHERE d.full_date = (SELECT MAX(full_date) FROM dw.dim_date)  -- snapshot terbaru saja
GROUP BY k.category_name
ORDER BY jumlah_buku DESC
LIMIT 10;

-- 2. Distribusi rating & rata-rata harga per rating
SELECT r.rating_value, r.rating_label,
       COUNT(*) AS jumlah_buku,
       ROUND(AVG(f.price_incl_tax), 2) AS avg_price_gbp
FROM dw.fact_book_snapshot f
JOIN dw.dim_rating r ON r.rating_key = f.rating_key
GROUP BY r.rating_value, r.rating_label
ORDER BY r.rating_value;

-- 3. 5 buku termahal dengan rating 5
SELECT b.title, k.category_name, f.price_incl_tax
FROM dw.fact_book_snapshot f
JOIN dw.dim_book b     ON b.book_key     = f.book_key
JOIN dw.dim_category k ON k.category_key = f.category_key
JOIN dw.dim_rating r   ON r.rating_key   = f.rating_key
WHERE r.rating_value = 5
ORDER BY f.price_incl_tax DESC
LIMIT 5;
