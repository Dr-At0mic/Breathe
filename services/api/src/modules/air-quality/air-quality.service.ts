import { Injectable, Inject, BadRequestException, Logger } from '@nestjs/common';
import { AirQualityAdapter, AirQualityMetrics } from '../../shared/adapters/air-quality.adapter';
import { GeocodingAdapter } from '../../shared/adapters/geocoding.adapter';
import { WeatherAdapter, WeatherSnapshot } from '../../shared/adapters/weather.adapter';
import { GEOCODING, AIR_QUALITY, WEATHER } from '../../shared/adapters/adapters.module';
import { InsightsService } from '../../shared/insights/insights.service';
import { UserService } from '../user/user.service';
import { PredictionService } from './prediction/prediction.service';
import { pm25ToUsAqi, recommendationForAqi } from './prediction/aqi.util';

const EARTH_RADIUS_KM = 6371;

export type CurrentAirPayload = {
  aqi: number;
  aqiLevel: string;
  narrative: string;
  metrics: AirQualityMetrics;
  weather: WeatherSnapshot | null;
  insights: { summary: string; tips: string[]; source: string };
  updatedAt: string;
};

@Injectable()
export class AirQualityService {
  private readonly logger = new Logger(AirQualityService.name);

  constructor(
    @Inject(AIR_QUALITY)
    private aq: AirQualityAdapter,
    @Inject(GEOCODING)
    private geocoding: GeocodingAdapter,
    @Inject(WEATHER)
    private weather: WeatherAdapter,
    private insights: InsightsService,
    private userService: UserService,
    private prediction: PredictionService,
  ) {}

  private async resolveCoords(
    lat?: number,
    lon?: number,
    placeId?: string,
  ): Promise<{ lat: number; lon: number }> {
    if (lat != null && lon != null) return { lat, lon };
    if (placeId) {
      const place = await this.geocoding.getPlaceDetails(placeId);
      if (!place) throw new BadRequestException('Place not found');
      return { lat: place.lat, lon: place.lon };
    }
    throw new BadRequestException('Provide lat/lon or placeId');
  }

  private mergeWeatherIntoMetrics(
    aqMetrics: AirQualityMetrics,
    wx?: WeatherSnapshot,
  ): AirQualityMetrics {
    if (!wx) return { ...aqMetrics };
    const m = { ...aqMetrics };
    if (wx.temperature) m.temperature = wx.temperature;
    if (wx.humidity) m.humidity = wx.humidity;
    if (wx.windSpeed) m.windSpeed = wx.windSpeed;
    if (wx.windDirectionDegrees) {
      m.windDirectionDegrees = wx.windDirectionDegrees;
    }
    return m;
  }

  /** AQ + weather merge only (no LLM) — used internally to avoid duplicate insight calls. */
  private async loadCurrentEnv(
    lat?: number,
    lon?: number,
    placeId?: string,
    units = 'metric',
  ) {
    const { lat: l, lon: lo } = await this.resolveCoords(lat, lon, placeId);
    const [aq, wx] = await Promise.all([
      this.aq.getCurrent(l, lo, units),
      this.weather.getSnapshot(l, lo, units).catch(() => undefined as undefined),
    ]);
    const weather = wx ?? undefined;
    const metrics = this.mergeWeatherIntoMetrics(aq.metrics, weather);
    return { l, lo, aq, weather, metrics };
  }

  /**
   * Single env load + one insights/LLM pass. Used by `getCurrent`, `getHomeBundle`, and recommendations.
   *
   * @param healthPrefs - When set (e.g. from `getRecommendations`), avoids a second DB read for Aura flag.
   */
  private async buildCurrentPayload(
    lat?: number,
    lon?: number,
    placeId?: string,
    units = 'metric',
    userId?: string,
    healthPrefs?: { auraInsightEnabled: boolean } | null,
  ): Promise<CurrentAirPayload> {
    const { l, lo, aq, weather, metrics } = await this.loadCurrentEnv(
      lat,
      lon,
      placeId,
      units,
    );
    let auraInsightEnabled: boolean | undefined;
    if (healthPrefs != null) {
      auraInsightEnabled = healthPrefs.auraInsightEnabled;
    } else if (userId) {
      const p = await this.userService.getHealthPreferences(userId);
      auraInsightEnabled = p.auraInsightEnabled;
    }
    const insights = await this.insights.enrichAirQualityContext(
      {
        lat: l,
        lon: lo,
        aqi: aq.aqi,
        aqiLevel: aq.aqiLevel,
        narrative: aq.narrative,
        metrics,
        weather,
      },
      { auraInsightEnabled },
    );
    return {
      aqi: aq.aqi,
      aqiLevel: aq.aqiLevel,
      narrative: aq.narrative,
      metrics,
      weather: weather ?? null,
      insights: {
        summary: insights.summary,
        tips: insights.tips,
        source: insights.source,
      },
      updatedAt: aq.updatedAt,
    };
  }

