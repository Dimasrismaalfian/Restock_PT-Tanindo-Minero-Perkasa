-- =====================================================================
-- Database : db_saw_restock
-- Sistem   : Dashboard SAW Prioritas Restock Spare Part Mesin Kapal
-- Studi    : PT Tanindo Minero Perkasa
-- DBMS     : MySQL 8.x / MariaDB 10.4+ (InnoDB, utf8mb4)
-- =====================================================================

CREATE DATABASE IF NOT EXISTS db_saw_restock
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE db_saw_restock;

-- ---------------------------------------------------------------------
-- 1. users : akun login
-- ---------------------------------------------------------------------
CREATE TABLE users (
  id_user      INT UNSIGNED NOT NULL AUTO_INCREMENT,
  nama         VARCHAR(100) NOT NULL,
  username     VARCHAR(50)  NOT NULL,
  password     VARCHAR(255) NOT NULL COMMENT 'hash (password_hash / bcrypt)',
  role         ENUM('admin','gudang','manajer') NOT NULL DEFAULT 'gudang',
  is_active    TINYINT(1)   NOT NULL DEFAULT 1,
  created_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id_user),
  UNIQUE KEY uq_users_username (username)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. kategori : kategori spare part (mis. Filter, Pompa, Injector)
-- ---------------------------------------------------------------------
CREATE TABLE kategori (
  id_kategori   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  nama_kategori VARCHAR(100) NOT NULL,
  PRIMARY KEY (id_kategori),
  UNIQUE KEY uq_kategori_nama (nama_kategori)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. spareparts : data master spare part (alternatif SAW)
-- ---------------------------------------------------------------------
CREATE TABLE spareparts (
  id_sparepart  INT UNSIGNED NOT NULL AUTO_INCREMENT,
  kode_part     VARCHAR(30)  NOT NULL,
  nama_part     VARCHAR(150) NOT NULL,
  id_kategori   INT UNSIGNED NULL,
  merk          VARCHAR(100) NULL,
  satuan        VARCHAR(20)  NOT NULL DEFAULT 'pcs',
  keterangan    TEXT NULL,
  created_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id_sparepart),
  UNIQUE KEY uq_sparepart_kode (kode_part),
  KEY idx_sparepart_kategori (id_kategori),
  CONSTRAINT fk_sparepart_kategori FOREIGN KEY (id_kategori)
    REFERENCES kategori (id_kategori) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. periode : periode perhitungan SAW (bulanan / mingguan)
-- ---------------------------------------------------------------------
CREATE TABLE periode (
  id_periode    INT UNSIGNED NOT NULL AUTO_INCREMENT,
  nama_periode  VARCHAR(50) NOT NULL COMMENT 'mis. Desember 2026',
  tgl_mulai     DATE NOT NULL,
  tgl_selesai   DATE NOT NULL,
  PRIMARY KEY (id_periode),
  UNIQUE KEY uq_periode_nama (nama_periode)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. kriteria : C1..C10, jenis (benefit/cost), bobot
-- ---------------------------------------------------------------------
CREATE TABLE kriteria (
  id_kriteria   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  kode          VARCHAR(5)   NOT NULL COMMENT 'C1..C10',
  nama_kriteria VARCHAR(100) NOT NULL,
  jenis         ENUM('benefit','cost') NOT NULL,
  bobot         DECIMAL(5,4) NOT NULL COMMENT 'total seluruh bobot = 1',
  satuan        VARCHAR(30)  NULL COMMENT 'mis. hari, bulan, pcs, Rp',
  keterangan    VARCHAR(255) NULL,
  PRIMARY KEY (id_kriteria),
  UNIQUE KEY uq_kriteria_kode (kode),
  CONSTRAINT chk_kriteria_bobot CHECK (bobot >= 0 AND bobot <= 1)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. data_stok : nilai C1..C10 per spare part per periode
--    (satu baris = satu baris matriks keputusan)
-- ---------------------------------------------------------------------
CREATE TABLE data_stok (
  id_data               INT UNSIGNED NOT NULL AUTO_INCREMENT,
  id_periode            INT UNSIGNED NOT NULL,
  id_sparepart          INT UNSIGNED NOT NULL,
  c1_sisa_stok          INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Sisa Stok (pcs)',
  c2_masa_simpan        INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Masa Simpan Produk (bulan)',
  c3_frek_permintaan    INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Frekuensi Permintaan (kali/periode)',
  c4_waktu_pengiriman   INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Waktu Pengiriman / lead time (hari)',
  c5_harga              DECIMAL(15,2) NOT NULL DEFAULT 0 COMMENT 'Harga Barang (Rp)',
  c6_stok_min           INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Stok Minimum (pcs)',
  c7_stok_max           INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Stok Maksimum (pcs)',
  c8_umur_stok          INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Umur Stok (bulan)',
  c9_jml_pengeluaran    INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Jumlah Pengeluaran Barang (pcs)',
  c10_po_belum_diterima INT UNSIGNED  NOT NULL DEFAULT 0 COMMENT 'Jumlah PO Belum Diterima (pcs)',
  created_by            INT UNSIGNED NULL,
  created_at            TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at            TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id_data),
  UNIQUE KEY uq_data_periode_part (id_periode, id_sparepart),
  KEY idx_data_sparepart (id_sparepart),
  CONSTRAINT fk_data_periode FOREIGN KEY (id_periode)
    REFERENCES periode (id_periode) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_data_sparepart FOREIGN KEY (id_sparepart)
    REFERENCES spareparts (id_sparepart) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_data_user FOREIGN KEY (created_by)
    REFERENCES users (id_user) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. hasil_saw : hasil perhitungan (skor V dan ranking) per periode
--    Menyimpan snapshot bobot agar riwayat tetap valid jika bobot berubah
-- ---------------------------------------------------------------------
CREATE TABLE hasil_saw (
  id_hasil       INT UNSIGNED NOT NULL AUTO_INCREMENT,
  id_periode     INT UNSIGNED NOT NULL,
  id_sparepart   INT UNSIGNED NOT NULL,
  skor_v         DECIMAL(8,6) NOT NULL,
  ranking        INT UNSIGNED NOT NULL,
  prioritas      ENUM('Tinggi','Sedang','Rendah') NOT NULL,
  nilai_normalisasi JSON NULL COMMENT 'matriks normalisasi R per kriteria (opsional)',
  bobot_snapshot    JSON NULL COMMENT 'bobot & jenis saat perhitungan (opsional)',
  dihitung_oleh  INT UNSIGNED NULL,
  tgl_hitung     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id_hasil),
  UNIQUE KEY uq_hasil_periode_part (id_periode, id_sparepart),
  KEY idx_hasil_ranking (id_periode, ranking),
  CONSTRAINT fk_hasil_periode FOREIGN KEY (id_periode)
    REFERENCES periode (id_periode) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_hasil_sparepart FOREIGN KEY (id_sparepart)
    REFERENCES spareparts (id_sparepart) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_hasil_user FOREIGN KEY (dihitung_oleh)
    REFERENCES users (id_user) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- =====================================================================
-- DATA AWAL (SEED)
-- =====================================================================

-- Kriteria: jenis dan bobot adalah USULAN AWAL (total bobot = 1.0000)
-- Silakan sesuaikan dengan hasil wawancara / AHP / kebijakan perusahaan.
INSERT INTO kriteria (kode, nama_kriteria, jenis, bobot, satuan) VALUES
('C1',  'Sisa Stok',                 'cost',    0.2000, 'pcs'),
('C2',  'Masa Simpan Produk',        'benefit', 0.0500, 'bulan'),
('C3',  'Frekuensi Permintaan',      'benefit', 0.1500, 'kali'),
('C4',  'Waktu Pengiriman',          'benefit', 0.1000, 'hari'),
('C5',  'Harga Barang',              'cost',    0.0500, 'Rp'),
('C6',  'Stok Minimum',              'benefit', 0.1000, 'pcs'),
('C7',  'Stok Maksimum',             'benefit', 0.0500, 'pcs'),
('C8',  'Umur Stok',                 'cost',    0.0500, 'bulan'),
('C9',  'Jumlah Pengeluaran Barang', 'benefit', 0.1500, 'pcs'),
('C10', 'Jumlah PO Belum Diterima',  'cost',    0.1000, 'pcs');

INSERT INTO kategori (nama_kategori) VALUES
('Filter'), ('Pompa'), ('Injector'), ('Seal & Gasket'), ('Bearing');

-- Akun admin awal. GANTI hash ini: password di bawah hanyalah placeholder.
-- Buat hash dengan password_hash('passwordAnda', PASSWORD_DEFAULT) di PHP.
INSERT INTO users (nama, username, password, role) VALUES
('Administrator', 'admin', '$2y$10$GANTI_DENGAN_HASH_PASSWORD_ANDA', 'admin');

-- =====================================================================
-- VIEW: matriks keputusan siap hitung (data_stok + info spare part)
-- =====================================================================
CREATE OR REPLACE VIEW v_matriks_keputusan AS
SELECT
  d.id_periode,
  s.id_sparepart,
  s.kode_part,
  s.nama_part,
  d.c1_sisa_stok, d.c2_masa_simpan, d.c3_frek_permintaan, d.c4_waktu_pengiriman,
  d.c5_harga, d.c6_stok_min, d.c7_stok_max, d.c8_umur_stok,
  d.c9_jml_pengeluaran, d.c10_po_belum_diterima
FROM data_stok d
JOIN spareparts s ON s.id_sparepart = d.id_sparepart;

-- =====================================================================
-- VIEW: peringkat prioritas restock (untuk dashboard)
-- =====================================================================
CREATE OR REPLACE VIEW v_ranking_restock AS
SELECT
  h.id_periode,
  p.nama_periode,
  h.ranking,
  s.kode_part,
  s.nama_part,
  k.nama_kategori,
  h.skor_v,
  h.prioritas,
  d.c1_sisa_stok,
  d.c6_stok_min,
  d.c10_po_belum_diterima
FROM hasil_saw h
JOIN periode    p ON p.id_periode   = h.id_periode
JOIN spareparts s ON s.id_sparepart = h.id_sparepart
LEFT JOIN kategori k ON k.id_kategori = s.id_kategori
LEFT JOIN data_stok d ON d.id_periode = h.id_periode AND d.id_sparepart = h.id_sparepart
ORDER BY h.id_periode, h.ranking;

-- =====================================================================
-- CONTOH QUERY: validasi total bobot (harus = 1)
-- SELECT SUM(bobot) AS total_bobot FROM kriteria;
--
-- CONTOH QUERY: nilai min/max tiap kolom untuk normalisasi SAW (periode 1)
-- SELECT
--   MAX(c1_sisa_stok) max_c1, MIN(NULLIF(c1_sisa_stok,0)) min_c1,
--   MAX(c3_frek_permintaan) max_c3, ...
-- FROM data_stok WHERE id_periode = 1;
-- =====================================================================
