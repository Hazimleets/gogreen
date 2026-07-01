# gogreen/backend/ml_models/anomaly_detection.py
"""
Anomaly Detection for Abnormal Energy Consumption - FIXED VERSION
Detects unusual patterns that might indicate:
- Equipment malfunction
- Wasteful operation
- Potential maintenance needs
"""

import numpy as np
from sklearn.ensemble import IsolationForest
from sklearn.preprocessing import StandardScaler
import joblib
import logging
from typing import List, Dict, Tuple, Optional
import os

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


class AnomalyDetector:
    """
    Detects anomalies in energy consumption using Isolation Forest
    
    Isolation Forest: Effective for outlier detection
    - Isolates anomalies by random partitioning
    - Works well with high-dimensional data
    - Doesn't require labeled data (unsupervised)
    """
    
    def __init__(
        self,
        contamination: float = 0.05,  # Expected % of anomalies
        model_path: str = "ml_models/saved/anomaly_model.pkl"
    ):
        self.model = IsolationForest(
            contamination=contamination,
            random_state=42,
            n_estimators=100
        )
        self.scaler = StandardScaler()
        self.model_path = model_path
        self.is_trained = False
        self.thresholds = {}
        self.num_features = 0  # Track number of features used in training
        
    def prepare_features(
        self,
        power_values: List[float],
        current_values: Optional[List[float]] = None,
        temperature_values: Optional[List[float]] = None,
        flow_rate_values: Optional[List[float]] = None
    ) -> np.ndarray:
        """
        Prepare features for anomaly detection
        
        FIXED: Handles missing data by ensuring all arrays have same length
        
        Features used:
        - Power consumption
        - Current draw
        - Rate of change in power
        - Temperature
        - Water flow rate
        
        Args:
            power_values: Power consumption (Watts)
            current_values: Current draw (Amperes)
            temperature_values: Temperature readings
            flow_rate_values: Water flow rates
            
        Returns:
            Feature matrix (n_samples, n_features)
        """
        n_samples = len(power_values)
        
        # Convert to numpy arrays and ensure correct length
        power_arr = np.array(power_values)
        
        # Rate of change (derivative)
        power_diff = np.diff(power_arr, prepend=power_arr[0])
        
        # Start with mandatory features
        feature_list = [power_arr, power_diff]
        
        # Add optional features only if they have enough data
        # FIXED: Pad or truncate to match n_samples
        if current_values and len(current_values) > 0:
            current_arr = np.array(current_values)
            if len(current_arr) == n_samples:
                feature_list.append(current_arr)
            elif len(current_arr) < n_samples:
                # Pad with mean value
                mean_val = np.mean(current_arr)
                padded = np.pad(current_arr, (0, n_samples - len(current_arr)), 
                               constant_values=mean_val)
                feature_list.append(padded)
                logger.warning(f"Current values padded: {len(current_arr)} → {n_samples}")
            else:
                # Truncate
                feature_list.append(current_arr[:n_samples])
                logger.warning(f"Current values truncated: {len(current_arr)} → {n_samples}")
        
        if temperature_values and len(temperature_values) > 0:
            temp_arr = np.array(temperature_values)
            if len(temp_arr) == n_samples:
                feature_list.append(temp_arr)
            elif len(temp_arr) < n_samples:
                mean_val = np.mean(temp_arr)
                padded = np.pad(temp_arr, (0, n_samples - len(temp_arr)), 
                               constant_values=mean_val)
                feature_list.append(padded)
                logger.warning(f"Temperature values padded: {len(temp_arr)} → {n_samples}")
            else:
                feature_list.append(temp_arr[:n_samples])
                logger.warning(f"Temperature values truncated: {len(temp_arr)} → {n_samples}")
        
        if flow_rate_values and len(flow_rate_values) > 0:
            flow_arr = np.array(flow_rate_values)
            if len(flow_arr) == n_samples:
                feature_list.append(flow_arr)
            elif len(flow_arr) < n_samples:
                mean_val = np.mean(flow_arr)
                padded = np.pad(flow_arr, (0, n_samples - len(flow_arr)), 
                               constant_values=mean_val)
                feature_list.append(padded)
                logger.warning(f"Flow rate values padded: {len(flow_arr)} → {n_samples}")
            else:
                feature_list.append(flow_arr[:n_samples])
                logger.warning(f"Flow rate values truncated: {len(flow_arr)} → {n_samples}")
        
        # Verify all features have same length
        feature_lengths = [len(f) for f in feature_list]
        if len(set(feature_lengths)) > 1:
            logger.error(f"Feature length mismatch: {feature_lengths}")
            raise ValueError(f"Feature arrays have different lengths: {feature_lengths}")
        
        # Stack features and transpose
        X = np.column_stack(feature_list)
        
        logger.info(f"Created feature matrix: {X.shape} (samples × features)")
        
        return X
    
    def train(
        self,
        power_values: List[float],
        current_values: Optional[List[float]] = None,
        temperature_values: Optional[List[float]] = None,
        flow_rate_values: Optional[List[float]] = None
    ) -> Dict:
        """
        Train anomaly detection model on normal operating data
        
        Args:
            power_values: Historical power data (normal operation)
            current_values: Historical current data
            temperature_values: Historical temperature data
            flow_rate_values: Historical flow rate data
            
        Returns:
            Training summary
        """
        logger.info("Preparing features for anomaly detection...")
        
        # Log input data sizes
        logger.info(f"Input data sizes:")
        logger.info(f"  - Power: {len(power_values)}")
        logger.info(f"  - Current: {len(current_values) if current_values else 0}")
        logger.info(f"  - Temperature: {len(temperature_values) if temperature_values else 0}")
        logger.info(f"  - Flow rate: {len(flow_rate_values) if flow_rate_values else 0}")
        
        X = self.prepare_features(
            power_values,
            current_values,
            temperature_values,
            flow_rate_values
        )
        
        self.num_features = X.shape[1]
        
        logger.info(f"Training on {len(X)} samples with {X.shape[1]} features")
        
        # Scale features
        X_scaled = self.scaler.fit_transform(X)
        
        # Train model
        logger.info("Training Isolation Forest...")
        self.model.fit(X_scaled)
        
        # Calculate decision scores
        scores = self.model.decision_function(X_scaled)
        predictions = self.model.predict(X_scaled)
        
        # Count anomalies in training data
        n_anomalies = np.sum(predictions == -1)
        
        # Calculate thresholds for severity levels
        self.thresholds = {
            'low': np.percentile(scores, 10),
            'medium': np.percentile(scores, 5),
            'high': np.percentile(scores, 1),
        }
        
        self.is_trained = True
        
        logger.info(f"Training completed!")
        logger.info(f"Anomalies in training data: {n_anomalies}/{len(X)}")
        
        return {
            'training_samples': len(X),
            'features': X.shape[1],
            'anomalies_detected': int(n_anomalies),
            'anomaly_rate': round(n_anomalies / len(X) * 100, 2),
            'thresholds': self.thresholds
        }
    
    def detect(
        self,
        power: float,
        current: Optional[float] = None,
        temperature: Optional[float] = None,
        flow_rate: Optional[float] = None,
        recent_power_values: Optional[List[float]] = None
    ) -> Dict:
        """
        Detect if current reading is anomalous
        
        Args:
            power: Current power consumption
            current: Current draw
            temperature: Current temperature
            flow_rate: Current flow rate
            recent_power_values: Recent historical values for context
            
        Returns:
            Detection result with anomaly info
        """
        if not self.is_trained:
            raise ValueError("Model must be trained before detection")
        
        # Prepare features
        if recent_power_values and len(recent_power_values) > 1:
            power_diff = power - recent_power_values[-1]
        else:
            power_diff = 0
        
        features = [power, power_diff]
        
        if current is not None:
            features.append(current)
        if temperature is not None:
            features.append(temperature)
        if flow_rate is not None:
            features.append(flow_rate)
        
        # Pad with zeros if needed to match training features
        while len(features) < self.num_features:
            features.append(0.0)
        
        # Reshape and scale
        X = np.array(features[:self.num_features]).reshape(1, -1)
        X_scaled = self.scaler.transform(X)
        
        # Predict
        prediction = self.model.predict(X_scaled)[0]
        score = self.model.decision_function(X_scaled)[0]
        
        # Determine severity
        is_anomaly = prediction == -1
        
        if not is_anomaly:
            severity = 0
            severity_label = "normal"
        elif score >= self.thresholds['low']:
            severity = 1
            severity_label = "low"
        elif score >= self.thresholds['medium']:
            severity = 2
            severity_label = "medium"
        elif score >= self.thresholds['high']:
            severity = 3
            severity_label = "high"
        else:
            severity = 4
            severity_label = "critical"
        
        return {
            'is_anomaly': bool(is_anomaly),
            'severity': severity,
            'severity_label': severity_label,
            'anomaly_score': float(score),
            'confidence': abs(float(score))
        }
    
    def detect_batch(
        self,
        power_values: List[float],
        current_values: Optional[List[float]] = None,
        temperature_values: Optional[List[float]] = None,
        flow_rate_values: Optional[List[float]] = None
    ) -> List[Dict]:
        """
        Detect anomalies in a batch of readings
        
        Returns:
            List of detection results for each reading
        """
        if not self.is_trained:
            raise ValueError("Model must be trained before detection")
        
        X = self.prepare_features(
            power_values,
            current_values,
            temperature_values,
            flow_rate_values
        )
        
        X_scaled = self.scaler.transform(X)
        predictions = self.model.predict(X_scaled)
        scores = self.model.decision_function(X_scaled)
        
        results = []
        for i, (pred, score) in enumerate(zip(predictions, scores)):
            is_anomaly = pred == -1
            
            if not is_anomaly:
                severity = 0
                severity_label = "normal"
            elif score >= self.thresholds['low']:
                severity = 1
                severity_label = "low"
            elif score >= self.thresholds['medium']:
                severity = 2
                severity_label = "medium"
            elif score >= self.thresholds['high']:
                severity = 3
                severity_label = "high"
            else:
                severity = 4
                severity_label = "critical"
            
            results.append({
                'index': i,
                'is_anomaly': bool(is_anomaly),
                'severity': severity,
                'severity_label': severity_label,
                'anomaly_score': float(score)
            })
        
        return results
    
    def save_model(self):
        """Save trained model to disk"""
        if not self.is_trained:
            raise ValueError("Cannot save untrained model")
        
        os.makedirs(os.path.dirname(self.model_path), exist_ok=True)
        
        model_data = {
            'model': self.model,
            'scaler': self.scaler,
            'thresholds': self.thresholds,
            'is_trained': self.is_trained,
            'num_features': self.num_features
        }
        
        joblib.dump(model_data, self.model_path)
        logger.info(f"Model saved to {self.model_path}")
    
    def load_model(self):
        """Load trained model from disk"""
        if not os.path.exists(self.model_path):
            raise FileNotFoundError(f"Model file not found: {self.model_path}")
        
        model_data = joblib.load(self.model_path)
        self.model = model_data['model']
        self.scaler = model_data['scaler']
        self.thresholds = model_data['thresholds']
        self.is_trained = model_data['is_trained']
        self.num_features = model_data.get('num_features', 5)  # Default to 5 for old models
        
        logger.info(f"Model loaded from {self.model_path}")