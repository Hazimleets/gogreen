# gogreen/backend/app/database.py

"""
Database Configuration and Session Management
Handles PostgreSQL connection using SQLAlchemy
"""

from sqlalchemy import create_engine
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker
from app.config import settings

# Create database engine
# echo=True shows SQL queries in console (useful for debugging)
engine = create_engine(
    settings.DATABASE_URL,
    echo=False,  # Set to True for debugging
    pool_pre_ping=True,  # Test connection before using
    pool_size=10,  # Number of connections to maintain
    max_overflow=20  # Max additional connections
)

# Create session factory
# Sessions are used to interact with database
SessionLocal = sessionmaker(
    autocommit=False,
    autoflush=False,
    bind=engine
)

# Base class for all models
Base = declarative_base()

# Dependency for FastAPI routes
def get_db():
    """
    Creates database session for each request
    Automatically closes after request completes
    """
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()