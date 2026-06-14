export interface UserBrief {
  id: string;
  email: string;
  displayName?: string;
  avatarUrl?: string;
  badges?: string[];
}

export interface AuthResponse {
  accessToken: string;
  refreshToken: string;
  expiresIn: number;
  user: UserBrief;
}

export interface AirQualityParams {
  lat?: number;
  lon?: number;
  placeId?: string;
  units?: string;
}

export interface AirInsights {
  summary: string;
  tips: string[];
  source: 'llm' | 'cache' | 'fallback' | 'aura_off';
}

export interface AirQualityCurrent {
  aqi: number;
  aqiLevel: string;
  narrative: string;
  metrics: Record<string, { value: number; unit?: string }>;
  weather?: Record<string, unknown> | null;
  insights: AirInsights;
  updatedAt: string;
}

export interface HomeBundle {
  current: AirQualityCurrent;
  hourly: { slots: Array<{ time: string; aqi: number }> };
  daily: { days: Array<{ date: string; aqi: number }> };
  recommendations: Record<string, unknown>;
  homeCopy: { summaryUnderAqi: string };
  forecastExtras: Record<string, unknown>;
}

export interface PredictedAqi {
  aqi: number;
  quote: string;
  metrics: { pm25: string; o3: string; uv: string };
  safetyRangeValue: number;
  source: 'model' | 'heuristic';
  modelVersion?: string;
  nextHour?: { pm25: number; pm10: number; no2: number; aqi: number; category: string };
  model?: { nearestCity: string; distanceKm: number; asof: string };
}

export interface TripSummary {
  id: string;
  tripName?: string;
  destination: string;
  startDate?: string;
  endDate?: string;
  status: string;
}

export interface TripDetail extends TripSummary {
  originLabel?: string;
  transportMode?: string;
  timeline?: unknown[];
  airWindowInsight?: unknown;
  guidance?: unknown;
}

export interface SavedLocation {
  id: string;
  label: string;
  name: string;
  lat: number;
  lon: number;
  icon?: string;
  isPrimary?: boolean;
}

export interface ArchiveSummary {
  totalDistanceKm: number;
  avgAqiExposure: number;
  ecoGrade: string;
}

export interface ArchiveJourney {
  id: string;
  title: string;
  date: string;
  distanceKm?: number;
}

export interface HealthPreferences {
  pollen: boolean;
  asthmaFriendly: boolean;
  uv: boolean;
  pm25: boolean;
  auraInsightEnabled: boolean;
}

export interface NotificationItem {
  id: string;
  title: string;
  body: string;
  createdAt: string;
  read: boolean;
}
