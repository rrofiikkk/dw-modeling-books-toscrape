# Data Warehouse Modeling – books.toscrape.com

Tugas Data Warehouse Modeling di bootcamp Data Engineering.
Di sini saya scraping data 1000 buku dari [books.toscrape.com](https://books.toscrape.com/), lalu datanya saya masukkan ke PostgreSQL dalam bentuk **star schema** (1 tabel fakta + 4 tabel dimensi).

Laporan lengkap: https://docs.google.com/document/d/1XvCFS7PT73jvJbcWXe437VKNPS0V73Kk141iDzuTflE/edit?usp=sharing 

## Isi repo

| File | Isinya |
|---|---|
| `scrape_books.py` | Script Python untuk scraping semua buku (judul, harga, rating, stok, kategori, UPC, dll.) dan simpan ke CSV |
| `books_raw.csv` | Hasil scraping saya (1000 baris, tanggal 5 Desember 2026) |
| `01_create_dw.sql` | Bikin schema `staging` dan `dw`, plus semua tabelnya |
| `02_load_data.sql` | Bersihin data di staging, isi tabel dimensi, lalu isi tabel fakta, terakhir validasi |
| `03_analysis_examples.sql` | Contoh query analisis dari data warehouse-nya |

## Desain star schema

- **Grain:** 1 baris = 1 buku per tanggal scraping
- **Tabel fakta:** `dw.fact_book_snapshot` (harga, pajak, stok, jumlah review)
- **Tabel dimensi:**
  - `dw.dim_book` – data buku, kuncinya UPC
  - `dw.dim_category` – kategori/genre
  - `dw.dim_rating` – rating 1–5
  - `dw.dim_date` – tanggal scraping

## Cara menjalankan

1. Install library: `pip install requests beautifulsoup4 pandas`
2. Jalankan `python scrape_books.py` → keluar `books_raw.csv` dan folder `images/`
3. Bikin database baru `books_dw` di PostgreSQL, lalu jalankan `01_create_dw.sql`
4. Import `books_raw.csv` ke tabel `staging.stg_books_raw` (saya pakai fitur Import Data di DBeaver)
5. Jalankan `02_load_data.sql`
6. Coba query di `03_analysis_examples.sql`

Script load-nya aman dijalankan ulang, datanya tidak akan dobel karena pakai `ON CONFLICT`.

## Hasil

| Tabel | Jumlah baris |
|---|---|
| dim_date | 1 |
| dim_rating | 5 |
| dim_category | 50 |
| dim_book | 1000 |
| fact_book_snapshot | 1000 |

## Catatan

- Pajak dan jumlah review nilainya 0 untuk semua buku, karena memang begitu data di website-nya (situs latihan scraping).
- Kategori "Default" dan "Add a comment" itu nama kategori asli dari website, jadi tidak saya ubah.

Tools: Python, PostgreSQL (Neon), DBeaver
