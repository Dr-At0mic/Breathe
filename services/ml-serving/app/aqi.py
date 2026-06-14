"""US EPA PM2.5 → AQI conversion (24-hour breakpoints)."""

from __future__ import annotations

_PM25_BREAKPOINTS = [
    (0.0, 12.0, 0, 50),
    (12.1, 35.4, 51, 100),
    (35.5, 55.4, 101, 150),
    (55.5, 150.4, 151, 200),
    (150.5, 250.4, 201, 300),
    (250.5, 350.4, 301, 400),
    (350.5, 500.4, 401, 500),
]


def pm25_to_us_aqi(pm25: float) -> int:
    if pm25 is None or pm25 < 0:
        return 0
    c = round(pm25, 1)
    for c_low, c_high, a_low, a_high in _PM25_BREAKPOINTS:
        if c_low <= c <= c_high:
            return round((a_high - a_low) / (c_high - c_low) * (c - c_low) + a_low)
    return 500


def aqi_category(aqi: int) -> str:
    if aqi <= 50:
        return "Good"
    if aqi <= 100:
        return "Moderate"
    if aqi <= 150:
        return "Unhealthy for Sensitive Groups"
    if aqi <= 200:
        return "Unhealthy"
    if aqi <= 300:
        return "Very Unhealthy"
    return "Hazardous"
