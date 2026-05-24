import random
import traceback
from fastapi import APIRouter
from fastapi.responses import JSONResponse
from app.schemas import BreakdownRequest
import psycopg2
import os

DB_HOST = os.getenv("DB_HOST", "postgres")
DB_NAME = os.getenv("DB_NAME", "twin_db")
DB_USER = os.getenv("DB_USER", "admin")
DB_PASS = os.getenv("DB_PASS", "password")

router = APIRouter(prefix="/optimize", tags=["Optimization"])


# ====================================================================
# 1. СИМУЛЯЦІЯ ПОЛОМКИ (Кнопка UI)
# ====================================================================
@router.post("")
@router.post("/")
def optimize_production(request: BreakdownRequest):
    try:
        conn = psycopg2.connect(host=DB_HOST, database=DB_NAME, user=DB_USER, password=DB_PASS)
        cur = conn.cursor()

        cur.execute("SELECT name, current_load_kg, category FROM facilities WHERE id = %s", (request.facility_id,))
        fac = cur.fetchone()
        if not fac: return {"status": "ERROR"}

        fac_name, current_load, category = fac
        current_load = current_load or 0
        saved_money = float(current_load * 140.0)

        target_reserves = ['WH_CARCASS']
        target_state = 'CARCASS'

        if category == 'LINE_SLAUGHTER':
            target_reserves = ['LINE_BACKUP', 'WH_CARCASS']
            target_state = 'CARCASS'
        elif category == 'LINE_PROCESSING':
            target_reserves = ['LINE_BACKUP', 'WH_PROCESSED']
            target_state = 'PROCESSED'
        elif category in ('LINE_PACKAGING', 'TRUCK'):
            target_reserves = ['WH_FINISHED']
            target_state = 'PACKAGED'
        elif category == 'LINE_BACKUP':
            target_reserves = ['WH_PROCESSED', 'WH_CARCASS']
            target_state = 'PROCESSED'

        backup = None
        for t_cat in target_reserves:
            cur.execute("SELECT id, name FROM facilities WHERE category = %s AND UPPER(status) = 'OPERATIONAL' LIMIT 1",
                        (t_cat,))
            backup = cur.fetchone()
            if backup: break

        if backup and current_load > 0:
            cur.execute("UPDATE facilities SET current_load_kg = COALESCE(current_load_kg,0) + %s WHERE id = %s",
                        (current_load, backup[0]))
            cur.execute("UPDATE facilities SET current_load_kg = 0 WHERE id = %s", (request.facility_id,))
            cur.execute(
                "UPDATE product_batches SET current_facility_id = %s, state = %s, ticks_in_stage = 0 WHERE current_facility_id = %s",
                (backup[0], target_state, request.facility_id))
            action = f"АВТОМАТИКА: '{fac_name}' аварія! Евакуйовано на '{backup[1]}'."
        else:
            action = f"УВАГА: '{fac_name}' аварія! Евакуація неможлива, резерви відсутні."

        cur.execute(
            "INSERT INTO ai_decisions_log (facility_id, event_trigger, action_taken, estimated_saved_uah) VALUES (%s, 'BREAKDOWN', %s, %s)",
            (request.facility_id, action, saved_money))
        conn.commit()
        cur.close()
        conn.close()
        return {"status": "OPTIMIZED", "action_taken": action, "saved_uah": saved_money}
    except Exception as e:
        traceback.print_exc()
        return JSONResponse(status_code=500, content={"detail": str(e)})


