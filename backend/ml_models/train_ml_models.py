# gogreen/backend/ml_models/train_ml_models.py
"""
Complete ML Model Training System - FIXED VERSION
Handles null values in database properly
"""

import sys
from datetime import datetime, timedelta
from app.database import SessionLocal
from app import crud
from ml_models.forecasting import EmissionForecaster
from ml_models.anomaly_detection import AnomalyDetector
import logging

# Setup logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)


def check_data_availability(device_id: str, days: int = 30):
    """
    Check if sufficient data exists for training
    
    Args:
        device_id: Device to check
        days: Days of historical data needed
        
    Returns:
        tuple: (has_data, num_readings, date_range)
    """
    logger.info("=" * 70)
    logger.info("CHECKING DATA AVAILABILITY")
    logger.info("=" * 70)
    
    db = SessionLocal()
    try:
        end_date = datetime.utcnow()
        start_date = end_date - timedelta(days=days)
        
        readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)
        
        if not readings:
            logger.error(f"❌ No data found for device {device_id}")
            return False, 0, None
        
        logger.info(f"✅ Found {len(readings)} readings for {device_id}")
        logger.info(f"📅 Date range: {readings[0].timestamp} to {readings[-1].timestamp}")
        
        # Check data quality
        power_values = [r.power for r in readings if r.power is not None]
        current_values = [r.current for r in readings if r.current is not None]
        temp_values = [r.temperature for r in readings if r.temperature is not None]
        humidity_values = [r.humidity for r in readings if r.humidity is not None]
        
        logger.info(f"📊 Data Quality:")
        logger.info(f"   - Power readings: {len(power_values)}/{len(readings)} ({len(power_values)/len(readings)*100:.1f}%)")
        logger.info(f"   - Current readings: {len(current_values)}/{len(readings)} ({len(current_values)/len(readings)*100:.1f}%)")
        logger.info(f"   - Temperature readings: {len(temp_values)}/{len(readings)} ({len(temp_values)/len(readings)*100:.1f}%)")
        logger.info(f"   - Humidity readings: {len(humidity_values)}/{len(readings)} ({len(humidity_values)/len(readings)*100:.1f}%)")
        
        if len(readings) < 100:
            logger.warning(f"⚠️  Only {len(readings)} readings. Need at least 100 for training.")
            logger.warning(f"   Consider collecting more data or use test data generator.")
            return False, len(readings), (readings[0].timestamp, readings[-1].timestamp)
        
        return True, len(readings), (readings[0].timestamp, readings[-1].timestamp)
        
    finally:
        db.close()


