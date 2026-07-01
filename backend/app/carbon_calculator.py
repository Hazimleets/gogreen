# gogreen/backend/app/carbon_calculator.py

"""
Carbon Emission Calculator
Calculates CO₂ emissions from energy consumption
"""

from app.config import settings

class CarbonCalculator:
    """
    Calculates carbon emissions based on energy consumption
    """
    
    @staticmethod
    def calculate_emission(energy_kwh: float) -> float:
        """
        Calculate CO₂ emission from energy consumption
        
        Args:
            energy_kwh: Energy in kilowatt-hours
            
        Returns:
            Carbon emission in kilograms CO₂
            
        Formula:
            CO₂ (kg) = Energy (kWh) × Emission Factor (kg CO₂/kWh)
        """
        if energy_kwh < 0:
            return 0.0
        
        emission = energy_kwh * settings.EMISSION_FACTOR
        return round(emission, 4)
    
    @staticmethod
    def calculate_cost(energy_kwh: float, rate_per_kwh: float = 25) -> float:
        """
        Calculate electricity cost
        
        Args:
            energy_kwh: Energy in kilowatt-hours
            rate_per_kwh: Cost per kWh (PKR)
            
        Returns:
            Cost in PKR
        """
        if energy_kwh < 0:
            return 0.0
        
        cost = energy_kwh * rate_per_kwh
        return round(cost, 2)
    
    @staticmethod
    def calculate_carbon_from_power(power_watts: float, time_hours: float) -> float:
        """
        Calculate CO₂ emission from power and time
        
        Args:
            power_watts: Power in watts
            time_hours: Time in hours
            
        Returns:
            Carbon emission in kilograms CO₂
        """
        energy_kwh = (power_watts / 1000) * time_hours
        return CarbonCalculator.calculate_emission(energy_kwh)
    
    @staticmethod
    def get_equivalents(carbon_kg: float) -> dict:
        """
        Convert carbon emission to real-world equivalents
        
        Args:
            carbon_kg: Carbon emission in kg
            
        Returns:
            Dict with various equivalents
        """
        return {
            "trees_needed": round(carbon_kg / 21, 2),  # 1 tree absorbs ~21kg CO₂/year
            "km_driven": round(carbon_kg / 0.12, 2),   # Car emits ~0.12kg CO₂/km
            "smartphones_charged": int(carbon_kg / 0.008),  # 0.008kg per charge
            "light_bulbs_hours": int(carbon_kg / 0.0006)  # 60W bulb, 1hr = 0.0006kg
        }