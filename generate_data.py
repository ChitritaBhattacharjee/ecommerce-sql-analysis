"""Generate a reproducible synthetic e-commerce dataset (seed=42).

Outputs 4 CSVs in ./data:
  customers.csv, products.csv, orders.csv, order_items.csv

A small number of deliberate data-quality issues (NULL emails / NULL ages)
are injected so the cleaning step in sql/03_data_cleaning.sql has real work.
"""
import random
from datetime import date, datetime, timedelta
import csv, os

random.seed(42)
OUT = os.path.join(os.path.dirname(__file__), "data")
os.makedirs(OUT, exist_ok=True)

N_CUSTOMERS, N_ORDERS = 800, 6000
START, END = date(2023, 1, 1), date(2024, 12, 31)

CITIES = [("Mumbai","Maharashtra"),("Delhi","Delhi"),("Bengaluru","Karnataka"),
          ("Kolkata","West Bengal"),("Chennai","Tamil Nadu"),("Hyderabad","Telangana"),
          ("Pune","Maharashtra"),("Ahmedabad","Gujarat"),("Jaipur","Rajasthan"),
          ("Lucknow","Uttar Pradesh")]
MALE = ["Aarav","Vivaan","Aditya","Ishaan","Rohan","Arjun","Kabir","Sourav","Debasish","Rahul","Amit"]
FEMALE = ["Riya","Ananya","Diya","Priya","Sneha","Neha","Pooja","Kavya","Sana"]
LAST = ["Sharma","Verma","Das","Ghosh","Banerjee","Mukherjee","Patel","Iyer","Reddy",
        "Singh","Khan","Gupta","Nair","Mehta","Chatterjee"]

# (category, product, price, unit_cost_ratio)
CATALOG = {
 "Electronics": [("Wireless Earbuds",2499),("Smart Watch",5999),("Bluetooth Speaker",1999),
                 ("Power Bank 20000mAh",1799),("Webcam HD",2299),("Mechanical Keyboard",3499),
                 ("Gaming Mouse",1499),("USB-C Hub",1299),("Tablet 10in",14999),("LED Monitor 24in",9999)],
 "Fashion":     [("Cotton T-Shirt",499),("Denim Jeans",1499),("Running Shoes",2999),
                 ("Hoodie",1299),("Formal Shirt",999),("Sneakers",2499),("Backpack",1199),
                 ("Sunglasses",799),("Leather Wallet",699),("Winter Jacket",3499)],
 "Home & Kitchen":[("Non-stick Pan",899),("Mixer Grinder",3299),("Air Fryer",5499),
                 ("Water Bottle",399),("Bedsheet Set",1299),("Dinner Set 24pc",2199),
                 ("Vacuum Flask",749),("Electric Kettle",1099),("Wall Clock",599),("Storage Boxes",499)],
 "Beauty":      [("Face Wash",249),("Moisturizer",449),("Sunscreen SPF50",549),("Hair Serum",649),
                 ("Perfume 100ml",1299),("Lipstick",399),("Shampoo 500ml",349),("Beard Trimmer",1499)],
 "Books":       [("Data Analysis with SQL",599),("Python Crash Course",699),("Atomic Habits",449),
                 ("The Pragmatic Programmer",899),("Statistics Made Easy",549),("Deep Work",399)],
 "Sports":      [("Yoga Mat",699),("Dumbbell Set 10kg",1999),("Cricket Bat",2499),
                 ("Football",799),("Skipping Rope",299),("Resistance Bands",499)],
}
# category popularity weights
CAT_W = {"Electronics":22,"Fashion":26,"Home & Kitchen":18,"Beauty":14,"Books":10,"Sports":10}

# ---------- products ----------
products, pid = [], 1
for cat, items in CATALOG.items():
    for name, price in items:
        cost = round(price * random.uniform(0.45, 0.72), 2)
        products.append((pid, name, cat, price, cost))
        pid += 1
