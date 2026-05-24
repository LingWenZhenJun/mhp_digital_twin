from fastapi import FastAPI
from app.routers import optimization
from app.routers import analytics

app = FastAPI(title="MHP Digital Twin Brain")

# Підключаємо наші розділені файли
app.include_router(optimization.router)
app.include_router(analytics.router)
@app.get("/")
def health_check():
    return {"status": "Brain is online and structured!"}