  async getCurrent(
    lat?: number,
    lon?: number,
    placeId?: string,
    units = 'metric',
    userId?: string,
    healthPrefs?: { auraInsightEnabled: boolean } | null,
  ) {
    return this.buildCurrentPayload(
      lat,
      lon,
      placeId,
      units,
      userId,
      healthPrefs,
    );
  }

  private clipWords(text: string, maxWords: number): string {
    const t = text.trim();
    if (!t) return '';
    const parts = t.split(/\s+/).filter(Boolean);
    if (parts.length <= maxWords) return t;
    return `${parts.slice(0, maxWords).join(' ')}…`;
  }

  private wordLimitEnv(key: string, fallback: number): number {
    const n = parseInt(process.env[key] || String(fallback), 10);
    return Number.isFinite(n) && n > 0 ? n : fallback;
  }

  private buildRecommendationsBody(
    current: CurrentAirPayload,
    prefs: {
      pollen: boolean;
      asthmaFriendly: boolean;
      uv: boolean;
      pm25: boolean;
      auraInsightEnabled: boolean;
    } | null,
  ) {
    const ins = current.insights;
    const tips = ins.tips;
    const extraItems: {
      icon: string;
      title: string;
      description: string;
    }[] = [];
    if (prefs) {
      if (prefs.asthmaFriendly && current.aqi > 50) {
        extraItems.push({
          icon: 'lungs',
          title: 'Asthma sensitivity',
          description:
            'AQI is elevated — consider shorter outdoor sessions and keep your reliever available.',
        });
      }
      if (prefs.pollen && current.aqi > 75) {
        extraItems.push({
          icon: 'pollen',
          title: 'Particles & allergies',
          description:
            'Combined pollution can irritate airways; closing windows during peaks may help.',
        });
      }
      if (prefs.uv && current.aqi > 100) {
        extraItems.push({
          icon: 'sun',
          title: 'UV + air quality',
          description:
            'Poor air quality and sun exposure can compound strain — seek shade and hydrate.',
        });
      }
    }
    const tipItems = tips.map((description, i) => ({
      icon: 'masks',
      title: `Tip ${i + 1}`,
      description,
    }));
    const items = [...extraItems, ...tipItems];
    const title =
      this.clipWords(
        ins.summary.slice(0, 200),
        this.wordLimitEnv('HEALTH_REC_TITLE_MAX_WORDS', 14),
      ) || 'Air quality tips';
    const bodySource = ins.summary || current.narrative;
    const body = this.clipWords(
      bodySource,
      this.wordLimitEnv('HEALTH_REC_BODY_MAX_WORDS', 55),
    );

    const structured = {
      sectionLabel: 'HEALTH RECOMMENDATION',
      header: this.clipWords(
        title,
        this.wordLimitEnv('HEALTH_REC_CARD_HEADER_MAX_WORDS', 12),
      ),
      content: body,
      items: items.map((it) => ({
        icon: it.icon,
        header: this.clipWords(
          it.title,
          this.wordLimitEnv('HEALTH_REC_ITEM_HEADER_MAX_WORDS', 10),
        ),
        content: this.clipWords(
          it.description,
          this.wordLimitEnv('HEALTH_REC_ITEM_BODY_MAX_WORDS', 45),
        ),
      })),
    };

    return {
      title,
      body,
      imageUrl:
        'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=800&q=80',
      items,
      structured,
      insightsSource: ins.source,
      personalization: {
        applied: extraItems.length > 0,
        source:
          'Health profile from GET /users/me/health-preferences; extra items only when AQI crosses relevance thresholds.',
      },
    };
  }

