# Panduan Desain Ulang — Air Flight Log (Buku Penerbangan)

Dokumen ini merangkum konsep desain ulang antarmuka **Air Flight Log**, yang dirancang khusus agar **terlihat natural (tidak generik / tidak terasa seperti buatan AI)** dan **nyaman digunakan dalam jangka waktu lama** untuk pencatatan jadwal penerbangan harian.

---

## 1. Masalah pada Tampilan Sebelumnya & Solusi Desain

| Area | Kondisi Sebelumnya | Perbaikan pada Desain Baru |
| :--- | :--- | :--- |
| **Judul Aplikasi** | Terpotong (`Air Fligh...`) karena berdesakan dengan teks sinkronisasi. | Menggunakan judul penuh `Air Flight Log` dengan ikon ringkas dan *chip* status sinkronisasi (`26 Des · 20.40`). |
| **Kepadatan Kartu** | Data ditumpuk vertikal 1 kolom (`Registrasi`, `PIC`, `SIC/POB`), membuat 1 kartu sangat tinggi dan melelahkan saat *scroll*. | Diubah menjadi **grid 3 kolom sejajar** dengan angka *tabular monospace* sehingga 2–3 penerbangan langsung terbaca dalam satu layar. |
| **Kenyamanan Mata** | Latar putih/krem polos dengan garis batas (*outline*) tebal di setiap input. | Menggunakan warna dasar **Warm Alabaster Paper (`#FAF9F5`)** yang meredam silau layar dan garis batas tipis ber-kontras lembut. |
| **Formulir Input** | Label bertumpuk di atas garis kotak (*outlined fieldset*) dan 6 kolom ditumpuk memanjang ke bawah. | Diubah menjadi *slide-up sheet* dengan **label di atas kolom** dan pengelompokan 2 kolom (`Tanggal` + `Registrasi`, `PIC` + `SIC / POB`). |

---

## 2. Palet Warna (Ramah Mata Jangka Panjang)

Palet ini menghindari gradasi mencolok, warna neon, atau putih murni (`#FFFFFF`) sebagai latar utama halaman.

| Peran Warna | Nama Token | Kode Hex | Fungsi Penggunaan |
| :--- | :--- | :--- | :--- |
| **Latar Utama** | `surface` | `#FAF9F5` | Latar halaman utama bernuansa kertas hangat agar mata tidak cepat lelah. |
| **Permukaan Kartu** | `surface-container-lowest` | `#FFFFFF` | Kartu jadwal penerbangan dan *sheet* formulir agar terpisah lembut dari latar. |
| **Latar Input** | `surface-container-low` | `#F5F4F0` | Kolom isian formulir dan kotak ringkasan jumlah penerbangan. |
| **Teks Utama** | `on-surface` | `#1B1C1A` | Hitam arang lembut (bukan `#000000` pekat) untuk kenyamanan membaca teks panjang. |
| **Teks Sekunder** | `on-surface-variant` | `#41484B` | Label kolom (`Registrasi`, `PIC`), subjudul, dan keterangan kosong. |
| **Aksen Utama** | `primary` | `#003644` | *Slate-teal* khas instrumen aviasi untuk tombol simpan, fokus input, dan rute. |
| **Aksen Sekunder** | `secondary` | `#A23F22` | *Muted rust* untuk tombol melayang (`+ Tambah penerbangan`) dan angka ringkasan (`16`). |
| **Garis Batas** | `outline-variant` | `#C0C8CB` | Garis pemisah tipis (`1px`) tanpa bayangan berat (*drop shadow*). |

---

## 3. Tipografi & Keterbacaan

Menggunakan tiga jenis huruf fungsional dari Google Fonts:

1. **Plus Jakarta Sans** (*Headline & Title*) — Bersih, modern, dan proporsional untuk judul `Buku penerbangan` (`28px`) dan tanggal kartu (`16px`).
2. **Inter** (*Body & Label*) — Jarak antar huruf dan tinggi baris lega (`14px` / `20px`) untuk deskripsi dan label.
3. **JetBrains Mono** (*Kode & Angka*) — Digunakan khusus pada `Registrasi`, `PIC`, `SIC / POB`, `Tanggal`, dan `Rute` dengan properti `tabular-nums` agar angka sejajar rapi secara vertikal.

---

## 4. Struktur Layout & Komponen

### A. Layar Utama (`Buku penerbangan`)
1. **Top App Bar (Sticky):** Ikon pesawat + `Air Flight Log` di kiri, tombol sinkronisasi (`26 Des · 20.40`) di kanan.
2. **Header & Ringkasan:** Judul halaman di kiri, kartu kecil angka total (`16` dengan sublabel `1 input manual`) di kanan.
3. **Bar Pencarian & Filter:**
   - Kolom pencarian penuh (`Cari registrasi, PIC, atau rute`).
   - 2 filter sejajar: `Semua tanggal` dan `Semua sumber` (`Spreadsheet` / `Input manual`).
4. **Kartu Penerbangan:**
   - **Header:** Tanggal + *badge* sumber (`Spreadsheet` atau `Manual`) + tombol ikon *Edit* dan *Hapus*.
   - **Body (Grid 3 Kolom):** `Registrasi` | `PIC` | `SIC / POB`.
   - **Footer:** Rute penerbangan (`CGK → DPS`) dan `Remark` singkat.
5. **Floating Action Button (FAB):** `+ Tambah penerbangan` di kanan bawah dengan jarak aman (`88px` *padding* bawah pada daftar agar kartu terakhir tidak tertutup).

### B. Formulir (`Tambah penerbangan`)
Ditampilkan sebagai **Slide-Up Sheet** agar mudah dijangkau ibu jari saat menggunakan ponsel:
- **Baris 1 (2 Kolom):** `Tanggal` (format `YYYY-MM-DD`) dan `Registrasi`.
- **Baris 2 (2 Kolom):** `PIC` dan `SIC / POB`.
- **Baris 3 (Penuh):** `Rute penerbangan`.
- **Baris 4 (Penuh):** `Remark` (*textarea* 3 baris, opsional).
- **Footer Aksi:** Tombol `Batal` (sekunder) dan `Simpan penerbangan` (utama, memenuhi lebar sisa).