# ====================================================================
# ====================================================================
# 2. ПОВІТРЯНА ТРИВОГА
# ====================================================================
@router.post("/air-raid")
def toggle_air_raid(req: dict):
    try:
        active = req.get("active", False)
        conn = psycopg2.connect(host=DB_HOST, database=DB_NAME, user=DB_USER, password=DB_PASS)
        cur = conn.cursor()

        if active:
            # Зупиняємо ВСЕ (Лінії, Фури, Магазини), крім Складів (вони працюють як буфер/укриття)
            cur.execute(
                "UPDATE facilities SET status = 'AIR_RAID_STOP' WHERE category NOT LIKE 'WH_%' AND UPPER(status) = 'OPERATIONAL'")

            # Записуємо в Аналітику ШІ
            cur.execute(
                "INSERT INTO ai_decisions_log (facility_id, event_trigger, action_taken, estimated_saved_uah) VALUES (NULL, 'ПОВІТРЯНА ТРИВОГА', '🚨 Евакуація ліній, зупинка транспорту та магазинів', 0)")

            cur.execute("""
                SELECT b.id, b.state, b.volume_kg, b.current_facility_id 
                FROM product_batches b JOIN facilities f ON b.current_facility_id = f.id 
                WHERE f.category LIKE 'LINE_%'
            """)
            for bid, state, volume, fac_id in cur.fetchall():
                volume = volume or 0
                wh_cat = 'WH_CARCASS' if state == 'CARCASS' else 'WH_PROCESSED' if state == 'PROCESSED' else 'WH_FINISHED'

                # Перевіряємо, чи є вільне місце на складі!
                cur.execute("SELECT id, max_capacity_kg, current_load_kg FROM facilities WHERE category = %s LIMIT 1",
                            (wh_cat,))
                wh = cur.fetchone()
                if wh:
                    wh_id, max_cap, curr_load = wh
                    # СТРАХОВКА: Евакуюємо ТІЛЬКИ якщо воно влізе
                    if curr_load + volume <= (max_cap or 5000):
                        cur.execute("UPDATE product_batches SET current_facility_id = %s WHERE id = %s", (wh_id, bid))
                        # ОДРАЗУ оновлюємо завантаженість складу, щоб не переповнити його наступною партією
                        cur.execute("UPDATE facilities SET current_load_kg = current_load_kg + %s WHERE id = %s",
                                    (volume, wh_id))
                    # Якщо місця немає, партія просто залишається на лінії!
        else:
            # Відновлюємо роботу
            cur.execute("UPDATE facilities SET status = 'OPERATIONAL' WHERE status = 'AIR_RAID_STOP'")

            # Записуємо відбій в Аналітику ШІ
            cur.execute(
                "INSERT INTO ai_decisions_log (facility_id, event_trigger, action_taken, estimated_saved_uah) VALUES (NULL, 'ВІДБІЙ ТРИВОГИ', '✅ Відновлення роботи підприємства', 0)")

            cur.execute("""
                SELECT f.id, f.production_capacity_kg_hour, f.max_capacity_kg,
                       COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED')), 0) as live_load
                FROM facilities f WHERE UPPER(f.status) = 'OPERATIONAL'
            """)
            fac_memory = {row[0]: {"cap": row[1] if row[1] and row[1] > 0 else row[2] or 5000, "load": row[3]} for row
                          in cur.fetchall()}

            restoration_map = [
                ('WH_CARCASS', 'CARCASS', 'LINE_SLAUGHTER'),
                ('WH_PROCESSED', 'PROCESSED', 'LINE_PROCESSING'),
                ('WH_FINISHED', 'PACKAGED', 'LINE_PACKAGING')
            ]

            for wh_cat, batch_state, target_line_cat in restoration_map:
                cur.execute(
                    "SELECT b.id, b.volume_kg FROM product_batches b JOIN facilities f ON b.current_facility_id = f.id WHERE f.category = %s AND b.state = %s",
                    (wh_cat, batch_state))
                for bid, b_vol in cur.fetchall():
                    b_vol = b_vol or 0
                    cur.execute("SELECT id FROM facilities WHERE category = %s AND UPPER(status) = 'OPERATIONAL'",
                                (target_line_cat,))
                    target_ids = [r[0] for r in cur.fetchall() if r[0] in fac_memory]
                    valid_targets = [tid for tid in target_ids if
                                     fac_memory[tid]["cap"] - fac_memory[tid]["load"] >= b_vol]
                    if valid_targets:
                        best_target_id = min(valid_targets, key=lambda tid: fac_memory[tid]["load"])
                        cur.execute("UPDATE product_batches SET current_facility_id = %s WHERE id = %s",
                                    (best_target_id, bid))
                        fac_memory[best_target_id]["load"] += b_vol

            cur.execute("""
                UPDATE facilities f SET current_load_kg = COALESCE((
                    SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')
                ), 0)
            """)
        conn.commit()
        cur.close()
        conn.close()
        return {"status": "SUCCESS"}
    except Exception as e:
        import traceback
        traceback.print_exc()
        from fastapi.responses import JSONResponse
        return JSONResponse(status_code=500, content={"detail": str(e)})