  /** One HTTP round-trip for home: current + forecasts + recommendations + forecast-insights extras. */
  async getHomeBundle(
    lat?: number,
    lon?: number,
    placeId?: string,
    units = 'metric',
    userId?: string,
  ) {
    const prefs = userId
      ? await this.userService.getHealthPreferences(userId)
      : null;
    const current = await this.buildCurrentPayload(
      lat,
      lon,
      placeId,
      units,
      userId,
      prefs,
    );
    const { lat: l, lon: lo } = await this.resolveCoords(lat, lon, placeId);
    const today = new Date();
    const end = new Date(today);
    end.setDate(end.getDate() + 6);
    const startDate = today.toISOString().slice(0, 10);
    const endDate = end.toISOString().slice(0, 10);

    const [hourlyR, dailyR, regionalR, peaksR] = await Promise.allSettled([
      this.aq.getHourlyForecast(l, lo, 24),
      this.aq.getDailyForecast(l, lo, startDate, endDate),
      this.getRegionalComparison(lat, lon, placeId),
      this.getPeaks(lat, lon, placeId),
    ]);

    const hourly =
      hourlyR.status === 'fulfilled' ? hourlyR.value : { slots: [] as const };
    const daily =
      dailyR.status === 'fulfilled'
        ? dailyR.value
        : { days: [] as const, startDate, endDate };
    const regional =
      regionalR.status === 'fulfilled' ? regionalR.value : null;
    const peaks = peaksR.status === 'fulfilled' ? peaksR.value : null;

    const recommendations = this.buildRecommendationsBody(current, prefs);
    const summarySource =
      current.insights.summary?.trim() || current.narrative || '';
    const homeCopy = {
      summaryUnderAqi: this.clipWords(
        summarySource,
        this.wordLimitEnv('HOME_SUMMARY_UNDER_AQI_MAX_WORDS', 42),
      ),
    };

    return {
      current,
      hourly,
      daily,
      recommendations,
      homeCopy,
      forecastExtras: {
        regionalComparison: regional,
        peaks,
      },
    };
  }

  /** Single request for regional comparison + peak bands (forecast insights refresh). */
  async getForecastExtras(lat?: number, lon?: number, placeId?: string) {
    const [regionalR, peaksR] = await Promise.allSettled([
      this.getRegionalComparison(lat, lon, placeId),
      this.getPeaks(lat, lon, placeId),
    ]);
    return {
      regionalComparison:
        regionalR.status === 'fulfilled' ? regionalR.value : null,
      peaks: peaksR.status === 'fulfilled' ? peaksR.value : null,
    };
  }

  async getHourlyForecast(
    lat?: number,
    lon?: number,
    placeId?: string,
    hours = 24,
  ) {
    const { lat: l, lon: lo } = await this.resolveCoords(lat, lon, placeId);
    return this.aq.getHourlyForecast(l, lo, hours);
  }

  async getDailyForecast(
    lat?: number,
    lon?: number,
    placeId?: string,
    startDate?: string,
    endDate?: string,
  ) {
    const { lat: l, lon: lo } = await this.resolveCoords(lat, lon, placeId);
    if (!startDate || !endDate) {
      const s = new Date();
      const e = new Date(s);
      e.setDate(e.getDate() + 6);
      startDate = s.toISOString().slice(0, 10);
      endDate = e.toISOString().slice(0, 10);
    }
    return this.aq.getDailyForecast(l, lo, startDate, endDate);
  }

  async getHistorical(
    lat?: number,
    lon?: number,
    placeId?: string,
    startDate?: string,
    endDate?: string,
    granularity = 'day',
  ) {
    const { lat: l, lon: lo } = await this.resolveCoords(lat, lon, placeId);
    if (!startDate || !endDate) {
      const e = new Date();
      const s = new Date(e);
      s.setDate(s.getDate() - 30);
      startDate = s.toISOString().slice(0, 10);
      endDate = e.toISOString().slice(0, 10);
    }
    return this.aq.getHistorical(l, lo, startDate, endDate, granularity);
  }

