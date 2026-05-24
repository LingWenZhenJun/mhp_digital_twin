from fastapi import APIRouter
from fastapi.responses import JSONResponse, StreamingResponse
import psycopg2
import os
import pandas as pd
from io import BytesIO
from openpyxl.chart import LineChart, Reference  # ДОДАНО ДЛЯ ГРАФІКІВ В EXCEL

DB_HOST = os.getenv("DB_HOST", "postgres")
DB_NAME = os.getenv("DB_NAME", "twin_db")
DB_USER = os.getenv("DB_USER", "admin")
DB_PASS = os.getenv("DB_PASS", "password")

router = APIRouter(prefix="/analytics", tags=["Analytics"])


@router.get("/dashboard")
def get_analytics_dashboard(start_time: str = None, end_time: str = None):
    try:
        conn = psycopg2.connect(host=DB_HOST, database=DB_NAME, user=DB_USER, password=DB_PASS)
        cur = conn.cursor()

        cur.execute("""
            CREATE TABLE IF NOT EXISTS factory_statistics (
                id SERIAL PRIMARY KEY, recorded_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, 
                total_produced_kg INTEGER DEFAULT 0, total_sold_kg INTEGER DEFAULT 0, 
                total_spoiled_kg INTEGER DEFAULT 0, revenue_uah INTEGER DEFAULT 0, 
                losses_uah INTEGER DEFAULT 0, lost_opportunity_uah INTEGER DEFAULT 0, cogs_sold_uah INTEGER DEFAULT 0
            )
        """)
        try:
            cur.execute("ALTER TABLE factory_statistics ADD COLUMN IF NOT EXISTS cogs_sold_uah INTEGER DEFAULT 0")
            conn.commit()
        except:
            conn.rollback()

        date_filter = ""
        params = []
        if start_time and end_time:
            date_filter = " WHERE recorded_at >= %s AND recorded_at <= %s"
            params = [start_time, end_time]

        cur.execute(f"""
            SELECT 
                COALESCE(SUM(total_produced_kg), 0), COALESCE(SUM(total_sold_kg), 0), 
                COALESCE(SUM(total_spoiled_kg), 0), COALESCE(SUM(lost_opportunity_uah), 0),
                COALESCE(SUM(revenue_uah), 0), COALESCE(SUM(cogs_sold_uah), 0), COALESCE(SUM(losses_uah), 0)
            FROM factory_statistics {date_filter}
        """, params)
        stats = cur.fetchone()
        prod_kg, sold_kg, spoiled_kg, lost_opp, revenue, cogs_sold, losses = stats if stats else (0, 0, 0, 0, 0, 0, 0)

        net_profit = revenue - cogs_sold - losses

        cur.execute(
            f"SELECT recorded_at, revenue_uah, losses_uah, lost_opportunity_uah FROM factory_statistics {date_filter} ORDER BY id DESC LIMIT 20",
            params)
        timeline_data = [
            {"time": row[0].strftime("%H:%M:%S"), "revenue": row[1], "losses": row[2], "lostOpportunity": row[3]} for
            row in reversed(cur.fetchall())]

        cur.execute("SELECT status, COUNT(*) FROM facilities GROUP BY status")
        facility_status = {row[0]: row[1] for row in cur.fetchall()}

        cur.execute("SELECT event_trigger, action_taken, created_at FROM ai_decisions_log ORDER BY id DESC LIMIT 10")
        logs = [{"eventTrigger": r[0], "actionTaken": r[1], "decisionTime": r[2].strftime("%Y-%m-%d %H:%M:%S")} for r in
                cur.fetchall()]

        conn.close()

        return JSONResponse(content={
            "financials": {"total_revenue_uah": revenue, "cogs_sold_uah": cogs_sold, "total_losses_uah": losses,
                           "lost_opportunity_uah": lost_opp, "net_profit_uah": net_profit},
            "timeline": timeline_data, "facility_status": facility_status, "logs": logs
        }, headers={"Access-Control-Allow-Origin": "*"})

    except Exception as e:
        return JSONResponse(status_code=500, content={"detail": str(e)}, headers={"Access-Control-Allow-Origin": "*"})


@router.get("/export")
def export_excel(start_time: str = None, end_time: str = None):
    try:
        conn = psycopg2.connect(host=DB_HOST, database=DB_NAME, user=DB_USER, password=DB_PASS)

        date_filter_stats = ""
        params = []
        if start_time and end_time:
            date_filter_stats = " WHERE recorded_at >= %s AND recorded_at <= %s"
            params = [start_time, end_time]

        # 1. Дані для звітів (Зверніть увагу: ми читаємо і робочі, і АРХІВНІ партії)
        query_batches = """
            SELECT b.id, b.batch_name, b.state, b.volume_kg, b.total_ticks, b.history_log, f.name as current_location 
            FROM (SELECT * FROM product_batches UNION ALL SELECT * FROM archive_product_batches) b 
            LEFT JOIN facilities f ON b.current_facility_id = f.id
        """
        df_batches = pd.read_sql(query_batches, conn)

        query_fac = "SELECT id, name, category, status, current_load_kg, max_capacity_kg, production_capacity_kg_hour FROM facilities ORDER BY category, id"
        df_fac = pd.read_sql(query_fac, conn)

        query_fin = f"SELECT recorded_at as Час_Запису, total_produced_kg as Вироблено_кг, total_sold_kg as Продано_кг, total_spoiled_kg as Зіпсовано_кг, revenue_uah as Виручка, cogs_sold_uah as Собівартість, losses_uah as Збитки_Брак, lost_opportunity_uah as Втрачена_Націнка FROM factory_statistics {date_filter_stats} ORDER BY id ASC"
        df_fin = pd.read_sql(query_fin, conn, params=params)

        conn.close()

        output = BytesIO()
        with pd.ExcelWriter(output, engine='openpyxl') as writer:
            df_fin.to_excel(writer, sheet_name='Фінансовий Звіт', index=False)
            df_batches.to_excel(writer, sheet_name='Стан Партій', index=False)
            df_fac.to_excel(writer, sheet_name='Стан Інфраструктури', index=False)

            # --- БУДУЄМО ГРАФІК В EXCEL ---
            workbook = writer.book
            worksheet = writer.sheets['Фінансовий Звіт']

            chart = LineChart()
            chart.title = "Фінансова Динаміка Підприємства"
            chart.style = 13  # Візуальний стиль Excel
            chart.y_axis.title = "Сума (грн)"
            chart.x_axis.title = "Запис (Час)"
            chart.width = 24
            chart.height = 12

            max_row = len(df_fin) + 1
            if max_row > 1:
                # 5-Виручка, 7-Збитки, 8-Втрачена Націнка (колонки починаються з 1 в Excel)
                ref_rev = Reference(worksheet, min_col=5, min_row=1, max_row=max_row)
                ref_loss = Reference(worksheet, min_col=7, min_row=1, max_row=max_row)
                ref_opp = Reference(worksheet, min_col=8, min_row=1, max_row=max_row)

                chart.add_data(ref_rev, titles_from_data=True)
                chart.add_data(ref_loss, titles_from_data=True)
                chart.add_data(ref_opp, titles_from_data=True)

                # Розміщуємо графік праворуч від таблиці фінансів
                worksheet.add_chart(chart, "J2")

        output.seek(0)
        return StreamingResponse(
            output,
            media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            headers={"Content-Disposition": "attachment; filename=digital_twin_detailed_report.xlsx",
                     "Access-Control-Allow-Origin": "*"}
        )
    except Exception as e:
        return JSONResponse(status_code=500, content={"detail": str(e)})