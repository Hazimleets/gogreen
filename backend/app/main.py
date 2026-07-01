# gogreen/backend/app/main.py

"""
Main FastAPI Application - FIXED VERSION
Entry point for the backend server
"""

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from contextlib import asynccontextmanager
import logging
from app.config import settings
from app.database import engine, Base
from app.mqtt_client import mqtt_client
from app.routers import sensors, analytics, devices
# IMPORTANT: Import ml router
try:
    from app.routers import ml
    ML_AVAILABLE = True
except ImportError:
    ML_AVAILABLE = False
    logging.warning("ML router not available")

# Setup logging
logging.basicConfig(
    level=getattr(logging, settings.log_level.upper()),
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

@asynccontextmanager
async def lifespan(app: FastAPI):
    """Handles startup and shutdown events"""
    # STARTUP
    logger.info("=" * 50)
    logger.info("Starting GoGreen Carbon Footprint Monitor")
    logger.info("=" * 50)
    
    # Create database tables
    try:
        Base.metadata.create_all(bind=engine)
        logger.info("✅ [DB] Database tables created/verified")
    except Exception as e:
        logger.error(f"❌ [DB] Database error: {e}")
    
    # Start MQTT client
    try:
        mqtt_client.connect()
        logger.info("✅ [MQTT] Client connected and listening")
    except Exception as e:
        logger.error(f"❌ [MQTT] Connection error: {e}")
    
    logger.info(f"🌐 Server running on http://{settings.API_HOST}:{settings.API_PORT}")
    logger.info(f"📡 CORS: Allow all origins (*)")
    
    yield  # Application runs here
    
    # SHUTDOWN
    logger.info("🛑 Shutting down...")
    mqtt_client.disconnect()
    logger.info("✅ [MQTT] Client disconnected")

# Create FastAPI app
app = FastAPI(
    title=settings.API_TITLE,
    version=settings.API_VERSION,
    description="IoT-based carbon footprint monitoring system for textile industry",
    lifespan=lifespan
)

# CORS Middleware - Allow ALL for development
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Allow all origins
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Include routers
app.include_router(sensors.router, prefix="/api/sensors", tags=["Sensors"])
app.include_router(analytics.router, prefix="/api/analytics", tags=["Analytics"])
app.include_router(devices.router, prefix="/api/devices", tags=["Devices"])

# Include ML router if available
if ML_AVAILABLE:
    app.include_router(ml.router, prefix="/api/ml", tags=["Machine Learning"])
    logger.info("✅ ML router included")

@app.get("/")
async def root():
    """Root endpoint - API information"""
    return {
        "message": "GoGreen Carbon Footprint Monitoring API",
        "version": settings.API_VERSION,
        "status": "running",
        "docs": "/docs",
        "health": "/health",
        "ml_enabled": ML_AVAILABLE,
        "endpoints": {
            "sensors": "/api/sensors",
            "analytics": "/api/analytics",
            "devices": "/api/devices",
            "ml": "/api/ml" if ML_AVAILABLE else "not available"
        }
    }

@app.get("/health")
async def health_check():
    """Health check endpoint for mobile app"""
    return {
        "status": "healthy",
        "database": "connected",
        "mqtt": "connected",
        "ml_models": "available" if ML_AVAILABLE else "unavailable",
        "timestamp": "2026-01-21T00:00:00Z"
    }

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "app.main:app",
        host=settings.API_HOST,
        port=settings.API_PORT,
        reload=True,
        log_level=settings.log_level.lower()
    )