  async getPredicted(
    lat?: number,
    lon?: number,
    placeId?: string,
    startDate?: string,
    endDate?: string,
  ) {
    // Primary path: ML model forecast (GCN-TransGRU student via model-serving).
    if (this.prediction.enabled()) {
      try {
        const { lat: l, lon: lo } = await this.resolveCoords(lat, lon, placeId);
        const nearest = await this.prediction.getNearestForecast(l, lo);
        if (nearest) {
          const pm25 = nearest.city.pm25;
          const aqi = pm25ToUsAqi(pm25);
          return {
            aqi,
            quote: recommendationForAqi(aqi),
            metrics: {
              pm25: String(Math.round(pm25)),
              o3: '08',
              uv: aqi <= 50 ? 'Low' : aqi <= 100 ? 'Moderate' : 'High',
            },
            safetyRangeValue: aqi / 100,
            source: 'model',
            modelVersion: nearest.modelVersion,
            nextHour: {
              pm25: Math.round(nearest.city.pm25 * 100) / 100,
              pm10: Math.round(nearest.city.pm10 * 100) / 100,
              no2: Math.round(nearest.city.no2 * 100) / 100,
              aqi: nearest.city.us_aqi,
              category: nearest.city.category,
            },
            model: {
              nearestCity: nearest.city.city,
              distanceKm: nearest.distanceKm,
              asof: nearest.asof,
            },
          };
        }
      } catch (e) {
        this.logger.warn(
          `ML forecast unavailable, falling back to heuristic: ${
            e instanceof Error ? e.message : String(e)
          }`,
        );
      }
    }

    // Fallback: historical-average heuristic.
    const hist = await this.getHistorical(
      lat,
      lon,
      placeId,
      startDate,
      endDate,
      'day',
    );
    const avg = hist.averageAqi;
    return {
      aqi: avg,
      quote: hist.recommendation ?? 'Conditions look favorable for outdoor activities.',
      metrics: {
        pm25: String(Math.round((avg / 100) * 30)),
        o3: '08',
        uv: avg <= 50 ? 'Low' : avg <= 100 ? 'Moderate' : 'High',
      },
      safetyRangeValue: avg / 100,
      source: 'heuristic',
    };
  }

  async getRecommendations(
    lat?: number,
    lon?: number,
    placeId?: string,
    userId?: string,
  ) {
    const prefs = userId
      ? await this.userService.getHealthPreferences(userId)
      : null;
    const current = await this.buildCurrentPayload(
      lat,
      lon,
      placeId,
      'metric',
      userId,
      prefs,
    );
    return this.buildRecommendationsBody(current, prefs);
  }

  /** Nearby points within radius for Forecast Insights “regional comparison”. */
  async getRegionalComparison(
    lat?: number,
    lon?: number,
    placeId?: string,
    radiusKm = 25,
    limit = 3,
  ) {
    const { lat: refLat, lon: refLon } = await this.resolveCoords(
      lat,
      lon,
      placeId,
    );
    const cap = Math.min(Math.max(limit, 1), 6);
    const rMax = Math.min(Math.max(radiusKm, 5), 100);
    const [refAq, refPlace] = await Promise.all([
      this.aq.getCurrent(refLat, refLon),
      this.geocoding.reverseGeocode(refLat, refLon),
    ]);
    const reference = {
      label: refPlace?.displayName ?? 'Current location',
      aqi: refAq.aqi,
      aqiLevel: refAq.aqiLevel,
    };
    const bearings = [38, 152, 274].slice(0, cap);
    const distKm = Math.min(14, rMax * 0.45);
    const peerResults = await Promise.all(
      bearings.map(async (bearing) => {
        const p = this.destinationPoint(refLat, refLon, distKm, bearing);
        const d = this.haversineKm(refLat, refLon, p.lat, p.lon);
        if (d > rMax) return null;
        const [aq, place] = await Promise.all([
          this.aq.getCurrent(p.lat, p.lon),
          this.geocoding.reverseGeocode(p.lat, p.lon),
        ]);
        return {
          label:
            place?.displayName ?? `Nearby area (~${Math.round(d)} km)`,
          distanceKm: Math.round(d * 10) / 10,
          aqi: aq.aqi,
          aqiLevel: aq.aqiLevel,
        };
      }),
    );
    const peers = peerResults.filter(
      (x): x is NonNullable<typeof x> => x != null,
    );
    peers.sort((a, b) => a.distanceKm - b.distanceKm);
    return {
      reference,
      peers: peers.slice(0, cap),
      radiusKm: rMax,
    };
  }