def train_forecasting_model(device_id: str, days: int = 30):
    """
    Train emission forecasting model
    
    Args:
        device_id: Device to train model for
        days: Number of days of historical data to use
    """
    logger.info("")
    logger.info("=" * 70)
    logger.info("TRAINING FORECASTING MODEL")
    logger.info("=" * 70)
    logger.info(f"Device: {device_id}")
    logger.info(f"Training window: {days} days")
    
    # Get data from PostgreSQL
    db = SessionLocal()
    try:
        end_date = datetime.utcnow()
        start_date = end_date - timedelta(days=days)
        
        logger.info(f"Fetching data from database...")
        readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)
        
        if len(readings) < 100:
            logger.error(f"❌ Insufficient data: {len(readings)} readings. Need at least 100.")
            logger.error(f"   Run: python generate_test_data.py")
            return None
        
        logger.info(f"✅ Retrieved {len(readings)} readings")
        
        # Extract features - handle null values properly
        timestamps = [r.timestamp for r in readings]
        power_values = [r.power for r in readings]
        
        # Only include non-null temperature and humidity values
        # AND ensure they match the length of timestamps
        temperature_values = []
        humidity_values = []
        
        for reading in readings:
            # Use actual values or None (will be filled with default in model)
            temp = reading.temperature if reading.temperature is not None else None
            hum = reading.humidity if reading.humidity is not None else None
            temperature_values.append(temp)
            humidity_values.append(hum)
        
        # Check if we have enough non-null values to use these features
        temp_non_null = [t for t in temperature_values if t is not None]
        hum_non_null = [h for h in humidity_values if h is not None]
        
        use_temperature = len(temp_non_null) / len(readings) > 0.8  # 80% threshold
        use_humidity = len(hum_non_null) / len(readings) > 0.8
        
        logger.info(f"📊 Feature extraction:")
        logger.info(f"   - Timestamps: {len(timestamps)}")
        logger.info(f"   - Power values: {len(power_values)}")
        logger.info(f"   - Temperature values: {len(temp_non_null)}/{len(readings)} ({len(temp_non_null)/len(readings)*100:.1f}%)")
        logger.info(f"   - Humidity values: {len(hum_non_null)}/{len(readings)} ({len(hum_non_null)/len(readings)*100:.1f}%)")
        logger.info(f"   - Using temperature: {'YES' if use_temperature else 'NO'}")
        logger.info(f"   - Using humidity: {'YES' if use_humidity else 'NO'}")
        
        # Initialize and train model
        logger.info(f"🤖 Initializing forecasting model...")
        forecaster = EmissionForecaster()
        
        logger.info(f"🎯 Training in progress...")
        metrics = forecaster.train(
            timestamps=timestamps,
            power_values=power_values,
            temperature_values=temperature_values if use_temperature else None,
            humidity_values=humidity_values if use_humidity else None
        )
        
        # Save model
        logger.info(f"💾 Saving model...")
        forecaster.save_model()
        
        logger.info("")
        logger.info("✅ FORECASTING MODEL TRAINING COMPLETED!")
        logger.info("=" * 70)
        logger.info("📊 Training Metrics:")
        logger.info(f"   - Training samples: {metrics['training_samples']}")
        logger.info(f"   - Features used: {metrics['feature_count']}")
        logger.info(f"   - Feature names: {', '.join(metrics['feature_names'])}")
        logger.info("")
        logger.info("   Train Set:")
        logger.info(f"   - MAE: {metrics['train_metrics']['mae']:.2f} W")
        logger.info(f"   - RMSE: {metrics['train_metrics']['rmse']:.2f} W")
        logger.info(f"   - R² Score: {metrics['train_metrics']['r2']:.4f}")
        logger.info("")
        logger.info("   Test Set:")
        logger.info(f"   - MAE: {metrics['test_metrics']['mae']:.2f} W")
        logger.info(f"   - RMSE: {metrics['test_metrics']['rmse']:.2f} W")
        logger.info(f"   - R² Score: {metrics['test_metrics']['r2']:.4f}")
        logger.info("")
        
        # Interpret R² score
        r2 = metrics['test_metrics']['r2']
        if r2 > 0.9:
            logger.info("   ⭐ Excellent prediction accuracy!")
        elif r2 > 0.7:
            logger.info("   ✅ Good prediction accuracy")
        elif r2 > 0.5:
            logger.info("   ⚠️  Moderate accuracy - consider more training data")
        else:
            logger.info("   ❌ Poor accuracy - need more quality data")
        
        logger.info("=" * 70)
        
        return metrics
        
    finally:
        db.close()


