# gogreen/backend/ml_models/forecasting.py
"""
Emission Forecasting using Time Series Models - FULLY FIXED VERSION
Handles null values properly and matches training features
"""

import numpy as np
import pandas as pd
from sklearn.linear_model import LinearRegression
from sklearn.preprocessing import StandardScaler
from sklearn.metrics import mean_absolute_error, mean_squared_error, r2_score
import joblib
import logging
from datetime import datetime, timedelta
from typing import List, Tuple, Dict, Optional
import os

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


class EmissionForecaster:
    """
    Forecasts future energy consumption and carbon emissions
    Uses Linear Regression (simple, suitable for FYP)
    Can be upgraded to LSTM for better accuracy
    """
    
    def __init__(self, model_path: str = "ml_models/saved/forecasting_model.pkl"):
        self.model = None
        self.scaler = StandardScaler()
        self.model_path = model_path
        self.is_trained = False
        self.feature_names = []  # Track which features were used
        self.n_features = 0
        
    def prepare_data(
        self,
        timestamps: List[datetime],
        power_values: List[float],
        temperature_values: Optional[List[float]] = None,
        humidity_values: Optional[List[float]] = None
    ) -> Tuple[np.ndarray, np.ndarray]:
        """
        Prepare time series data for training
        
        Features:
        - Hour of day (0-23)
        - Day of week (0-6)
        - Day of month (1-31)
        - Month (1-12)
        - Previous power consumption (lag features)
        - Rolling average
        - Temperature (if available)
        - Humidity (if available)
        
        Args:
            timestamps: List of datetime objects
            power_values: List of power consumption values (Watts)
            temperature_values: Optional temperature data
            humidity_values: Optional humidity data
            
        Returns:
            X: Feature matrix
            y: Target values (power consumption)
        """
        df = pd.DataFrame({
            'timestamp': timestamps,
            'power': power_values,
        })
        
        # Add temperature and humidity if available
        has_temperature = temperature_values and len(temperature_values) == len(timestamps)
        has_humidity = humidity_values and len(humidity_values) == len(timestamps)
        
        if has_temperature:
            df['temperature'] = temperature_values
        if has_humidity:
            df['humidity'] = humidity_values
        
        # Sort by timestamp
        df = df.sort_values('timestamp')
        
        # Extract time-based features
        df['hour'] = df['timestamp'].dt.hour
        df['day_of_week'] = df['timestamp'].dt.dayofweek
        df['day_of_month'] = df['timestamp'].dt.day
        df['month'] = df['timestamp'].dt.month
        
        # Create lag features (previous values)
        df['power_lag_1'] = df['power'].shift(1)
        df['power_lag_2'] = df['power'].shift(2)
        df['power_lag_3'] = df['power'].shift(3)
        
        # Rolling average (smoothed trend)
        df['power_rolling_mean'] = df['power'].rolling(window=6).mean()
        
        # Drop rows with NaN (from shifting and rolling)
        df = df.dropna()
        
        # Select features based on what's available
        feature_columns = [
            'hour', 'day_of_week', 'day_of_month', 'month',
            'power_lag_1', 'power_lag_2', 'power_lag_3',
            'power_rolling_mean'
        ]
        
        if has_temperature:
            feature_columns.append('temperature')
        if has_humidity:
            feature_columns.append('humidity')
        
        # Store feature info for later
        self.feature_names = feature_columns
        self.n_features = len(feature_columns)
        
        X = df[feature_columns].values
        y = df['power'].values
        
        logger.info(f"Features used: {self.feature_names}")
        logger.info(f"Feature count: {self.n_features}")
        
        return X, y
    
    def train(
        self,
        timestamps: List[datetime],
        power_values: List[float],
        temperature_values: Optional[List[float]] = None,
        humidity_values: Optional[List[float]] = None,
        test_size: float = 0.2
    ) -> Dict:
        """
        Train the forecasting model
        
        Args:
            timestamps: List of datetime objects
            power_values: List of power consumption values
            temperature_values: Optional temperature data
            humidity_values: Optional humidity data
            test_size: Fraction of data to use for testing
            
        Returns:
            Dictionary with training metrics
        """
        logger.info("Preparing data for training...")
        X, y = self.prepare_data(
            timestamps,
            power_values,
            temperature_values,
            humidity_values
        )
        
        # Split data into train and test sets
        split_idx = int(len(X) * (1 - test_size))
        X_train, X_test = X[:split_idx], X[split_idx:]
        y_train, y_test = y[:split_idx], y[split_idx:]
        
        logger.info(f"Training samples: {len(X_train)}, Test samples: {len(X_test)}")
        
        # Scale features
        X_train_scaled = self.scaler.fit_transform(X_train)
        X_test_scaled = self.scaler.transform(X_test)
        
        # Train model
        logger.info("Training Linear Regression model...")
        self.model = LinearRegression()
        self.model.fit(X_train_scaled, y_train)
        
        # Make predictions
        y_train_pred = self.model.predict(X_train_scaled)
        y_test_pred = self.model.predict(X_test_scaled)
        
        # Calculate metrics
        train_metrics = {
            'mae': mean_absolute_error(y_train, y_train_pred),
            'rmse': np.sqrt(mean_squared_error(y_train, y_train_pred)),
            'r2': r2_score(y_train, y_train_pred)
        }
        
        test_metrics = {
            'mae': mean_absolute_error(y_test, y_test_pred),
            'rmse': np.sqrt(mean_squared_error(y_test, y_test_pred)),
            'r2': r2_score(y_test, y_test_pred)
        }
        
        self.is_trained = True
        
        logger.info(f"Training completed!")
        logger.info(f"Test MAE: {test_metrics['mae']:.2f} W")
        logger.info(f"Test RMSE: {test_metrics['rmse']:.2f} W")
        logger.info(f"Test R²: {test_metrics['r2']:.4f}")
        
        return {
            'train_metrics': train_metrics,
            'test_metrics': test_metrics,
            'feature_count': X.shape[1],
            'training_samples': len(X_train),
            'feature_names': self.feature_names
        }
    
    def predict(
        self,
        timestamp: datetime,
        recent_power_values: List[float],
        temperature: Optional[float] = None,
        humidity: Optional[float] = None
    ) -> float:
        """
        Predict power consumption for a specific timestamp
        
        Args:
            timestamp: Future datetime to predict
            recent_power_values: Recent power values (at least last 6)
            temperature: Current/expected temperature
            humidity: Current/expected humidity
            
        Returns:
            Predicted power consumption (Watts)
        """
        if not self.is_trained:
            raise ValueError("Model must be trained before prediction")
        
        # Extract time features
        features = [
            timestamp.hour,
            timestamp.weekday(),
            timestamp.day,
            timestamp.month,
            recent_power_values[-1],  # lag_1
            recent_power_values[-2],  # lag_2
            recent_power_values[-3],  # lag_3
            np.mean(recent_power_values[-6:])  # rolling mean
        ]
        
        # Add temperature if it was used in training
        if 'temperature' in self.feature_names:
            if temperature is not None:
                features.append(temperature)
            else:
                # Use a default if not provided (mean from training would be better)
                features.append(20.0)  # Default temperature
        
        # Add humidity if it was used in training
        if 'humidity' in self.feature_names:
            if humidity is not None:
                features.append(humidity)
            else:
                # Use a default if not provided
                features.append(50.0)  # Default humidity
        
        # Ensure we have exactly the right number of features
        if len(features) != self.n_features:
            raise ValueError(
                f"Feature count mismatch: expected {self.n_features}, got {len(features)}. "
                f"Expected features: {self.feature_names}"
            )
        
        # Reshape and scale
        X = np.array(features).reshape(1, -1)
        X_scaled = self.scaler.transform(X)
        
        # Predict
        prediction = self.model.predict(X_scaled)[0]
        
        return max(0, prediction)  # Ensure non-negative
    
    def predict_next_hours(
        self,
        start_time: datetime,
        hours: int,
        recent_power_values: List[float],
        temperature: Optional[float] = None,
        humidity: Optional[float] = None,
        emission_factor: float = 0.45
    ) -> List[Dict]:
        """
        Predict power and carbon for next N hours
        
        Args:
            start_time: Starting datetime
            hours: Number of hours to predict
            recent_power_values: Recent historical data
            temperature: Current/expected temperature (optional)
            humidity: Current/expected humidity (optional)
            emission_factor: kg CO₂ per kWh
            
        Returns:
            List of predictions with timestamp, power, and carbon
        """
        predictions = []
        current_power_history = recent_power_values.copy()
        
        for i in range(hours):
            pred_time = start_time + timedelta(hours=i)
            
            # Predict power with environmental data
            pred_power = self.predict(
                pred_time,
                current_power_history[-10:],  # Use last 10 values
                temperature=temperature,
                humidity=humidity
            )
            
            # Calculate energy for 1 hour
            pred_energy = pred_power / 1000  # Watts to kW
            pred_carbon = pred_energy * emission_factor
            
            predictions.append({
                'timestamp': pred_time,
                'predicted_power': round(pred_power, 2),
                'predicted_energy_kwh': round(pred_energy, 4),
                'predicted_carbon_kg': round(pred_carbon, 4)
            })
            
            # Update history with prediction for next iteration
            current_power_history.append(pred_power)
        
        return predictions
    
    def save_model(self):
        """Save trained model to disk"""
        if not self.is_trained:
            raise ValueError("Cannot save untrained model")
        
        # Create directory if doesn't exist
        os.makedirs(os.path.dirname(self.model_path), exist_ok=True)
        
        model_data = {
            'model': self.model,
            'scaler': self.scaler,
            'is_trained': self.is_trained,
            'feature_names': self.feature_names,
            'n_features': self.n_features
        }
        
        joblib.dump(model_data, self.model_path)
        logger.info(f"Model saved to {self.model_path}")
        logger.info(f"Features saved: {self.feature_names}")
    
    def load_model(self):
        """Load trained model from disk"""
        if not os.path.exists(self.model_path):
            raise FileNotFoundError(f"Model file not found: {self.model_path}")
        
        model_data = joblib.load(self.model_path)
        self.model = model_data['model']
        self.scaler = model_data['scaler']
        self.is_trained = model_data['is_trained']
        self.feature_names = model_data.get('feature_names', [])
        self.n_features = model_data.get('n_features', self.scaler.n_features_in_)
        
        logger.info(f"Model loaded from {self.model_path}")
        logger.info(f"Features: {self.feature_names}")
        logger.info(f"Feature count: {self.n_features}")