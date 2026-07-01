# gogreen/backend/app/routers/devices.py

"""
Device Management API Routes
"""

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List
from app import crud, schemas
from app.database import get_db

router = APIRouter()

@router.post("/register", response_model=schemas.DeviceResponse)
def register_device(
    device: schemas.DeviceCreate,
    db: Session = Depends(get_db)
):
    """
    Register a new device
    """
    # Check if device already exists
    existing = crud.get_device_by_id(db, device.device_id)
    if existing:
        raise HTTPException(status_code=400, detail="Device already registered")
    
    return crud.create_device(db, device)

@router.get("/", response_model=List[schemas.DeviceResponse])
def get_all_devices(db: Session = Depends(get_db)):
    """
    Get all registered devices
    """
    return crud.get_all_devices(db)

@router.get("/{device_id}", response_model=schemas.DeviceResponse)
def get_device(device_id: str, db: Session = Depends(get_db)):
    """
    Get device by ID
    """
    device = crud.get_device_by_id(db, device_id)
    if not device:
        raise HTTPException(status_code=404, detail="Device not found")
    return device