def train_anomaly_model(device_id: str, days: int = 30, contamination: float = 0.05):
    """
    Train anomaly detection model
    
    Args:
        device_id: Device to train model for
        days: Number of days of historical data to use
        contamination: Expected percentage of anomalies (0.05 = 5%)
    """
    logger.info("")
    logger.info("=" * 70)
    logger.info("TRAINING ANOMALY DETECTION MODEL")
    logger.info("=" * 70)
    logger.info(f"Device: {device_id}")
    logger.info(f"Training window: {days} days")
    logger.info(f"Expected anomaly rate: {contamination*100}%")
    
    # Get data from PostgreSQL
    db = SessionLocal()
    try:
        end_date = datetime.utcnow()
        start_date = end_date - timedelta(days=days)
        
        logger.info(f"Fetching data from database...")
        readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)
        
        if len(readings) < 100:
            logger.error(f"❌ Insufficient data: {len(readings)} readings. Need at least 100.")
            logger.error(f"   Run: python generate_test_data.py")
            return None
        
        logger.info(f"✅ Retrieved {len(readings)} readings")
        
        # Extract features
        power_values = [r.power for r in readings]
        current_values = [r.current for r in readings]
        temperature_values = [r.temperature for r in readings if r.temperature is not None]
        flow_rate_values = [r.flow_rate for r in readings if r.flow_rate is not None]
        
        logger.info(f"📊 Feature extraction:")
        logger.info(f"   - Power values: {len(power_values)}")
        logger.info(f"   - Current values: {len(current_values)}")
        logger.info(f"   - Temperature values: {len(temperature_values)}")
        logger.info(f"   - Flow rate values: {len(flow_rate_values)}")
        
        # Initialize and train model
        logger.info(f"🤖 Initializing anomaly detection model...")
        detector = AnomalyDetector(contamination=contamination)
        
        logger.info(f"🎯 Training in progress...")
        metrics = detector.train(
            power_values=power_values,
            current_values=current_values,
            temperature_values=temperature_values if temperature_values else None,
            flow_rate_values=flow_rate_values if flow_rate_values else None
        )
        
        # Save model
        logger.info(f"💾 Saving model...")
        detector.save_model()
        
        logger.info("")
        logger.info("✅ ANOMALY DETECTION MODEL TRAINING COMPLETED!")
        logger.info("=" * 70)
        logger.info("📊 Training Metrics:")
        logger.info(f"   - Training samples: {metrics['training_samples']}")
        logger.info(f"   - Features used: {metrics['features']}")
        logger.info(f"   - Anomalies detected: {metrics['anomalies_detected']}")
        logger.info(f"   - Anomaly rate: {metrics['anomaly_rate']}%")
        logger.info("")
        logger.info("   Severity Thresholds:")
        logger.info(f"   - Low: {metrics['thresholds']['low']:.4f}")
        logger.info(f"   - Medium: {metrics['thresholds']['medium']:.4f}")
        logger.info(f"   - High: {metrics['thresholds']['high']:.4f}")
        logger.info("=" * 70)
        
        return metrics
        
    finally:
        db.close()