  /**
   * Peak pollution windows from aggregated hourly forecast (quick V1 — not climatology).
   */
  async getPeaks(
    lat?: number,
    lon?: number,
    placeId?: string,
    windowDays = 14,
  ) {
    const { lat: l, lon: lo } = await this.resolveCoords(lat, lon, placeId);
    const days = Math.min(Math.max(windowDays, 1), 16);
    const hours = days * 24;
    const { slots } = await this.aq.getHourlyForecast(l, lo, hours);
    const maxAqi = Math.max(1, ...slots.map((s) => s.aqi));
    const bandDefs: {
      id: string;
      label: string;
      hours: number[];
      typicalLocalTime: string;
    }[] = [
      {
        id: 'morning_rush',
        label: 'Morning Rush',
        hours: [6, 7, 8, 9],
        typicalLocalTime: '08:00',
      },
      {
        id: 'midday',
        label: 'Midday',
        hours: [11, 12, 13, 14, 15],
        typicalLocalTime: '13:00',
      },
      {
        id: 'evening_rush',
        label: 'Evening Rush',
        hours: [17, 18, 19, 20],
        typicalLocalTime: '18:00',
      },
    ];
    const windows = bandDefs.map((band) => {
      const inBand = slots.filter((s) =>
        band.hours.includes(new Date(s.time).getHours()),
      );
      const avg = inBand.length
        ? inBand.reduce((a, s) => a + s.aqi, 0) / inBand.length
        : maxAqi * 0.45;
      const relativeIntensity = Math.min(1, avg / maxAqi);
      const note = this.peakWindowNote(band.id, relativeIntensity);
      return {
        id: band.id,
        label: band.label,
        typicalLocalTime: band.typicalLocalTime,
        relativeIntensity: Math.round(relativeIntensity * 100) / 100,
        note,
      };
    });
    return {
      windows,
      windowDays: days,
      methodology:
        'Hourly forecast bands; intensities are relative to the max AQI in the sampled window.',
    };
  }

  private peakWindowNote(bandId: string, intensity: number): string {
    const hi = intensity >= 0.75;
    if (bandId === 'morning_rush') {
      return hi
        ? 'Avoid heavy cardio around 7–9 AM when traffic-related pollution often peaks.'
        : 'Morning levels are moderate — usual routines are fine for most people.';
    }
    if (bandId === 'midday') {
      return hi
        ? 'Midday can show buildup; sensitive groups may prefer shorter outdoor time.'
        : 'Midday air is relatively favorable in the current forecast window.';
    }
    return hi
      ? 'Evening rush often raises particulates — consider indoor alternatives for intense workouts.'
      : 'Evening pollution is modest in this forecast — typical outdoor plans are reasonable.';
  }

  private haversineKm(
    lat1: number,
    lon1: number,
    lat2: number,
    lon2: number,
  ): number {
    const toRad = (d: number) => (d * Math.PI) / 180;
    const dLat = toRad(lat2 - lat1);
    const dLon = toRad(lon2 - lon1);
    const a =
      Math.sin(dLat / 2) ** 2 +
      Math.cos(toRad(lat1)) *
        Math.cos(toRad(lat2)) *
        Math.sin(dLon / 2) ** 2;
    return 2 * EARTH_RADIUS_KM * Math.asin(Math.sqrt(Math.min(1, a)));
  }

  private destinationPoint(
    lat: number,
    lon: number,
    distanceKm: number,
    bearingDeg: number,
  ): { lat: number; lon: number } {
    const br = (bearingDeg * Math.PI) / 180;
    const lat1 = (lat * Math.PI) / 180;
    const lon1 = (lon * Math.PI) / 180;
    const dr = distanceKm / EARTH_RADIUS_KM;
    const lat2 = Math.asin(
      Math.sin(lat1) * Math.cos(dr) +
        Math.cos(lat1) * Math.sin(dr) * Math.cos(br),
    );
    const lon2 =
      lon1 +
      Math.atan2(
        Math.sin(br) * Math.sin(dr) * Math.cos(lat1),
        Math.cos(dr) - Math.sin(lat1) * Math.sin(lat2),
      );
    return { lat: (lat2 * 180) / Math.PI, lon: (lon2 * 180) / Math.PI };
  }

  async getComposition(
    lat?: number,
    lon?: number,
    placeId?: string,
  ) {
    const { metrics: m } = await this.loadCurrentEnv(lat, lon, placeId);
    return {
      pm25: {
        value: `${m.pm25?.value ?? 0} µg/m³`,
        progress: ((m.pm25?.value ?? 0) / 50) * 0.5,
      },
      co2: {
        value: `${m.co2?.value ?? 0} ppm`,
        progress: ((m.co2?.value ?? 0) / 500) * 0.5,
      },
      humidity: {
        value: `${m.humidity?.value ?? 0}%`,
        progress: (m.humidity?.value ?? 0) / 100,
      },
    };
  }
}
