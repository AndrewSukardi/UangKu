// Shared by fresh installs and the v1 → v2 upgrade. Freeze the old localized
// names here so upgrades can recognize presets previously saved as custom
// categories, even after the app's translations change.
const categoryDefaultsV2 = [
  r'''
CREATE TEMP TABLE category_defaults_v2 AS
WITH presets(type, parent, name, icon, position, color, indonesian, chinese) AS (
  VALUES
    ('expense', NULL, 'Family', 'emoji:family', 11, '#0D9488', 'Keluarga', '家庭'),
    ('expense', NULL, 'Personal care', 'emoji:beauty', 12, '#DB2777', 'Perawatan diri', '个人护理'),
    ('expense', NULL, 'Gifts & donations', 'emoji:giving', 13, '#E11D48', 'Hadiah & donasi', '礼物与捐赠'),
    ('expense', NULL, 'Bank Fees', 'emoji:fee', 14, '#475569', 'Biaya Bank', '银行费用'),
    ('expense', 'Food & Drink', 'Dining out', 'emoji:dining', 1, NULL, 'Makan di luar', '外出就餐'),
    ('expense', 'Food & Drink', 'Food delivery', 'emoji:takeout', 2, NULL, 'Pesan antar makanan', '外卖'),
    ('expense', 'Food & Drink', 'Snacks', 'emoji:snacks', 3, NULL, 'Camilan', '零食'),
    ('expense', 'Transport', 'Public Transport', 'emoji:publicTransport', 1, NULL, 'Transportasi umum', '公共交通'),
    ('expense', 'Transport', 'Ride-hailing', 'emoji:scooter', 2, NULL, 'Ojek & taksi online', '网约车'),
    ('expense', 'Transport', 'Parking & tolls', 'emoji:parking', 3, NULL, 'Parkir & tol', '停车与过路费'),
    ('expense', 'Housing', 'Rent', 'emoji:apartment', 1, NULL, 'Sewa', '租金'),
    ('expense', 'Housing', 'Home repairs', 'emoji:repairs', 2, NULL, 'Perbaikan rumah', '房屋维修'),
    ('expense', 'Bills & Utilities', 'Electricity', 'emoji:bills', 1, NULL, 'Listrik', '电费'),
    ('expense', 'Bills & Utilities', 'Water', 'emoji:water', 2, NULL, 'Air', '水'),
    ('expense', 'Bills & Utilities', 'Internet', 'emoji:internet', 3, NULL, 'Internet', '网络'),
    ('expense', 'Bills & Utilities', 'Mobile data', 'emoji:mobile', 4, NULL, 'Pulsa & paket data', '手机话费与流量'),
    ('expense', 'Bills & Utilities', 'Subscriptions', 'emoji:subscriptions', 5, NULL, 'Langganan', '订阅'),
    ('expense', 'Bills & Utilities', 'Taxes', 'emoji:tax', 6, NULL, 'Pajak', '税款'),
    ('expense', 'Health', 'Doctor visits', 'emoji:hospital', 1, NULL, 'Biaya dokter', '看诊费'),
    ('expense', 'Health', 'Medicine', 'emoji:medicine', 2, NULL, 'Obat', '药品'),
    ('expense', 'Health', 'Health insurance', 'emoji:insurance', 3, NULL, 'Asuransi kesehatan', '医疗保险'),
    ('expense', 'Health', 'Fitness', 'emoji:fitness', 4, NULL, 'Kebugaran', '健身'),
    ('expense', 'Education', 'Tuition', 'emoji:education', 1, NULL, 'Uang sekolah', '学费'),
    ('expense', 'Education', 'Books', 'emoji:books', 2, NULL, 'Buku', '书籍'),
    ('expense', 'Shopping', 'Clothes', 'emoji:clothes', 1, NULL, 'Pakaian', '衣服'),
    ('expense', 'Shopping', 'Electronics', 'emoji:electronics', 2, NULL, 'Elektronik', '电子产品'),
    ('expense', 'Family', 'Childcare', 'emoji:baby', 1, NULL, 'Pengasuhan anak', '托育'),
    ('expense', 'Family', 'Family support', 'emoji:heart', 2, NULL, 'Bantuan keluarga', '家庭资助'),
    ('expense', 'Family', 'Pets', 'emoji:pets', 3, NULL, 'Hewan peliharaan', '宠物'),
    ('expense', 'Personal care', 'Haircut', 'emoji:haircut', 1, NULL, 'Potong rambut', '理发'),
    ('expense', 'Personal care', 'Skincare', 'emoji:skincare', 2, NULL, 'Perawatan kulit', '护肤'),
    ('expense', 'Gifts & donations', 'Gifts', 'emoji:gift', 1, NULL, 'Hadiah', '礼物'),
    ('expense', 'Gifts & donations', 'Charity', 'emoji:giving', 2, NULL, 'Amal', '慈善'),
    ('income', NULL, 'Side income', 'emoji:business', 4, '#0D9488', 'Penghasilan tambahan', '副业收入'),
    ('income', NULL, 'Gifts', 'emoji:gift', 5, '#DB2777', 'Hadiah', '礼物'),
    ('income', NULL, 'Allowance', 'emoji:wallet', 6, '#2563EB', 'Uang saku', '零花钱'),
    ('income', NULL, 'Refunds', 'emoji:repayment', 7, '#0891B2', 'Pengembalian dana', '退款'),
    ('income', NULL, 'Cashback', 'emoji:card', 8, '#D97706', 'Uang kembali', '返现'),
    ('income', 'Salary', 'Overtime', 'emoji:calendar', 1, NULL, 'Uang lembur', '加班费'),
    ('income', 'Investment', 'Interest', 'emoji:savings', 1, NULL, 'Bunga', '利息'),
    ('income', 'Investment', 'Dividends', 'emoji:investment', 2, NULL, 'Dividen', '股息'),
    ('income', 'Investment', 'Rental Income', 'emoji:housing', 3, NULL, 'Pendapatan sewa', '租金收入'),
    ('income', 'Side income', 'Freelance', 'emoji:work', 1, NULL, 'Pekerjaan lepas', '自由职业'),
    ('income', 'Side income', 'Sales', 'emoji:sale', 2, NULL, 'Penjualan', '销售'),
    ('income', 'Side income', 'Commission', 'emoji:income', 3, NULL, 'Komisi', '佣金')
)
SELECT lower(hex(randomblob(16))) AS uuid, *
FROM presets AS p
WHERE NOT EXISTS (
  SELECT 1 FROM categories AS c
  WHERE c.type = p.type
    AND trim(c.name) COLLATE NOCASE IN (p.name, p.indonesian, p.chinese)
)
''',
  // The unique icon index is absent while migrations are running.
  r'''
INSERT INTO icons (created_at, kind, name, value, is_builtin)
SELECT strftime('%Y-%m-%dT%H:%M:%SZ','now'), 'asset', min(d.name), d.icon, 1
FROM category_defaults_v2 AS d
WHERE NOT EXISTS (SELECT 1 FROM icons WHERE kind = 'asset' AND value = d.icon)
GROUP BY d.icon
''',
  _insertParents,
  _insertChildren,
  'DROP TABLE temp.category_defaults_v2',
];