# ====================================================================
# 3. ОСНОВНИЙ ЦИКЛ КОНВЕЄРА (/tick)
# ====================================================================
@router.post("/tick")
def process_factory_tick(demand_multiplier: float = 1.0):
    try:
        conn = psycopg2.connect(host=DB_HOST, database=DB_NAME, user=DB_USER, password=DB_PASS)
        cur = conn.cursor()

        # cur.execute("SELECT count(*) FROM facilities WHERE status = 'AIR_RAID_STOP'")
        # if cur.fetchone()[0] > 0: return {"status": "SKIPPED"}

        # ДОДАЄМО: Створюємо колонку глобального часу (якщо її ще немає)
        # ДОДАЄМО: Створюємо колонку глобального часу (якщо її ще немає)
        try:
            cur.execute("ALTER TABLE product_batches ADD COLUMN IF NOT EXISTS total_ticks INTEGER DEFAULT 0")
            cur.execute("ALTER TABLE product_batches ADD COLUMN IF NOT EXISTS history_log TEXT DEFAULT ''")
        except:
            pass

        # ====================================================================
        # СТАДІЯ 0: ФОНОВИЙ ШІ-ЕВАКУАТОР
        # ====================================================================
        cur.execute("""
            SELECT b.id, b.state, f.category, f.name, f.id, b.volume_kg
            FROM product_batches b JOIN facilities f ON b.current_facility_id = f.id
            WHERE UPPER(f.status) = 'BROKEN'
        """)
        trapped = cur.fetchall()

        for bid, state, category, fac_name, fac_id, volume in trapped:
            target_state = state
            if state == 'CARCASS':
                target_cat = 'WH_CARCASS'
            elif state == 'PROCESSED':
                target_cat = 'WH_PROCESSED'
            else:
                target_cat = 'WH_FINISHED'
                target_state = 'PACKAGED'

            cur.execute("SELECT id FROM facilities WHERE category = %s AND UPPER(status) = 'OPERATIONAL' LIMIT 1",
                        (target_cat,))
            backup = cur.fetchone()

            if backup:
                cur.execute(
                    "UPDATE product_batches SET current_facility_id = %s, state = %s, ticks_in_stage = 0 WHERE id = %s",
                    (backup[0], target_state, bid))

        # --- СТАДІЯ 1: МАГАЗИНИ ---
        tick_lost_opportunity = 0  # Змінна для підрахунку втраченої вигоди
        tick_sold_kg = 0
        tick_cogs_sold = 0
        cur.execute("SELECT id, name FROM facilities WHERE category = 'STORE' AND UPPER(status) = 'OPERATIONAL'")
        for store_id, store_name in cur.fetchall():
            demand = int(random.randint(15, 40) * demand_multiplier)
            cur.execute(
                "SELECT id, volume_kg, ticks_in_stage, total_ticks FROM product_batches WHERE current_facility_id = %s AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD') ORDER BY id ASC",
                (store_id,))

            # Якщо магазин АБСОЛЮТНО ПОРОЖНІЙ, весь попит - це втрачена вигода!
            if cur.rowcount == 0:
                tick_lost_opportunity += demand
            else:
                for b_id, b_vol, b_ticks, b_total_ticks in cur.fetchall():
                    b_vol = b_vol or 0
                    b_ticks = b_ticks or 0
                    b_total_ticks = b_total_ticks or 0
                    # СОБІВАРТІСТЬ ПРОДАНОГО = 50(забій)+15(обробка)+7(пакування)+20(доставка) + зберігання(1 грн за 5 тактів)
                    cogs_per_kg = 92 + (b_total_ticks // 5)

                    if demand <= 0: break
                    if b_vol <= demand:
                        demand -= b_vol
                        tick_sold_kg += b_vol
                        hist_append = f"[{store_name} : {b_ticks} т.] ➡️ 💰ПРОДАНО"
                        cur.execute(
                            "UPDATE product_batches SET state = 'SOLD', current_facility_id = NULL, volume_kg = 0, history_log = COALESCE(history_log,'') || %s WHERE id = %s",
                            (hist_append, b_id))
                    else:
                        tick_sold_kg += demand
                        cur.execute("UPDATE product_batches SET volume_kg = volume_kg - %s WHERE id = %s",
                                    (demand, b_id))
                        demand = 0

                # Якщо м'ясо закінчилося в процесі продажу, а попит лишився
                if demand > 0:
                    tick_lost_opportunity += demand

        # --- СТАДІЯ 2: ЛОГІСТИКА ФУР ---
        cur.execute(
            "SELECT id, ticks_in_transit, max_capacity_kg, name FROM facilities WHERE category = 'TRUCK' AND UPPER(status) = 'OPERATIONAL'")
        for truck_id, c_ticks, t_cap, truck_name in cur.fetchall():
            c_ticks = c_ticks or 0
            r_ticks = 8
            t_cap = t_cap or 5000

            # Рахуємо загальну вагу вантажу, який зараз лежить у кузові цієї фури
            cur.execute(
                "SELECT COALESCE(SUM(volume_kg), 0) FROM product_batches WHERE current_facility_id = %s AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')",
                (truck_id,))
            truck_load = cur.fetchone()[0] or 0

            # ЗАХИСТ: Якщо фура порожня, вона не може бути в дорозі
            if truck_load == 0:
                cur.execute("UPDATE facilities SET ticks_in_transit = 0 WHERE id = %s", (truck_id,))
                c_ticks = 0

            # 1. ФУРА НА БАЗІ: Виїжджає ТІЛЬКИ якщо заповнена і є магазин, який забере ВЕСЬ її вантаж
            if c_ticks == 0:
                if truck_load >= (t_cap * 0.55):
                    # Шукаємо хоча б один магазин, де вільне місце БІЛЬШЕ або РІВНЕ вазі всієї фури
                    cur.execute("""
                                SELECT f.id, f.name FROM facilities f
                                WHERE f.category = 'STORE' AND UPPER(f.status) = 'OPERATIONAL'
                                  AND (f.max_capacity_kg - COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')), 0)) >= %s
                                ORDER BY (COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')), 0) * 1.0 / GREATEST(f.max_capacity_kg, 1)) ASC
                                LIMIT 1
                            """, (truck_load,))
                    target_store = cur.fetchone()

                    if target_store:
                        # Магазин, що вмістить усю фуру, знайдено. Починаємо рейс.
                        cur.execute(
                            "UPDATE product_batches SET history_log = COALESCE(history_log,'') || %s WHERE current_facility_id = %s AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')",
                            (f"🚚 Спецрейс до: {target_store[1]} ➡️ ", truck_id))
                        cur.execute("UPDATE facilities SET ticks_in_transit = 1 WHERE id = %s", (truck_id,))
                    else:
                        # Надлишок продукції спокійно чекає в кузові на базі, нові партії підуть на WH_FINISHED
                        pass

            # 2. ФУРА ВЖЕ В ДОРОЗІ ТА ПРИЇХАЛА В МІСТО
            else:
                if c_ticks + 1 >= r_ticks:
                    # Шукаємо магазин, який гарантовано вмістить ВЕСЬ вантаж (пріоритет найпустішому)
                    cur.execute("""
                                SELECT f.id, f.max_capacity_kg,
                                       COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')), 0) as s_load
                                FROM facilities f WHERE f.category = 'STORE' AND UPPER(f.status) = 'OPERATIONAL'
                                AND (f.max_capacity_kg - COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')), 0)) >= %s
                                ORDER BY s_load ASC LIMIT 1
                            """, (truck_load,))
                    store = cur.fetchone()

                    # Страховка: якщо за час руху попит різко впав, скидаємо вантаж у найменш заповнений операційний магазин
                    if not store:
                        cur.execute("""
                                                SELECT f.id, f.max_capacity_kg,
                                                       COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')), 0) as s_load
                                                FROM facilities f WHERE f.category = 'STORE' AND UPPER(f.status) = 'OPERATIONAL'
                                                ORDER BY (COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')), 0) * 1.0 / GREATEST(f.max_capacity_kg, 1)) ASC LIMIT 1
                                            """)
                        store = cur.fetchone()

                    if store:
                        s_id, s_max_cap, s_current_load = store
                        cur.execute(
                            "SELECT id, volume_kg, ticks_in_stage FROM product_batches WHERE current_facility_id = %s AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')",
                            (truck_id,))

                        for bid, b_vol, b_ticks in cur.fetchall():
                            b_vol = b_vol or 0
                            b_ticks = b_ticks or 0

                            if s_current_load + b_vol <= s_max_cap:
                                hist_append = f"[{truck_name} : {b_ticks} т.] ➡️ [Доставлено] ➡️ "
                                cur.execute(
                                    "UPDATE product_batches SET current_facility_id = %s, state = 'DELIVERED', ticks_in_stage = 0, history_log = COALESCE(history_log,'') || %s WHERE id = %s",
                                    (s_id, hist_append, bid))
                                s_current_load += b_vol

                        # Фіксуємо оновлену вагу магазину в базі даних
                        cur.execute("UPDATE facilities SET current_load_kg = %s WHERE id = %s", (s_current_load, s_id))

                    # Повернення фури на базу
                    cur.execute("UPDATE facilities SET ticks_in_transit = 0 WHERE id = %s", (truck_id,))
                else:
                    # Продовжує рух до міста
                    cur.execute("UPDATE facilities SET ticks_in_transit = %s WHERE id = %s", (c_ticks + 1, truck_id))

        # --- СТАДІЯ 3: КОНВЕЄР, РЕЗЕРВ ТА БУФЕРНІ СКЛАДИ ---
        # 1. Збільшуємо ОДНОЧАСНО локальний час (для ліній) і глобальний час (total_ticks)
        cur.execute(
            "UPDATE product_batches SET ticks_in_stage = COALESCE(ticks_in_stage, 0) + 1, total_ticks = COALESCE(total_ticks, 0) + 1 WHERE state NOT IN ('SOLD', 'SPOILED') AND current_facility_id IS NOT NULL")

        # 2. Псування тепер дивиться ТІЛЬКИ на ГЛОБАЛЬНИЙ час (total_ticks) від самого початку!
        # 2. Псування тепер дивиться ТІЛЬКИ на ГЛОБАЛЬНИЙ час (total_ticks) від самого початку!
        # ДОДАНО ЛОГІКУ ІСТОРІЇ: Знаходимо партії, які зіпсувались, і записуємо їх останнє місце
        # ДОДАНО ЛОГІКУ ІСТОРІЇ ТА ХОЛОДИЛЬНИКІВ: На складах (WH) м'ясо псується в 3 рази повільніше!
        # ДОДАНО СУВОРІ ХОЛОДИЛЬНІ ТАЙМЕРИ:
        # На складах (WH) м'ясо живе довше, але має чітку фіксовану межу (не лежить вічно!)
        # ДОДАНО СУВОРІ ХОЛОДИЛЬНІ ТАЙМЕРИ:
        # СУВОРІ ТАЙМЕРИ (На Складах псується рівно в 3 рази повільніше)
        # СУВОРІ ТАЙМЕРИ (Виправлено % для PostgreSQL та COALESCE для безпеки)
        tick_spoiled_kg = 0
        tick_cogs_spoiled = 0
        cur.execute("""
                    SELECT b.id, f.name, b.ticks_in_stage, b.volume_kg, b.state, b.total_ticks 
                    FROM product_batches b LEFT JOIN facilities f ON b.current_facility_id = f.id
                    WHERE (b.state IN ('CARCASS', 'PROCESSED') AND (
                              (f.category LIKE 'WH_%' AND b.total_ticks > 150) 
                           OR (COALESCE(f.category, '') NOT LIKE 'WH_%' AND b.total_ticks > 50)
                          ))
                       OR (b.state IN ('PACKAGED', 'IN_TRANSIT', 'DELIVERED') AND (
                              (f.category = 'WH_FINISHED' AND b.total_ticks > 450) 
                           OR (COALESCE(f.category, '') != 'WH_FINISHED' AND b.total_ticks > 200)
                          ))
                """)
        for b_id, f_name, b_ticks, b_vol, b_state, b_total_ticks in cur.fetchall():
            b_vol = b_vol or 0
            b_total_ticks = b_total_ticks or 0

            # Динамічна ціна браку залежно від етапу
            base_cost = 50 if b_state == 'CARCASS' else (65 if b_state == 'PROCESSED' else 92)
            tick_cogs_spoiled += b_vol * (base_cost + (b_total_ticks // 5))
            tick_spoiled_kg += b_vol

            f_name = f_name or "Транзит"
            b_ticks = b_ticks or 0
            hist_append = f"[{f_name} : {b_ticks} т.] ➡️ 🚨ЗІПСОВАНО"
            cur.execute(
                "UPDATE product_batches SET state = 'SPOILED', current_facility_id = NULL, history_log = COALESCE(history_log,'') || %s WHERE id = %s",
                (hist_append, b_id))
        cur.execute("""
            SELECT f.id, f.production_capacity_kg_hour, f.max_capacity_kg,
                   COALESCE((SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED')), 0) as live_load
            FROM facilities f WHERE UPPER(f.status) = 'OPERATIONAL'
        """)
        memory_load = {row[0]: {"max": row[1] if row[1] and row[1] > 0 else row[2] or 5000, "current": row[3]} for row
                       in cur.fetchall()}

        stages = [
            (('LINE_PACKAGING', 'LINE_BACKUP', 'WH_FINISHED'), 'TRUCK', 'PACKAGED', 6),
            (('LINE_PROCESSING', 'LINE_BACKUP', 'WH_PROCESSED'), 'LINE_PACKAGING', 'PROCESSED', 10),
            (('LINE_SLAUGHTER', 'LINE_BACKUP', 'WH_CARCASS'), 'LINE_PROCESSING', 'CARCASS', 7)
        ]

        for current_cats, next_cat, valid_state, required_ticks in stages:
            cur.execute("""
                        SELECT b.id, b.volume_kg, b.current_facility_id, b.ticks_in_stage, f.category, f.name
                        FROM product_batches b JOIN facilities f ON b.current_facility_id = f.id
                        WHERE f.category IN %s AND b.state = %s AND (UPPER(f.status) = 'OPERATIONAL' OR f.category LIKE 'WH_%%') ORDER BY b.id ASC
                    """, (current_cats, valid_state))


            for batch_id, volume, fac_id, ticks, fac_category, fac_name in cur.fetchall():
                volume = volume or 0

                # 1. ПЕРЕВІРКА ЧАСУ
                if (ticks or 0) >= required_ticks or fac_category.startswith('WH_'):
                    valid_targets = []
                    is_warehouse_fallback = False

                    # 2. ПОШУК ЦІЛІ
                    if next_cat == 'TRUCK':
                        # РОЗУМНА ЛОГІСТИКА: Перевіряємо, чи є місце в магазинах
                        cur.execute(
                            "SELECT SUM(max_capacity_kg), SUM(current_load_kg) FROM facilities WHERE category = 'STORE' AND UPPER(status) = 'OPERATIONAL'")
                        store_cap, store_load = cur.fetchone()

                        # Якщо магазини заповнені менше ніж на 85%, викликаємо фури
                        if (store_load or 0) / (store_cap or 1) < 0.8:
                            cur.execute(
                                "SELECT id FROM facilities WHERE category = 'TRUCK' AND UPPER(status) = 'OPERATIONAL' AND COALESCE(ticks_in_transit, 0) = 0")
                            all_targets = [r[0] for r in cur.fetchall()]
                            random.shuffle(all_targets)
                            valid_targets = [tid for tid in all_targets if
                                             tid in memory_load and memory_load[tid]["max"] - memory_load[tid][
                                                 "current"] >= volume]
                        else:
                            valid_targets = []  # Магазини повні! Блокуємо фури, товар піде на склад (WH_FINISHED)
                    else:
                        cur.execute(
                            "SELECT id FROM facilities WHERE category = %s AND UPPER(status) = 'OPERATIONAL'",
                            (next_cat,))
                        all_targets = [r[0] for r in cur.fetchall()]
                        valid_targets = [tid for tid in all_targets if
                                         tid in memory_load and memory_load[tid]["max"] - memory_load[tid][
                                             "current"] >= volume]

                        if not valid_targets and next_cat in ('LINE_SLAUGHTER', 'LINE_PROCESSING',
                                                              'LINE_PACKAGING'):
                            cur.execute(
                                "SELECT id FROM facilities WHERE category = 'LINE_BACKUP' AND UPPER(status) = 'OPERATIONAL'")
                            backup_targets = [r[0] for r in cur.fetchall()]
                            valid_targets = [tid for tid in backup_targets if
                                             tid != fac_id and tid in memory_load and memory_load[tid]["max"] -
                                             memory_load[tid]["current"] >= volume]

                    # 3. БУФЕРНИЙ СКЛАД (Скидаємо сюди надлишки, якщо фури не приїхали)
                    if not valid_targets:
                        wh_cat = 'WH_FINISHED' if next_cat == 'TRUCK' else 'WH_PROCESSED' if next_cat == 'LINE_PACKAGING' else 'WH_CARCASS'
                        if fac_category != wh_cat:
                            cur.execute(
                                "SELECT id FROM facilities WHERE category = %s AND UPPER(status) = 'OPERATIONAL'",
                                (wh_cat,))
                            wh_targets = [r[0] for r in cur.fetchall()]
                            valid_targets = [tid for tid in wh_targets if
                                             tid in memory_load and memory_load[tid]["max"] - memory_load[tid][
                                                 "current"] >= volume]
                            if valid_targets:
                                is_warehouse_fallback = True

                    # 4. ФІНАЛЬНЕ ПЕРЕМІЩЕННЯ ТОВАРУ
                    if valid_targets:
                        best_target_id = max(valid_targets, key=lambda tid: memory_load[tid][
                            "current"]) if next_cat == 'TRUCK' else min(valid_targets,
                                                                        key=lambda tid: memory_load[tid]["current"])
                        n_state = valid_state if is_warehouse_fallback else (
                            'PROCESSED' if next_cat == 'LINE_PROCESSING' else 'PACKAGED' if next_cat == 'LINE_PACKAGING' else 'IN_TRANSIT')

                        # ЛОГІКА ІСТОРІЇ: Записуємо звідки партія виїхала і скільки там пробула
                        hist_append = f"[{fac_name} : {ticks or 0} т.] ➡️ "
                        cur.execute(
                            "UPDATE product_batches SET current_facility_id = %s, state = %s, ticks_in_stage = 0, history_log = COALESCE(history_log, '') || %s WHERE id = %s",
                            (best_target_id, n_state, hist_append, batch_id))
                        memory_load[best_target_id]["current"] += volume


        # --- СТАДІЯ 4: АДАПТИВНИЙ СПАВН ---
        cur.execute("SELECT SUM(max_capacity_kg) FROM facilities WHERE category = 'STORE' OR category LIKE 'WH_%'")
        total_system_capacity = cur.fetchone()[0] or 30000
        cur.execute(
            "SELECT COALESCE(SUM(volume_kg), 0) FROM product_batches WHERE state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')")
        total_pipeline_volume = cur.fetchone()[0] or 0

        tick_produced_kg = 0

        # Тримаємо ЗАГАЛЬНУ систему заповненою на 70%.
        # Це означає, що Склади будуть забиті готовим м'ясом, яке чекає на фури!
        max_allowed_pipeline = total_system_capacity * 0.70

        if total_pipeline_volume < max_allowed_pipeline:
            deficit_kg = max_allowed_pipeline - total_pipeline_volume
            batches_needed = int(deficit_kg // 300)
            if batches_needed > 0:
                cur.execute(
                    "SELECT id, production_capacity_kg_hour FROM facilities WHERE category = 'LINE_SLAUGHTER' AND UPPER(status) = 'OPERATIONAL' ORDER BY current_load_kg ASC")
                slaughter_lines = cur.fetchall()
                spawned_this_tick = 0
                for s_id, p_cap_val in slaughter_lines:
                    if spawned_this_tick >= batches_needed: break
                    p_cap_val = p_cap_val or 1000
                    cur.execute(
                        "SELECT COALESCE(SUM(volume_kg), 0) FROM product_batches WHERE current_facility_id = %s AND state NOT IN ('SOLD', 'SPOILED')",
                        (s_id,))
                    line_load = cur.fetchone()[0] or 0
                    while (p_cap_val - line_load >= 300) and (spawned_this_tick < batches_needed):
                        hex_color = f"#{random.randint(220, 255):02x}{random.randint(40, 80):02x}{random.randint(40, 80):02x}"
                        cur.execute("""
                            INSERT INTO product_batches (batch_name, state, volume_kg, color_code, current_facility_id, spoilage_date, ticks_in_stage, total_ticks) 
                            VALUES ('Свіжа тушка', 'CARCASS', 300, %s, %s, CURRENT_TIMESTAMP + INTERVAL '24 hours', 0, 0)
                        """, (hex_color, s_id))
                        line_load += 300
                        spawned_this_tick += 1
                        tick_produced_kg += 300  # ЗАПИСУЄМО ВИРОБНИЦТВО

        # --- СТАДІЯ 5: СИНХРОНІЗАЦІЯ ВАГИ, АНАЛІТИКА ТА ОЧИЩЕННЯ ---
        # --- СТАДІЯ 5: СИНХРОНІЗАЦІЯ ВАГИ, АНАЛІТИКА ТА ОЧИЩЕННЯ ---
        cur.execute("""
            CREATE TABLE IF NOT EXISTS factory_statistics (
                id SERIAL PRIMARY KEY, recorded_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, 
                total_produced_kg INTEGER DEFAULT 0, total_sold_kg INTEGER DEFAULT 0, 
                total_spoiled_kg INTEGER DEFAULT 0, revenue_uah INTEGER DEFAULT 0, 
                losses_uah INTEGER DEFAULT 0, lost_opportunity_uah INTEGER DEFAULT 0,
                cogs_sold_uah INTEGER DEFAULT 0
            )
        """)
        try:
            cur.execute(
                "ALTER TABLE factory_statistics ADD COLUMN IF NOT EXISTS cogs_sold_uah INTEGER DEFAULT 0")
        except:
            pass

        if tick_produced_kg > 0 or tick_sold_kg > 0 or tick_spoiled_kg > 0 or tick_lost_opportunity > 0:
            revenue = tick_sold_kg * 180
            lost_opp_cost = tick_lost_opportunity * 80

            # Записуємо точну динамічну собівартість!
            cur.execute(
                "INSERT INTO factory_statistics (total_produced_kg, total_sold_kg, total_spoiled_kg, revenue_uah, losses_uah, lost_opportunity_uah, cogs_sold_uah) VALUES (%s, %s, %s, %s, %s, %s, %s)",
                (tick_produced_kg, tick_sold_kg, tick_spoiled_kg, revenue, tick_cogs_spoiled, lost_opp_cost,
                 tick_cogs_sold))
        # Стандартне оновлення ваги
        # --- СТАДІЯ 5: СИНХРОНІЗАЦІЯ ВАГИ, АНАЛІТИКА ТА ОЧИЩЕННЯ ---
        # Стандартне оновлення ваги (Тепер точно ігнорує архіви)
        cur.execute("""
                UPDATE facilities f 
                SET current_load_kg = COALESCE((
                    SELECT SUM(volume_kg) FROM product_batches WHERE current_facility_id = f.id AND state NOT IN ('SOLD', 'SPOILED', 'ARCHIVED_SPOILED', 'ARCHIVED_SOLD')
                ), 0)
            """)
        # Видаляємо відпрацьоване
        # Видаляємо ТІЛЬКИ старий архів, щоб не перевантажувати БД.
        # Свіжопродане і свіжозіпсоване залишається доступним для Адмін-панелі!
        # --- ОПТИМІЗАЦІЯ ШВИДКОДІЇ ТА АРХІВАЦІЯ (ЩОБ НЕ ГАЛЬМУВАЛО) ---
        # 1. Створюємо індекси (якщо їх ще немає), щоб пошук партій був миттєвим
        cur.execute("CREATE INDEX IF NOT EXISTS idx_pb_state ON product_batches(state)")
        cur.execute("CREATE INDEX IF NOT EXISTS idx_pb_fac ON product_batches(current_facility_id)")

        # 2. Створюємо таблицю-архів для історії
        cur.execute("CREATE TABLE IF NOT EXISTS archive_product_batches (LIKE product_batches INCLUDING ALL)")

        # 3. Переносимо партії в архів (SOLD/SPOILED лежать на екрані 10 тактів для візуалу, потім зникають)
        # 3. Переносимо партії в архів (із захистом від дублікатів)
        cur.execute("""
                    INSERT INTO archive_product_batches 
                    SELECT * FROM product_batches 
                    WHERE (state IN ('SOLD', 'SPOILED') AND ticks_in_stage > 10)
                       OR state IN ('ARCHIVED_SPOILED', 'ARCHIVED_SOLD')
                    ON CONFLICT (id) DO NOTHING
                """)

        # 4. Видаляємо перенесене з робочої таблиці (вона завжди залишається маленькою та швидкою)
        cur.execute("""
                    DELETE FROM product_batches 
                    WHERE (state IN ('SOLD', 'SPOILED') AND ticks_in_stage > 10)
                       OR state IN ('ARCHIVED_SPOILED', 'ARCHIVED_SOLD')
                """)

        conn.commit()


        cur.close()
        conn.close()
        return {"status": "SUCCESS"}
    except Exception as e:
        traceback.print_exc()
        return JSONResponse(status_code=500, content={"detail": str(e)})


# ====================================================================
# 4. АНАЛІТИЧНИЙ ДАШБОРД
# ====================================================================
@router.get("/analytics/dashboard")
def get_analytics_dashboard():
    try:
        conn = psycopg2.connect(host=DB_HOST, database=DB_NAME, user=DB_USER, password=DB_PASS)
        cur = conn.cursor()

        # 1. Глобальні фінансові та виробничі показники
        cur.execute("""
            SELECT 
                COALESCE(SUM(total_produced_kg), 0), 
                COALESCE(SUM(total_sold_kg), 0), 
                COALESCE(SUM(total_spoiled_kg), 0), 
                COALESCE(SUM(revenue_uah), 0), 
                COALESCE(SUM(losses_uah), 0),
                COALESCE(SUM(lost_opportunity_uah), 0)
            FROM factory_statistics
        """)
        stats = cur.fetchone()

        # 2. Динаміка за останні 20 тактів (ОСЬ ТУТ СТВОРЮЄТЬСЯ timeline_data)
        cur.execute("""
            SELECT recorded_at, revenue_uah, losses_uah, lost_opportunity_uah 
            FROM factory_statistics 
            ORDER BY id DESC LIMIT 20
        """)
        timeline_data = [
            {
                "time": row[0].strftime("%H:%M:%S"),
                "revenue": row[1],
                "losses": row[2],
                "lostOpportunity": row[3]
            } for row in reversed(cur.fetchall())
        ]

        # 3. Поточне навантаження на систему
        cur.execute("SELECT category, COALESCE(SUM(current_load_kg), 0) FROM facilities GROUP BY category")
        loads = {row[0]: row[1] for row in cur.fetchall()}

        # 4. Ефективність ШІ та СТРАХОВКА для БД
        cur.execute("""
            CREATE TABLE IF NOT EXISTS ai_decisions_log (
                id SERIAL PRIMARY KEY, 
                facility_id INTEGER, 
                event_trigger TEXT, 
                action_taken TEXT, 
                estimated_saved_uah NUMERIC DEFAULT 0, 
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        """)

        try:
            cur.execute(
                "ALTER TABLE ai_decisions_log ADD COLUMN IF NOT EXISTS created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP")
        except:
            pass

        cur.execute("SELECT COALESCE(SUM(estimated_saved_uah), 0), COUNT(*) FROM ai_decisions_log")
        ai_stats = cur.fetchone()

        # 5. Логи ШІ
        # 5. Логи ШІ
        cur.execute(
            "SELECT event_trigger, action_taken, estimated_saved_uah, created_at FROM ai_decisions_log ORDER BY id DESC LIMIT 10")
        logs = [
            {
                "eventTrigger": r[0],
                "actionTaken": r[1],
                "estimatedSavedUah": float(r[2]) if r[2] is not None else 0.0,
                "decisionTime": r[3].strftime("%Y-%m-%d %H:%M:%S")
            } for r in cur.fetchall()
        ]

        conn.commit()
        cur.close()
        conn.close()

        # ... (попередній код функції залишається без змін)

        # Формуємо словник з результатами
        result_data = {
            "financials": {
                "total_produced_kg": stats[0] if stats else 0,
                "total_sold_kg": stats[1] if stats else 0,
                "total_spoiled_kg": stats[2] if stats else 0,
                "total_revenue_uah": stats[3] if stats else 0,
                "total_losses_uah": stats[4] if stats else 0,
                "lost_opportunity_uah": stats[5] if stats else 0,
                "net_profit_uah": (stats[3] - stats[4]) if stats else 0
            },
            "timeline": timeline_data,
            "live_loads": loads,
            "ai_performance": {
                "total_saved_uah": float(ai_stats[0]) if ai_stats else 0.0,
                "total_interventions": ai_stats[1] if ai_stats else 0
            },
            "logs": logs
        }

        # ПОВЕРТАЄМО ДАНІ З ДОЗВОЛОМ CORS (Щоб Flutter міг їх прочитати)
        return JSONResponse(content=result_data, headers={"Access-Control-Allow-Origin": "*"})

    except Exception as e:
        import traceback
        traceback.print_exc()
        return JSONResponse(status_code=500, content={"detail": str(e)}, headers={"Access-Control-Allow-Origin": "*"})