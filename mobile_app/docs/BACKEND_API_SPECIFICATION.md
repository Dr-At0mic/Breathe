# Breathe – Backend API Specification

> **Generated from:** Complete audit of all Flutter app screens  
> **Purpose:** Backend API requirements for the Breathe air quality mobile app  
> **App:** Breathe – Air Quality Prediction & Travel Wellness

---

## Table of Contents

1. [Overview](#1-overview)
2. [Authentication & Account](#2-authentication--account)
3. [User & Profile](#3-user--profile)
4. [Location & Geocoding](#4-location--geocoding)
5. [Air Quality](#5-air-quality)
6. [Trips](#6-trips)
7. [Saved Locations](#7-saved-locations)
8. [Health Preferences](#8-health-preferences)
9. [Notifications](#9-notifications)
10. [Archive & Sustainability](#10-archive--sustainability)
11. [Content & Misc](#11-content--misc)
12. [Data Models](#12-data-models)

---

## 1. Overview

### Architecture Recommendation

- **REST API** or **GraphQL** – both suitable
- **Modular microservices:** Auth, User, Air Quality, Trips, Locations, Archive
- **Third‑party integrations:** Air quality data (e.g. IQAir, OpenWeatherMap, WAQI), geocoding (e.g. Google, Mapbox), weather

### Base URL

```
https://api.breathe.app/v1
```

### Authentication

- **Bearer token** (JWT) in `Authorization` header
- **Refresh token** for session renewal
- **OAuth tokens** for Google / Apple

---

## 2. Authentication & Account

*Screens: Login, Create Account, Forgot Password*

### 2.1 Sign In (Email/Password)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/login` | Authenticate with email and password |

**Request Body:**
```json
{
  "email": "name@example.com",
  "password": "••••••••"
}
```

**Response:**
```json
{
  "accessToken": "eyJhbGciOiJIUzI1NiIs...",
  "refreshToken": "eyJhbGciOiJIUzI1NiIs...",
  "expiresIn": 3600,
  "user": {
    "id": "uuid",
    "email": "name@example.com",
    "displayName": "Alexandra Chen",
    "avatarUrl": "https://...",
    "badges": ["Premium Member", "Pollen Sensitive"]
  }
}
```

---

### 2.2 Register (Create Account)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/register` | Create new account |

**Request Body:**
```json
{
  "email": "name@example.com",
  "password": "••••••••",
  "displayName": "Alexandra Chen"
}
```

**Response:** Same structure as login response.

---

### 2.3 Forgot Password

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/forgot-password` | Send password reset email |

**Request Body:**
```json
{
  "email": "name@example.com"
}
```

**Response:**
```json
{
  "message": "If an account exists, a reset link has been sent."
}
```

---

### 2.4 Reset Password

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/reset-password` | Reset password with token |

**Request Body:**
```json
{
  "token": "reset-token-from-email",
  "newPassword": "••••••••"
}
```

---

### 2.5 OAuth – Google Sign In

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/oauth/google` | Exchange Google ID token |

**Request Body:**
```json
{
  "idToken": "google-id-token"
}
```

**Response:** Same as login (access + refresh tokens + user).

---

### 2.6 OAuth – Apple Sign In

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/oauth/apple` | Exchange Apple identity token |

**Request Body:**
```json
{
  "identityToken": "apple-identity-token",
  "authorizationCode": "optional"
}
```

---

### 2.7 Refresh Token

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/refresh` | Get new access token |

**Request Body:**
```json
{
  "refreshToken": "eyJhbGciOiJIUzI1NiIs..."
}
```

---

### 2.8 Logout

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/auth/logout` | Revoke session / tokens |

**Headers:** `Authorization: Bearer <accessToken>`

---

## 3. User & Profile

*Screens: ProfileHeaderSection (Archive screen)*

### 3.1 Get Current User

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/users/me` | Get authenticated user profile |

**Response:**
```json
{
  "id": "uuid",
  "email": "alexandra.chen@healthmail.com",
  "displayName": "Alexandra Chen",
  "avatarUrl": "https://...",
  "badges": ["Premium Member", "Pollen Sensitive"],
  "createdAt": "2023-01-15T00:00:00Z"
}
```

---

### 3.2 Update Profile

| Method | Endpoint | Description |
|--------|----------|-------------|
| `PATCH` | `/users/me` | Update profile fields |

**Request Body:**
```json
{
  "displayName": "Alexandra Chen",
  "avatarUrl": "https://..."
}
```

---

### 3.3 Upload Avatar

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/users/me/avatar` | Upload profile picture |

**Request:** `multipart/form-data` with `file` field

**Response:**
```json
{
  "avatarUrl": "https://cdn.breathe.app/avatars/uuid.jpg"
}
```

---

## 4. Location & Geocoding

*Screens: AppTopNav, Plan Ahead (destination search), Add New Location, Saved Locations search*

### 4.1 Resolve Current Location

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/locations/current` | Get user's current/default location label |

**Query Params:**
- `lat` (optional)
- `lon` (optional)
- `useDeviceLocation` (boolean)

**Response:**
```json
{
  "label": "New York, NY",
  "placeId": "ChIJOwg_06VPwokRYv534QaPC8g",
  "lat": 40.7128,
  "lon": -74.0060,
  "address": "New York, NY, USA"
}
```

---

### 4.2 Place Search (Geocoding / Autocomplete)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/locations/search` | Search places by query |

**Query Params:**
- `q` (required): search string
- `limit` (optional, default 10)
- `types` (optional): city, address, poi, etc.

**Response:**
```json
{
  "results": [
    {
      "placeId": "ChIJOwg_06VPwokRYv534QaPC8g",
      "displayName": "New York, NY",
      "address": "New York, NY, USA",
      "lat": 40.7128,
      "lon": -74.0060,
      "type": "locality"
    }
  ]
}
```

---

### 4.3 Get Place Details

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/locations/places/:placeId` | Get details for a place |

**Response:**
```json
{
  "placeId": "ChIJOwg_06VPwokRYv534QaPC8g",
  "displayName": "New York, NY",
  "address": "New York, NY, USA",
  "lat": 40.7128,
  "lon": -74.0060,
  "bounds": { "north": 40.9, "south": 40.5, "east": -73.7, "west": -74.3 }
}
```

---

## 5. Air Quality

*Screens: Home, Trip Details, Edit Trip Draft, Saved Locations, Location Details, Add New Location*

### 5.1 Current Air Quality (by coordinates or place)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/air-quality/current` | Current AQI and metrics for a location |

**Query Params:**
- `lat`, `lon` **OR** `placeId`
- `units` (optional): metric | imperial

**Response:**
```json
{
  "aqi": 42,
  "aqiLevel": "Good",
  "narrative": "The air quality is ideal for most people. Enjoy your outdoor activities.",
  "metrics": {
    "pm25": { "value": 8.4, "unit": "μg/m³" },
    "pm10": { "value": 12, "unit": "μg/m³" },
    "ozone": { "value": 22, "unit": "ppb" },
    "no2": { "value": 8.4, "unit": "ppb" },
    "so2": { "value": 0.2, "unit": "ppb" },
    "humidity": { "value": 45, "unit": "%" },
    "temperature": { "value": 72, "unit": "°F" },
    "co2": { "value": 412, "unit": "ppm" }
  },
  "updatedAt": "2024-03-24T12:00:00Z"
}
```

---

### 5.2 Hourly / 24h Forecast

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/air-quality/forecast/hourly` | Hourly AQI forecast for next 24h |

**Query Params:**
- `lat`, `lon` **OR** `placeId`
- `hours` (optional, default 24)

**Response:**
```json
{
  "slots": [
    {
      "time": "2024-03-24T14:00:00Z",
      "label": "14:00",
      "aqi": 45,
      "barHeights": [0.45, 0.65, 0.35],
      "useTertiary": false
    }
  ]
}
```

---

### 5.3 Multi-Day Forecast (trip stay / daily trend)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/air-quality/forecast/daily` | Daily AQI for date range |

**Query Params:**
- `lat`, `lon` **OR** `placeId`
- `startDate`, `endDate` (ISO 8601)

**Response:**
```json
{
  "days": [
    {
      "date": "2024-11-02",
      "label": "Nov 02",
      "aqi": 42,
      "aqiLevel": "Good",
      "progressValue": 0.42
    }
  ]
}
```

---

### 5.4 Historical Air Quality (for Plan Ahead)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/air-quality/historical` | Historical trends for a destination |

**Query Params:**
- `placeId` or `lat`, `lon`
- `startDate`, `endDate`
- `granularity`: day | week | month

**Response:**
```json
{
  "trends": [
    {
      "date": "2023-10-12",
      "aqi": 38,
      "pm25": 9.2
    }
  ],
  "averageAqi": 42,
  "recommendation": "Excellent conditions expected for coastal walks."
}
```

---

### 5.5 Predicted AQI for Trip (destination + dates)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/air-quality/predicted` | Predicted AQI for destination + date range |

**Query Params:**
- `placeId` or `lat`, `lon`
- `startDate`, `endDate`

**Response:**
```json
{
  "aqi": 42,
  "quote": "Excellent conditions expected for coastal walks.",
  "metrics": {
    "pm25": "12",
    "o3": "08",
    "uv": "High"
  },
  "safetyRangeValue": 0.42
}
```

---

### 5.6 Health Recommendations

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/air-quality/recommendations` | Health tips based on current conditions |

**Query Params:**
- `lat`, `lon` **OR** `placeId`
- `userPreferences` (optional, for personalization)

**Response:**
```json
{
  "title": "Perfect Outdoor Conditions",
  "body": "Current concentrations of PM2.5 and Ozone are well within safety limits...",
  "imageUrl": "https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=800&q=80",
  "items": [
    {
      "icon": "masks",
      "title": "Sensitive Groups",
      "description": "Consider wearing a mask if you have respiratory issues during peak traffic hours."
    }
  ]
}
```

---

### 5.7 Air Composition (per location)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/air-quality/composition` | Air composition for a location |

**Query Params:** `lat`, `lon` or `placeId`

**Response:**
```json
{
  "pm25": { "value": "12 µg/m³", "progress": 0.15 },
  "co2": { "value": "415 ppm", "progress": 0.4 },
  "humidity": { "value": "52%", "progress": 0.52 }
}
```

---

## 6. Trips

*Screens: Trips (Upcoming, Drafts), Trip Details, Plan Ahead, Edit Trip Draft*

### 6.1 List Upcoming Trips

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/trips` | List upcoming trips |

**Query Params:**
- `status`: upcoming | draft
- `limit`, `offset` (pagination)

**Response:**
```json
{
  "upcoming": [
    {
      "id": "uuid",
      "tripName": "Sydney, AU",
      "destination": "Sydney, Australia",
      "placeId": "ChIJP3Sa8ziYEmsRfmez6slMhAE",
      "imageUrl": "https://...",
      "startDate": "2024-11-02",
      "endDate": "2024-11-10",
      "dates": "Nov 02 - 10",
      "aqi": 64,
      "aqiLevel": "Moderate",
      "temperature": 24,
      "temperatureUnit": "C",
      "weatherCondition": "cloud"
    }
  ]
}
```

---

### 6.2 List Draft Trips

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/trips?status=draft` | List draft trips |

**Response:**
```json
{
  "drafts": [
    {
      "id": "uuid",
      "tripName": "Singapore Trip",
      "destination": "Marina Bay Sands Region",
      "imageUrl": "https://...",
      "dates": "Oct 12 — Oct 18",
      "datesFinalized": false,
      "savedAt": "2024-10-10T14:30:00Z",
      "savedAgo": "2 days ago"
    }
  ],
  "total": 1
}
```

---

### 6.3 Get Trip by ID (full detail)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/trips/:id` | Full trip details |

**Response:**
```json
{
  "id": "uuid",
  "tripName": "Sydney, Australia",
  "destination": "Sydney, Australia",
  "placeId": "ChIJP3Sa8ziYEmsRfmez6slMhAE",
  "startDate": "2024-11-02",
  "endDate": "2024-11-10",
  "dates": "Nov 02 — Nov 10, 2024",
  "aqi": 64,
  "aqiLevel": "Moderate",
  "imageUrl": "https://...",
  "mapViewport": {
    "lat": -33.8688,
    "lon": 151.2093,
    "areaLabel": "Harbour Bridge Area"
  },
  "weather": {
    "temperature": 24,
    "condition": "Mostly Sunny",
    "humidity": 52
  },
  "forecastDays": [
    { "date": "Nov 02", "aqiProgress": 0.42, "isGood": true },
    { "date": "Nov 03", "aqiProgress": 0.85, "isGood": false }
  ],
  "healthGuidance": [
    {
      "icon": "masks",
      "title": "Sensitive Groups",
      "description": "Consider wearing a mask if you have respiratory issues..."
    }
  ]
}
```

---

### 6.4 Create Trip (from Plan Ahead)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/trips` | Create new trip (confirmed) |

**Request Body:**
```json
{
  "destination": "Sydney, Australia",
  "placeId": "ChIJP3Sa8ziYEmsRfmez6slMhAE",
  "startDate": "2024-11-02",
  "endDate": "2024-11-10",
  "transportMode": "plane",
  "aqiOptimizationEnabled": true
}
```

**transportMode:** `car` | `train` | `plane`

---

### 6.5 Save as Draft

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/trips/drafts` | Create draft trip |

**Request Body:** Same as create, but dates can be partial / null.

---

### 6.6 Update Trip / Draft

| Method | Endpoint | Description |
|--------|----------|-------------|
| `PATCH` | `/trips/:id` | Update trip or draft |

**Request Body:**
```json
{
  "tripName": "Singapore Trip",
  "destination": "Marina Bay Sands Region",
  "startDate": "2024-10-12",
  "endDate": "2024-10-18",
  "transportMode": "air"
}
```

**transportMode (Edit Draft):** `air` | `sea` | `rail`

---

### 6.7 Confirm Draft → Upcoming

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/trips/:id/confirm` | Convert draft to upcoming trip |

---

### 6.8 Delete Trip / Draft

| Method | Endpoint | Description |
|--------|----------|-------------|
| `DELETE` | `/trips/:id` | Delete trip or draft |

---

## 7. Saved Locations

*Screens: Saved Locations, Add New Location, Location Details / Edit*

### 7.1 List Saved Locations

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/locations/saved` | List user's saved locations with current AQI |

**Query Params:**
- `search` (optional): filter by name/address
- `label` (optional): home | work | gym | family | custom

**Response:**
```json
{
  "locations": [
    {
      "id": "uuid",
      "title": "Home",
      "address": "San Francisco, CA",
      "label": "PRIMARY RESIDENCE",
      "icon": "home",
      "aqi": 12,
      "aqiStatus": "Good",
      "isPrimary": true
    },
    {
      "id": "uuid",
      "title": "Main Office",
      "address": "Palo Alto, CA",
      "label": "WORKPLACE",
      "icon": "work",
      "aqi": 48,
      "aqiStatus": "Moderate"
    }
  ],
  "cleanestToday": {
    "locationId": "uuid",
    "title": "Home",
    "message": "Your home has the best air quality among all saved spots."
  },
  "activeZonesCount": 4
}
```

---

### 7.2 Add Saved Location

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/locations/saved` | Add new saved location |

**Request Body:**
```json
{
  "address": "Manhattan, New York",
  "displayName": "Work",
  "label": "work",
  "placeId": "ChIJOwg_06VPwokRYv534QaPC8g",
  "lat": 40.7128,
  "lon": -74.0060
}
```

**label:** `home` | `work` | `gym` | `family` | `custom`  
**icon:** `home` | `work` | `fitness_center` | `favorite` (MUI names)

---

### 7.3 Get Location Details (full, with AQI + forecast)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/locations/saved/:id` | Full location detail + AQI + 24h forecast |

**Response:**
```json
{
  "id": "uuid",
  "title": "Home",
  "address": "San Francisco, CA",
  "label": "PRIMARY RESIDENCE",
  "icon": "home",
  "lat": 37.7749,
  "lon": -122.4194,
  "aqi": 12,
  "aqiStatus": "Excellent",
  "airComposition": {
    "pm25": { "value": "12 µg/m³", "progress": 0.15 },
    "co2": { "value": "415 ppm", "progress": 0.4 },
    "humidity": { "value": "52%", "progress": 0.52 }
  },
  "insightTiles": [
    { "icon": "window", "text": "Open windows for ventilation" },
    { "icon": "directions_run", "text": "Ideal for outdoor activities" }
  ],
  "forecast24h": [
    { "time": "Now", "aqi": 24, "progress": 0.25, "isGood": true },
    { "time": "14:00", "aqi": 28, "progress": 0.33, "isGood": true }
  ]
}
```

---

### 7.4 Update Saved Location

| Method | Endpoint | Description |
|--------|----------|-------------|
| `PATCH` | `/locations/saved/:id` | Update display name, icon, label |

**Request Body:**
```json
{
  "displayName": "Home",
  "icon": "home",
  "label": "PRIMARY RESIDENCE"
}
```

---

### 7.5 Delete Saved Location

| Method | Endpoint | Description |
|--------|----------|-------------|
| `DELETE` | `/locations/saved/:id` | Remove saved location |

---

### 7.6 Set Primary Location

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/locations/saved/:id/set-primary` | Mark as primary residence |

---

## 8. Health Preferences

*Screens: Health Preferences*

### 8.1 Get Health Preferences

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/users/me/health-preferences` | Get user health alert preferences |

**Response:**
```json
{
  "pollen": true,
  "asthmaFriendly": true,
  "uv": false,
  "pm25": true,
  "auraInsightEnabled": true
}
```

---

### 8.2 Update Health Preferences

| Method | Endpoint | Description |
|--------|----------|-------------|
| `PATCH` | `/users/me/health-preferences` | Update health alert preferences |

**Request Body:**
```json
{
  "pollen": true,
  "asthmaFriendly": true,
  "uv": false,
  "pm25": true
}
```

---

## 9. Notifications

*Screens: Profile (Notification Settings card), AppTopNav (bell icon)*

### 9.1 Get Notification Settings

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/users/me/notifications` | Get notification toggle and settings |

**Response:**
```json
{
  "enabled": true,
  "criticalAqiAlerts": true,
  "pushToken": "fcm-or-apns-token"
}
```

---

### 9.2 Update Notification Settings

| Method | Endpoint | Description |
|--------|----------|-------------|
| `PATCH` | `/users/me/notifications` | Update notification toggle |

**Request Body:**
```json
{
  "enabled": true
}
```

---

### 9.3 Register Push Token

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/users/me/push-token` | Register FCM/APNs token |

**Request Body:**
```json
{
  "token": "fcm-or-apns-device-token",
  "platform": "android" | "ios"
}
```

---

### 9.4 Get Notifications Inbox (bell icon)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/notifications` | List recent notifications |

**Query Params:** `limit`, `offset`

**Response:**
```json
{
  "items": [
    {
      "id": "uuid",
      "type": "aqi_alert",
      "title": "AQI Alert",
      "body": "AQI has reached 150 in San Francisco.",
      "read": false,
      "createdAt": "2024-03-24T10:00:00Z"
    }
  ]
}
```

---

## 10. Archive & Sustainability

*Screens: Archive (Past Journeys), Trip Log Details, Lifetime Preservation, Export Carbon Report*

### 10.1 Get Archive Summary Stats

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/archive/summary` | Aggregated archive stats |

**Response:**
```json
{
  "totalDistanceKm": 12480,
  "avgAqiExposure": 24,
  "avgAqiLabel": "Excellent",
  "ecoGrade": "A+",
  "ecoPercentile": "Top 5%"
}
```

---

### 10.2 List Past Journeys (Archive)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/archive/journeys` | Paginated past trips |

**Query Params:** `limit`, `offset`

**Response:**
```json
{
  "journeys": [
    {
      "id": "uuid",
      "tripTitle": "Zen Garden Expedition",
      "location": "Kyoto, Japan",
      "dates": "Oct 12 — Oct 26, 2023",
      "aqi": 18,
      "ecoScore": 94,
      "imageUrl": "https://...",
      "aqiColor": "primary"
    }
  ],
  "total": 15
}
```

---

### 10.3 Get Trip Log Details (completed journey)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/archive/journeys/:id` | Full trip log detail |

**Response:**
```json
{
  "id": "uuid",
  "tripTitle": "Zen Garden Expedition",
  "location": "Kyoto, Japan",
  "dates": "Oct 12 — Oct 26, 2023",
  "aqi": 18,
  "ecoScore": 94,
  "imageUrl": "https://...",
  "distanceKm": 14.2,
  "respiratoryInsight": "Your respiratory load was 82% lower than usual urban exposure.",
  "healthImpacts": [
    { "label": "Deep Lung Capacity", "value": "+4%" },
    { "label": "Sleep Efficiency", "value": "+12%" },
    { "label": "Oxidative Stress", "value": "-18%" }
  ],
  "pollutantExposure": [
    { "name": "PM2.5", "value": "2.1 µg/m³", "progress": 0.25 },
    { "name": "NO2", "value": "8.4 ppb", "progress": 0.17 },
    { "name": "OZONE", "value": "22 ppb", "progress": 0.33 },
    { "name": "SO2", "value": "0.2 ppb", "progress": 0.1 }
  ],
  "keyLocations": [
    {
      "title": "Kinkaku-ji (Golden Pavilion)",
      "subtitle": "Nov 14, 10:45 AM • Low humidity",
      "aqi": 8,
      "imageUrl": "https://..."
    }
  ]
}
```

---

### 10.4 Lifetime Preservation (CO2 avoided)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/archive/preservation` | CO2 avoided / lifetime impact |

**Response:**
```json
{
  "co2AvoidedKg": 240,
  "message": "By choosing low-impact routes and timing your travel for better air quality, you've avoided an estimated 240kg of CO2 equivalent."
}
```

---

### 10.5 Export Carbon Report

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/archive/export-carbon-report` | Generate and return export URL |

**Response:**
```json
{
  "downloadUrl": "https://storage.breathe.app/reports/uuid-carbon-report.pdf",
  "expiresAt": "2024-03-25T12:00:00Z"
}
```

---

## 11. Content & Misc

### 11.1 Help & Support (FAQs)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/content/help` | Help & Support content / FAQs |

**Response:**
```json
{
  "faqUrl": "https://breathe.app/faq",
  "conciergeUrl": "https://breathe.app/support",
  "items": []
}
```

---

### 11.2 App Config (feature flags, min version)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/config` | App config (no auth required) |

**Response:**
```json
{
  "minAppVersion": "1.0.0",
  "features": {
    "tripPlanning": true,
    "carbonExport": true
  }
}
```

---

## 12. Data Models

### User

| Field | Type | Description |
|-------|------|-------------|
| id | string (UUID) | User ID |
| email | string | Email |
| displayName | string | Display name |
| avatarUrl | string? | Profile picture URL |
| badges | string[] | e.g. Premium Member, Pollen Sensitive |
| createdAt | ISO 8601 | Created at |

---

### Trip (Upcoming)

| Field | Type | Description |
|-------|------|-------------|
| id | string | Trip ID |
| tripName | string | Trip name |
| destination | string | Destination label |
| placeId | string? | Place ID |
| startDate | date | Start date |
| endDate | date | End date |
| aqi | number | Current/predicted AQI |
| aqiLevel | string | Good, Moderate, etc. |
| imageUrl | string? | Hero image |
| weather | object | Temp, condition, humidity |
| status | enum | upcoming, draft, completed |

---

### Saved Location

| Field | Type | Description |
|-------|------|-------------|
| id | string | Location ID |
| title | string | Display name |
| address | string | Full address |
| label | enum | home, work, gym, family, custom |
| icon | enum | home, work, fitness_center, favorite |
| lat | number | Latitude |
| lon | number | Longitude |
| isPrimary | boolean | Primary residence |
| aqi | number | Current AQI |

---

### Health Preferences

| Field | Type | Description |
|-------|------|-------------|
| pollen | boolean | Pollen alerts |
| asthmaFriendly | boolean | Asthma-related alerts |
| uv | boolean | UV exposure alerts |
| pm25 | boolean | PM2.5 alerts |

---

## Screen-to-API Mapping Summary

| Screen | APIs Used |
|--------|-----------|
| **Login** | POST /auth/login, /auth/oauth/google, /auth/oauth/apple |
| **Create Account** | POST /auth/register |
| **Forgot Password** | POST /auth/forgot-password |
| **Home** | GET /locations/current, /air-quality/current, /air-quality/forecast/hourly, /air-quality/recommendations |
| **Trips (Upcoming)** | GET /trips?status=upcoming |
| **Trips (Drafts)** | GET /trips?status=draft |
| **Trip Details** | GET /trips/:id |
| **Plan Ahead** | GET /locations/search, /air-quality/historical, POST /trips or /trips/drafts |
| **Edit Trip Draft** | GET /trips/:id, /air-quality/predicted, PATCH /trips/:id, POST /trips/:id/confirm |
| **Profile / Archive** | GET /users/me, /archive/summary, /archive/journeys |
| **Past Journey Card** | GET /archive/journeys (list) |
| **Trip Log Details** | GET /archive/journeys/:id |
| **Lifetime Preservation** | GET /archive/preservation |
| **Export Carbon Report** | POST /archive/export-carbon-report |
| **Health Preferences** | GET /users/me/health-preferences, PATCH /users/me/health-preferences |
| **Saved Locations** | GET /locations/saved |
| **Add New Location** | GET /locations/search, /air-quality/current, POST /locations/saved |
| **Location Details** | GET /locations/saved/:id, PATCH /locations/saved/:id, DELETE /locations/saved/:id |
| **Notification Toggle** | GET /users/me/notifications, PATCH /users/me/notifications |
| **AppTopNav (location)** | GET /locations/current |

---

*End of Backend API Specification*