const _insertCategory = r'''
INSERT INTO categories
  (uuid, created_at, updated_at, parent_id, name, type, icon_id, color, sort_order)
SELECT d.uuid, strftime('%Y-%m-%dT%H:%M:%SZ','now'),
       strftime('%Y-%m-%dT%H:%M:%SZ','now'),
''';

const _insertParents =
    _insertCategory +
    r'''
       NULL, d.name, d.type, i.id, d.color, d.position
FROM category_defaults_v2 AS d
JOIN icons AS i ON i.kind = 'asset' AND i.value = d.icon
WHERE d.parent IS NULL
''';

// Skip deleted or archived parents. Only attach children of new groups to
// the parent created above, leaving existing custom groups untouched.
const _insertChildren =
    _insertCategory +
    r'''
       p.id, d.name, d.type, i.id, d.color, d.position
FROM category_defaults_v2 AS d
JOIN icons AS i ON i.kind = 'asset' AND i.value = d.icon
JOIN categories AS p ON p.name = d.parent AND p.type = d.type
WHERE p.parent_id IS NULL AND p.is_archived = 0 AND p.sort_order <> 90
  AND (p.name IN ('Food & Drink', 'Transport', 'Housing', 'Bills & Utilities',
                  'Health', 'Education', 'Shopping', 'Salary', 'Investment')
       OR p.uuid IN (SELECT uuid FROM category_defaults_v2))
''';
