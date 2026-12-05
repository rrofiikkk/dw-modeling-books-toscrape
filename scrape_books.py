"""
scrape_books.py
Assignment DW Modeling - scraping semua buku di https://books.toscrape.com/
Dibuat oleh: [Nama kamu]   Tanggal: 5 Desember 2026

- dari halaman katalog : judul, harga, rating, link detail, gambar
- dari halaman detail  : UPC, kategori, tipe produk, harga excl/incl tax, pajak,
                         stok, jumlah review, deskripsi
Hasilnya: books_raw.csv (1 baris = 1 buku) + folder images/
Datanya sengaja disimpan apa adanya (misal '£51.77'), bersihinnya nanti di PostgreSQL.
"""
import os
import time
from datetime import date
from urllib.parse import urljoin

import pandas as pd
import requests
from bs4 import BeautifulSoup

url = "https://books.toscrape.com/catalogue/page-1.html"
scraped_at = date.today().isoformat()          # tanggal scraping -> dim_date
os.makedirs("images", exist_ok=True)

books = []
no = 1


def get_soup(page_url):
    resp = requests.get(page_url, timeout=30)
    resp.raise_for_status()
    resp.encoding = "utf-8"                     # supaya '£' tidak jadi 'Â£'
    return BeautifulSoup(resp.text, "html.parser")


def scrape_detail(book_url):
    """Ambil data yang hanya ada di halaman detail buku."""
    soup = get_soup(book_url)

    # Tabel "Product Information" -> dict {'UPC': ..., 'Tax': ..., ...}
    info = {row.th.text.strip(): row.td.text.strip()
            for row in soup.select("table.table-striped tr")}

    # Breadcrumb: Home > Books > <Kategori> > Judul
    category = soup.select("ul.breadcrumb li a")[-1].text.strip()

    # Deskripsi ada di <p> setelah div#product_description (beberapa buku tidak punya)
    desc_tag = soup.select_one("#product_description ~ p")
    description = desc_tag.text.strip() if desc_tag else ""

    return {
        "upc": info.get("UPC"),
        "category": category,
        "product_type": info.get("Product Type"),
        "price_excl_tax": info.get("Price (excl. tax)"),
        "price_incl_tax": info.get("Price (incl. tax)"),
        "tax": info.get("Tax"),
        "availability": info.get("Availability"),       # 'In stock (22 available)'
        "num_reviews": info.get("Number of reviews"),
        "description": description,
    }


while url:
    soup = get_soup(url)

    for item in soup.find_all("article", class_="product_pod"):
        title = item.h3.a["title"]
        rating = item.find("p", class_="star-rating")["class"][1]     # 'One'..'Five'
        book_url = urljoin(url, item.h3.a["href"])

        image_url = urljoin(url, item.img["src"])
        image_path = f"images/book_{no}.jpg"
        img = requests.get(image_url, timeout=30)
        with open(image_path, "wb") as f:
            f.write(img.content)

        try:
            detail = scrape_detail(book_url)
        except Exception as e:                      # 1 buku gagal tidak menghentikan semuanya
            print(f"Gagal ambil detail {book_url}: {e}")
            continue

        books.append({
            "upc": detail["upc"],
            "title": title,
            "category": detail["category"],
            "rating": rating,
            "price_excl_tax": detail["price_excl_tax"],
            "price_incl_tax": detail["price_incl_tax"],
            "tax": detail["tax"],
            "availability": detail["availability"],
            "num_reviews": detail["num_reviews"],
            "product_type": detail["product_type"],
            "description": detail["description"],
            "image_url": image_url,
            "book_url": book_url,
            "scraped_at": scraped_at,
            "image_path": image_path,
        })
        no += 1
        time.sleep(0.1)                             # sopan ke server

    print(f"Selesai halaman, total buku: {len(books)}")
    next_page = soup.select_one("li.next a")
    url = urljoin(url, next_page["href"]) if next_page else None

# Nama kolom sama persis dengan tabel staging.stg_books_raw di 01_create_dw.sql
df = pd.DataFrame(books)
df.to_csv("books_raw.csv", index=False, encoding="utf-8")
print(f"Tersimpan {len(df)} buku ke books_raw.csv")