with open(f"{OUT}/products.csv","w",newline="",encoding="utf-8") as f:
    w = csv.writer(f, lineterminator="\n"); w.writerow(["product_id","product_name","category","unit_price","unit_cost"])
    w.writerows(products)

# ---------- customers ----------
customers = []
for cid in range(1, N_CUSTOMERS+1):
    gender = random.choice(["Male","Female"])
    fn, ln = random.choice(MALE if gender == "Male" else FEMALE), random.choice(LAST)
    city, state = random.choice(CITIES)
    signup = START + timedelta(days=random.randint(0, 600))
    email = f"{fn.lower()}.{ln.lower()}{cid}@example.com"
    age = random.randint(18, 65)
    # inject a few NULLs
    if random.random() < 0.01: email = ""
    if random.random() < 0.015: age = ""
    customers.append((cid, f"{fn} {ln}", email, gender, age, city, state, signup.isoformat()))
with open(f"{OUT}/customers.csv","w",newline="",encoding="utf-8") as f:
    w = csv.writer(f, lineterminator="\n")
    w.writerow(["customer_id","full_name","email","gender","age","city","state","signup_date"])
    w.writerows(customers)

# ---------- orders & items ----------
# Activity skew: a minority of customers are "heavy" buyers (Pareto-like)
weights = [8 if random.random() < 0.15 else 1 for _ in range(N_CUSTOMERS)]
signup_by = {c[0]: date.fromisoformat(c[7]) for c in customers}
by_cat = {}
for p in products: by_cat.setdefault(p[2], []).append(p)

PAY = ["UPI","Credit Card","Debit Card","Net Banking","Cash on Delivery"]
PAY_W = [45,22,15,8,10]
STATUS = ["Delivered","Cancelled","Returned"]
STATUS_W = [88,6,6]
days_span = (END - START).days

orders, items, oid, iid = [], [], 1, 1
while oid <= N_ORDERS:
    cid = random.choices(range(1, N_CUSTOMERS+1), weights)[0]
    # seasonality: Oct-Dec heavier
    d = START + timedelta(days=random.randint(0, days_span))
    if d.month not in (10,11,12) and random.random() < 0.15:
        continue
    if d < signup_by[cid]:
        d = signup_by[cid] + timedelta(days=random.randint(0, 120))
        if d > END: continue
    t = datetime(2000,1,1, random.choices(range(24),
        [1,1,1,1,1,1,2,3,4,5,6,6,6,5,5,5,6,7,8,9,9,7,4,2])[0], random.randint(0,59))
    status = random.choices(STATUS, STATUS_W)[0]
    pay = random.choices(PAY, PAY_W)[0]
    discount_pct = random.choices([0,5,10,15,20],[55,15,15,10,5])[0]
    orders.append((oid, cid, d.isoformat(), t.strftime("%H:%M:%S"), status, pay, discount_pct))
    for _ in range(random.choices([1,2,3,4],[55,28,12,5])[0]):
        cat = random.choices(list(CAT_W), list(CAT_W.values()))[0]
        p = random.choice(by_cat[cat])
        qty = random.choices([1,2,3,4,5],[60,22,10,5,3])[0]
        items.append((iid, oid, p[0], qty, p[3]))
        iid += 1
    oid += 1

with open(f"{OUT}/orders.csv","w",newline="",encoding="utf-8") as f:
    w = csv.writer(f, lineterminator="\n")
    w.writerow(["order_id","customer_id","order_date","order_time","status","payment_method","discount_pct"])
    w.writerows(orders)
with open(f"{OUT}/order_items.csv","w",newline="",encoding="utf-8") as f:
    w = csv.writer(f, lineterminator="\n")
    w.writerow(["order_item_id","order_id","product_id","quantity","unit_price"])
    w.writerows(items)

print(f"customers={len(customers)} products={len(products)} orders={len(orders)} order_items={len(items)}")
