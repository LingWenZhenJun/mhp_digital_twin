from pydantic import BaseModel

class BreakdownRequest(BaseModel):
    facility_id: int
    facility_type: str

class OptimizationResponse(BaseModel):
    status: str
    action_taken: str
    saved_uah: float
    recommendation: str