def test_forecasting(device_id: str, hours: int = 24):
    """
    Test the trained forecasting model
    FIXED: Now extracts and uses temperature and humidity from database
    
    Args:
        device_id: Device to test
        hours: Number of hours to predict
    """
    logger.info("")
    logger.info("=" * 70)
    logger.info("TESTING FORECASTING MODEL")
    logger.info("=" * 70)
    
    try:
        # Load model
        forecaster = EmissionForecaster()
        forecaster.load_model()
        logger.info("✅ Model loaded successfully")
        logger.info(f"📋 Model features: {forecaster.feature_names}")
        
        # Get recent data for context
        db = SessionLocal()
        try:
            readings = crud.get_latest_readings(db, device_id, limit=100)
            
            if len(readings) < 10:
                logger.error("❌ Not enough recent data for prediction")
                return
            
            # Extract recent power values
            recent_power = [r.power for r in reversed(readings)]
            
            # FIXED: Extract temperature and humidity
            recent_temps = [r.temperature for r in reversed(readings) if r.temperature is not None]
            recent_humidity = [r.humidity for r in reversed(readings) if r.humidity is not None]
            
            # Calculate averages for prediction
            avg_temp = sum(recent_temps[-10:]) / len(recent_temps[-10:]) if recent_temps else None
            avg_humidity = sum(recent_humidity[-10:]) / len(recent_humidity[-10:]) if recent_humidity else None
            
            logger.info(f"📊 Using {len(recent_power)} recent readings for context")
            logger.info(f"   Recent average power: {sum(recent_power[-10:])/10:.2f} W")
            if avg_temp:
                logger.info(f"   Average temperature: {avg_temp:.1f}°C")
            if avg_humidity:
                logger.info(f"   Average humidity: {avg_humidity:.1f}%")
            
            # Make predictions
            start_time = datetime.utcnow()
            logger.info(f"🔮 Predicting next {hours} hours starting from {start_time}")
            
            # FIXED: Pass temperature and humidity
            predictions = forecaster.predict_next_hours(
                start_time=start_time,
                hours=hours,
                recent_power_values=recent_power,
                temperature=avg_temp,
                humidity=avg_humidity
            )
            
            logger.info("")
            logger.info("📈 PREDICTIONS:")
            logger.info("-" * 70)
            logger.info(f"{'Hour':<6} {'Time':<20} {'Power (W)':<12} {'Energy (kWh)':<15} {'Carbon (kg)':<12}")
            logger.info("-" * 70)
            
            total_energy = 0
            total_carbon = 0
            
            for i, pred in enumerate(predictions[:10]):  # Show first 10
                logger.info(
                    f"{i+1:<6} "
                    f"{pred['timestamp'].strftime('%Y-%m-%d %H:%M'):<20} "
                    f"{pred['predicted_power']:<12.2f} "
                    f"{pred['predicted_energy_kwh']:<15.4f} "
                    f"{pred['predicted_carbon_kg']:<12.4f}"
                )
                total_energy += pred['predicted_energy_kwh']
                total_carbon += pred['predicted_carbon_kg']
            
            if hours > 10:
                logger.info(f"... and {hours-10} more hours")
                for pred in predictions[10:]:
                    total_energy += pred['predicted_energy_kwh']
                    total_carbon += pred['predicted_carbon_kg']
            
            logger.info("-" * 70)
            logger.info(f"📊 Total predicted for next {hours} hours:")
            logger.info(f"   - Energy: {total_energy:.4f} kWh")
            logger.info(f"   - Carbon: {total_carbon:.4f} kg CO₂")
            logger.info(f"   - Cost: PKR {total_energy * 25:.2f} (@ PKR 25/kWh)")
            logger.info("=" * 70)
            
        finally:
            db.close()
            
    except FileNotFoundError:
        logger.error("❌ Model not found. Train the model first:")
        logger.error("   python train_ml_models.py")
    except Exception as e:
        logger.error(f"❌ Error during testing: {e}")
        import traceback
        traceback.print_exc()


def test_anomaly_detection(device_id: str, hours: int = 24):
    """
    Test anomaly detection on recent data
    
    Args:
        device_id: Device to test
        hours: Hours of recent data to scan
    """
    logger.info("")
    logger.info("=" * 70)
    logger.info("TESTING ANOMALY DETECTION")
    logger.info("=" * 70)
    
    try:
        # Load model
        detector = AnomalyDetector()
        detector.load_model()
        logger.info("✅ Model loaded successfully")
        
        # Get recent data
        db = SessionLocal()
        try:
            end_date = datetime.utcnow()
            start_date = end_date - timedelta(hours=hours)
            
            readings = crud.get_readings_by_date_range(db, device_id, start_date, end_date)
            
            if not readings:
                logger.error("❌ No recent data found")
                return
            
            logger.info(f"📊 Scanning {len(readings)} readings from last {hours} hours")
            
            # Extract features
            power_values = [r.power for r in readings]
            current_values = [r.current for r in readings]
            temperature_values = [r.temperature for r in readings if r.temperature]
            flow_rate_values = [r.flow_rate for r in readings if r.flow_rate]
            
            # Detect anomalies
            logger.info(f"🔍 Running anomaly detection...")
            results = detector.detect_batch(
                power_values=power_values,
                current_values=current_values,
                temperature_values=temperature_values if temperature_values else None,
                flow_rate_values=flow_rate_values if flow_rate_values else None
            )
            
            # Count by severity
            anomalies = [r for r in results if r['is_anomaly']]
            severity_counts = {
                'low': sum(1 for r in results if r['severity'] == 1),
                'medium': sum(1 for r in results if r['severity'] == 2),
                'high': sum(1 for r in results if r['severity'] == 3),
                'critical': sum(1 for r in results if r['severity'] == 4),
            }
            
            logger.info("")
            logger.info("🚨 ANOMALY DETECTION RESULTS:")
            logger.info("-" * 70)
            logger.info(f"Total readings scanned: {len(readings)}")
            logger.info(f"Anomalies found: {len(anomalies)}")
            logger.info(f"Anomaly rate: {len(anomalies)/len(readings)*100:.2f}%")
            logger.info("")
            logger.info("Severity breakdown:")
            logger.info(f"  🟢 Low: {severity_counts['low']}")
            logger.info(f"  🟡 Medium: {severity_counts['medium']}")
            logger.info(f"  🟠 High: {severity_counts['high']}")
            logger.info(f"  🔴 Critical: {severity_counts['critical']}")
            
            # Show top anomalies
            if anomalies:
                logger.info("")
                logger.info("🔝 Top Anomalies:")
                logger.info("-" * 70)
                
                # Sort by severity
                top_anomalies = sorted(
                    [(i, r) for i, r in enumerate(results) if r['is_anomaly']], 
                    key=lambda x: x[1]['severity'], 
                    reverse=True
                )[:5]
                
                for idx, result in top_anomalies:
                    reading = readings[idx]
                    logger.info(
                        f"  {reading.timestamp.strftime('%Y-%m-%d %H:%M:%S')} - "
                        f"Severity: {result['severity_label'].upper()} - "
                        f"Power: {reading.power:.2f}W - "
                        f"Score: {result['anomaly_score']:.4f}"
                    )
            
            logger.info("=" * 70)
            
        finally:
            db.close()
            
    except FileNotFoundError:
        logger.error("❌ Model not found. Train the model first:")
        logger.error("   python train_ml_models.py")


