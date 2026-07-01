"""
Генерация синтетической реляционной базы данных продаж интернет-магазина:
customers, products, orders, order_items.
Загружается в SQLite (для лёгкого локального запуска), схема и запросы
написаны в PostgreSQL-совместимом синтаксисе.
"""
import sqlite3
import numpy as np
import pandas as pd
from datetime import datetime, timedelta

rng = np.random.default_rng(11)

N_CUSTOMERS = 350
regions = ["Москва", "Санкт-Петербург", "Новосибирск", "Екатеринбург", "Казань", "Другие города"]
region_p = [0.30, 0.18, 0.10, 0.09, 0.08, 0.25]
segments = ["Розница", "Малый бизнес", "Корпоративный"]
segment_p = [0.70, 0.24, 0.06]

customers = pd.DataFrame({
    "customer_id": range(1, N_CUSTOMERS + 1),
    "customer_name": [f"Клиент {i}" for i in range(1, N_CUSTOMERS + 1)],
    "region": rng.choice(regions, N_CUSTOMERS, p=region_p),
    "segment": rng.choice(segments, N_CUSTOMERS, p=segment_p),
})

categories = {
    "Электроника": (3000, 60000),
    "Дом и сад": (500, 15000),
    "Одежда": (800, 8000),
    "Красота и здоровье": (300, 5000),
    "Спорт и отдых": (600, 20000),
    "Книги": (250, 2000),
}
product_rows = []
pid = 1
for cat, (lo, hi) in categories.items():
    n_products = rng.integers(8, 14)
    for _ in range(n_products):
        price = round(rng.uniform(lo, hi), 2)
        product_rows.append({
            "product_id": pid,
            "product_name": f"{cat} — товар {pid}",
            "category": cat,
            "price": price,
        })
        pid += 1
products = pd.DataFrame(product_rows)

N_ORDERS = 3200
start_date = datetime(2025, 7, 1)
end_date = datetime(2026, 6, 30)
date_range_days = (end_date - start_date).days

# сезонность: пик в ноябре-декабре (распродажи) и марте
def seasonal_weight(date):
    month = date.month
    weights = {11: 1.6, 12: 1.8, 3: 1.3, 1: 0.7}
    return weights.get(month, 1.0)

order_dates = []
for _ in range(N_ORDERS):
    while True:
        d = start_date + timedelta(days=int(rng.integers(0, date_range_days)))
        if rng.uniform(0, 1) < seasonal_weight(d) / 1.8:
            order_dates.append(d)
            break

orders = pd.DataFrame({
    "order_id": range(1, N_ORDERS + 1),
    "customer_id": rng.choice(customers["customer_id"], N_ORDERS),
    "order_date": order_dates,
})
orders = orders.sort_values("order_date").reset_index(drop=True)
orders["order_id"] = range(1, N_ORDERS + 1)

order_items_rows = []
oi_id = 1
for order_id in orders["order_id"]:
    n_items = rng.choice([1, 2, 3, 4], p=[0.45, 0.30, 0.17, 0.08])
    chosen_products = rng.choice(products["product_id"], size=n_items, replace=False)
    for prod_id in chosen_products:
        qty = int(rng.choice([1, 2, 3], p=[0.7, 0.22, 0.08]))
        unit_price = float(products.loc[products["product_id"] == prod_id, "price"].iloc[0])
        discount = float(rng.choice([0, 0, 0, 0.05, 0.10, 0.15], p=[0.55, 0.1, 0.1, 0.1, 0.1, 0.05]))
        order_items_rows.append({
            "order_item_id": oi_id,
            "order_id": order_id,
            "product_id": int(prod_id),
            "quantity": qty,
            "unit_price": unit_price,
            "discount": discount,
        })
        oi_id += 1

order_items = pd.DataFrame(order_items_rows)

customers.to_csv("./data/customers.csv", index=False)
products.to_csv("./data/products.csv", index=False)
orders.to_csv("./data/orders.csv", index=False)
order_items.to_csv("./data/order_items.csv", index=False)

conn = sqlite3.connect("./data/sales.db")
customers.to_sql("customers", conn, if_exists="replace", index=False)
products.to_sql("products", conn, if_exists="replace", index=False)
orders.to_sql("orders", conn, if_exists="replace", index=False)
order_items.to_sql("order_items", conn, if_exists="replace", index=False)
conn.close()

print("customers:", customers.shape)
print("products:", products.shape)
print("orders:", orders.shape)
print("order_items:", order_items.shape)
total_revenue = (order_items["quantity"] * order_items["unit_price"] * (1 - order_items["discount"])).sum()
print(f"Общая выручка: {total_revenue:,.2f}")
