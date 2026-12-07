# Sambung Kata Smart AI v3.0 (Open Source - Free)

Ekosistem **Sambung Kata Smart AI & Auto-Type** untuk Roblox yang 100% **gratis, open-source (MIT), tanpa key system, anti-gagal muat KBBI**, menggunakan GUI open-source **[WindUI](https://github.com/Footagesus/WindUI)** serta database **KBBI 3-Tier** hasil penggabungan resmi **[prodhokter/dataset-kbbi-indonesia](https://github.com/prodhokter/dataset-kbbi-indonesia)** dan **[damzaky/kumpulan-kata-bahasa-indonesia-KBBI](https://github.com/damzaky/kumpulan-kata-bahasa-indonesia-KBBI)**.

## Cara Pakai (Loadstring)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/sofwanalfariz5-lab/NEW/main/main.lua"))()
```

> **Anti-Gagal Muat (Multi-Mirror Loader):** Script otomatis mencari database 3-Tier dari repository ini; jika mirror utama sedang tidak tersedia, script **langsung fallback otomatis** ke upstream resmi `damzaky` + `prodhokter` secara live dan menyimpannya ke cache lokal agar startup berikutnya instan (< 0,1 detik).

## Arsitektur Database KBBI 3-Tier (`database/`)

Dibangun dari **209.868 baris KBBI lengkap (`prodhokter`)** + **1.453 pasangan baku/tidak baku** + **112.651 entri (`damzaky`)**, disaring dari bentuk terikat & ejaan tidak baku menjadi 4 file ultra-ringan (~739 KB total):

| File | Jumlah | Fungsi di AI |
| :--- | ---: | :--- |
| `database/kbbi_gold.txt` | **49.236** | **Tier 1 (KBBI Emas):** Terverifikasi di `prodhokter` & `damzaky` + kata baku resmi. Prioritas utama agar jarang ditolak server. |
| `database/kbbi_extended.txt` | **21.731** | **Tier 2 (KBBI Lengkap):** Cadangan resmi saat Tier 1 habis. |
| `database/kbbi_common.txt` | **10.397** | **Tag Populer:** Bonus akurasi tinggi untuk kata sehari-hari (sangat ampuh di mode *Safe / Anti-Reject*). |
| `database/kbbi_tidak_baku.txt` | **1.270** | **Guard Tidak Baku:** Otomatis menghindari kata seperti `praktek`, `apotik`, `aktifitas`, `resiko`, `nasehat`. |

### Cakupan Index Awalan 1–4 Huruf

- **Awalan 1 Huruf:** `26 / 26` huruf (A–Z lengkap)
- **Awalan 2 Huruf:** `418` prefix unik
- **Awalan 3 Huruf:** `3.306` prefix unik
- **Awalan 4 Huruf:** `11.842` prefix unik *(plus pencarian dinamis untuk 5–6+ huruf)*

## Kecerdasan Pemilihan Kata (Smart AI 1–4 Huruf)

- **Adaptive Chain-Length AI (`Auto 1–4 Huruf` atau Kunci Manual 1H / 2H / 3H / 4H):**
  - Mendeteksi panjang awalan aktif dari game (**1, 2, 3, atau 4 huruf**) dan otomatis mengarahkan bobot jebakan ke akhiran dengan panjang yang tepat!
  - Menghitung **sisa kata lawan secara real-time O(1)** (memperhitungkan semua kata yang sudah terpakai oleh Anda & lawan di match berjalan).
- **2-Ply Lookahead (Anti-Bumerang):** Saat sisa opsi lawan tinggal `1–5` kata, AI memeriksa apakah balasan lawan aman bagi giliran Anda berikutnya.
- **5 Mode Strategi AI:**
  1. `Balanced (Rekomendasi)` — Seimbang antara KBBI Emas, panjang ideal, dan jebakan real-time.
  2. `Killer / Trap Lawan` — Agresif mencari akhiran skakmat (0–5 sisa opsi lawan).
  3. `Safe / Anti-Reject` — Fokus kata KBBI populer sehari-hari (akurasi penerimaan maksimal).
  4. `Kata Panjang (Max Skor)` — Memaksimalkan skor panjang huruf.
  5. `Fast (Tercepat)` — Respon instan dari KBBI Emas.
- **Filter Akhiran Lengkap:** Multi-select **1 Huruf**, **2 Huruf**, **3 Huruf**, **Filter Kustom 1–4 Huruf** (`eks, isme, graf`), serta tombol **Preset Jebakan Mematikan**.
- **Sistem Anti-Bengong 5 Level + Verifikasi Multi-Sinyal + Humanize Typing + Watchdog Anti-Macet.**

## Struktur Ekosistem Repository

```text
.
├── main.lua                     # Script utama v3.0 (WindUI + Smart AI 1-4H + Multi-Mirror Loader)
├── loader.lua                   # Short loader lintas mirror
├── database/
│   ├── kbbi_gold.txt            # 49.236 kata KBBI Emas (Tier 1)
│   ├── kbbi_extended.txt        # 21.731 kata KBBI Extended (Tier 2)
│   ├── kbbi_common.txt          # 10.397 kata populer sehari-hari
│   ├── kbbi_tidak_baku.txt      # 1.270 kata tidak baku (auto-hindari)
│   └── stats.json               # Manifest & statistik cakupan prefix 1-4 huruf
├── scripts/
│   └── build_database.ps1       # Script otomatis rebuild database dari prodhokter & damzaky
├── LICENSE                      # MIT License
└── README.md                    # Dokumentasi
```

## Rebuild Database (Opsional)

Untuk memperbarui folder `database/` langsung dari sumber terbaru di Windows PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build_database.ps1
```

## Kredit

- **[WindUI](https://github.com/Footagesus/WindUI)** oleh Footagesus (Open-Source Roblox UI Library).
- **[prodhokter/dataset-kbbi-indonesia](https://github.com/prodhokter/dataset-kbbi-indonesia)** — Dataset KBBI 209k entri & pasangan kata baku/tidak baku.
- **[damzaky/kumpulan-kata-bahasa-indonesia-KBBI](https://github.com/damzaky/kumpulan-kata-bahasa-indonesia-KBBI)** — Database kumpulan kata KBBI bahasa Indonesia.

## Lisensi

Dirilis di bawah lisensi [MIT](LICENSE) — 100% gratis dan open-source.