def main():
    """Main training script"""
    
    # Configuration
    DEVICE_ID = "ESP32_001"  # Change this to your device ID
    TRAINING_DAYS = 30       # Use last 30 days of data
    CONTAMINATION = 0.05     # Expect 5% anomalies
    
    logger.info("")
    logger.info("🌿 GoGreen ML Model Training System")
    logger.info("=" * 70)
    
    # Step 1: Check data availability
    has_data, num_readings, date_range = check_data_availability(DEVICE_ID, TRAINING_DAYS)
    
    if not has_data:
        logger.error("")
        logger.error("❌ CANNOT PROCEED - Insufficient data!")
        logger.error("=" * 70)
        logger.error("📝 To generate test data, run:")
        logger.error("   python generate_test_data.py")
        logger.error("=" * 70)
        sys.exit(1)
    
    # Step 2: Train forecasting model
    forecasting_metrics = train_forecasting_model(DEVICE_ID, TRAINING_DAYS)
    
    if forecasting_metrics is None:
        logger.error("❌ Forecasting model training failed")
        sys.exit(1)
    
    # Step 3: Train anomaly detection model
    anomaly_metrics = train_anomaly_model(DEVICE_ID, TRAINING_DAYS, CONTAMINATION)
    
    if anomaly_metrics is None:
        logger.error("❌ Anomaly detection model training failed")
        sys.exit(1)
    
    # Step 4: Test both models
    logger.info("")
    logger.info("🧪 TESTING TRAINED MODELS")
    logger.info("=" * 70)
    
    test_forecasting(DEVICE_ID, hours=24)
    test_anomaly_detection(DEVICE_ID, hours=24)
    
    # Final summary
    logger.info("")
    logger.info("=" * 70)
    logger.info("✅ ALL TRAINING AND TESTING COMPLETED!")
    logger.info("=" * 70)
    logger.info("")
    logger.info("📁 Model files saved to:")
    logger.info("   - ml_models/saved/forecasting_model.pkl")
    logger.info("   - ml_models/saved/anomaly_model.pkl")
    logger.info("")
    logger.info("🚀 Your backend will now use these models automatically!")
    logger.info("")
    logger.info("📱 Test in mobile app:")
    logger.info("   1. Open Predictions screen → See 24-hour forecast")
    logger.info("   2. Open Alerts screen → See detected anomalies")
    logger.info("")
    logger.info("🔧 To retrain with new data:")
    logger.info("   python train_ml_models.py")
    logger.info("=" * 70)


if __name__ == "__main__":
    main()