import { Injectable, Logger } from '@nestjs/common';
import { createHash } from 'crypto';
import { RedisService } from '../redis/redis.service';
import type { AirQualityMetrics } from '../adapters/air-quality.adapter';
import type { WeatherSnapshot } from '../adapters/weather.adapter';

export type AirInsights = {
  summary: string;
  tips: string[];
  /** `aura_off` = user disabled Aura / AI insights in health preferences (no LLM, no LLM cache). */
  source: 'llm' | 'cache' | 'fallback' | 'aura_off';
};

type LlmJson = { summary?: string; tips?: string[] };

/** Persists last LLM output until AQI / key pollutants move beyond env thresholds. */
type MetricSnap = {
  aqi: number;
  aqiLevel: string;
  pm25: number | null;
  ozone: number | null;
  no2: number | null;
};

type LlmCacheBlobV2 = {
  summary: string;
  tips: string[];
  snap: MetricSnap;
};

type GeminiTilesBlob = {
  tiles: SavedLocationInsightTile[];
  snap: { aqi: number; aqiLevel: string; pm25: number | null };
};

/** Two actionable cards on saved-location detail — mobile maps icon + tone. */
export type SavedLocationInsightTile = {
  icon: string;
  text: string;
  /** `primary` | `secondary` | `tertiary` | `error` — UI palette on the app. */
  tone: string;
};

type GeminiTilesJson = {
  tiles?: Array<{ icon?: string; text?: string; tone?: string }>;
};

@Injectable()
export class InsightsService {
  private readonly logger = new Logger(InsightsService.name);
  private readonly cacheTtlSec: number;

  constructor(private readonly redis: RedisService) {
    const raw =
      process.env.REFRESH_IN?.trim() ||
      process.env.LLM_CACHE_TTL_SEC?.trim() ||
      '600';
    const n = parseInt(raw, 10);
    this.cacheTtlSec = Number.isFinite(n) && n > 0 ? n : 600;
  }

  private insightsCacheKeyV2(lat: number, lon: number): string {
    const geo = `${lat.toFixed(2)}:${lon.toFixed(2)}`;
    const h = createHash('sha256').update(geo).digest('hex').slice(0, 32);
    return `breathe:llm:aq:v2:${h}`;
  }

  private readMetricValue(
    metrics: AirQualityMetrics,
    key: keyof AirQualityMetrics,
  ): number | null {
    const m = metrics[key];
    if (
      m &&
      typeof m === 'object' &&
      'value' in m &&
      typeof (m as { value: unknown }).value === 'number' &&
      !Number.isNaN((m as { value: number }).value)
    ) {
      return (m as { value: number }).value;
    }
    return null;
  }

  private metricSnapFromContext(input: {
    aqi: number;
    aqiLevel: string;
    metrics: AirQualityMetrics;
  }): MetricSnap {
    return {
      aqi: input.aqi,
      aqiLevel: input.aqiLevel,
      pm25: this.readMetricValue(input.metrics, 'pm25'),
      ozone: this.readMetricValue(input.metrics, 'ozone'),
      no2: this.readMetricValue(input.metrics, 'no2'),
    };
  }

  private llmRevalidateDeltas(): {
    aqi: number;
    pm25: number;
    ozone: number;
    no2: number;
  } {
    return {
      aqi: Math.max(
        1,
        parseInt(process.env.LLM_REVALIDATE_AQI_DELTA || '8', 10) || 8,
      ),
      pm25: Math.max(
        0.5,
        parseFloat(process.env.LLM_REVALIDATE_PM25_DELTA || '3') || 3,
      ),
      ozone: Math.max(
        0.5,
        parseFloat(process.env.LLM_REVALIDATE_OZONE_DELTA || '6') || 6,
      ),
      no2: Math.max(
        0.5,
        parseFloat(process.env.LLM_REVALIDATE_NO2_DELTA || '6') || 6,
      ),
    };
  }

  /** Returns true when cached snapshot is still valid (no LLM refresh needed). */
  private snapStillValidForLlm(stored: MetricSnap, live: MetricSnap): boolean {
    if (stored.aqiLevel !== live.aqiLevel) return false;
    const d = this.llmRevalidateDeltas();
    if (Math.abs(stored.aqi - live.aqi) >= d.aqi) return false;
    const cmp = (a: number | null, b: number | null, delta: number): boolean => {
      if (a == null || b == null) return true;
      return Math.abs(a - b) < delta;
    };
    if (!cmp(stored.pm25, live.pm25, d.pm25)) return false;
    if (!cmp(stored.ozone, live.ozone, d.ozone)) return false;
    if (!cmp(stored.no2, live.no2, d.no2)) return false;
    return true;
  }

  private geminiTileDeltas(): { aqi: number; pm25: number } {
    return {
      aqi: Math.max(
        1,
        parseInt(process.env.GEMINI_REVALIDATE_AQI_DELTA || '8', 10) || 8,
      ),
      pm25: Math.max(
        0.5,
        parseFloat(process.env.GEMINI_REVALIDATE_PM25_DELTA || '3') || 3,
      ),
    };
  }

  private snapStillValidForGeminiTiles(
    stored: GeminiTilesBlob['snap'],
    live: GeminiTilesBlob['snap'],
  ): boolean {
    if (stored.aqiLevel !== live.aqiLevel) return false;
    const d = this.geminiTileDeltas();
    if (Math.abs(stored.aqi - live.aqi) >= d.aqi) return false;
    if (stored.pm25 == null || live.pm25 == null) return true;
    return Math.abs(stored.pm25 - live.pm25) < d.pm25;
  }

  private tilesCacheKeyV2(userId: string, locationId: string): string {
    const h = createHash('sha256')
      .update(`${userId}:${locationId}`)
      .digest('hex')
      .slice(0, 28);
    return `breathe:gemini:tiles:v2:${h}`;
  }

  private fallback(
    narrative: string,
    aqiLevel: string,
  ): AirInsights {
    return {
      summary: narrative,
      tips: [
        aqiLevel === 'Good' || aqiLevel === 'Moderate'
          ? 'Good day for routine outdoor activity if you feel well.'
          : 'Limit prolonged outdoor exertion if you are sensitive to air pollution.',
        'Check local advisories when AQI is elevated.',
      ],
      source: 'fallback',
    };
  }

  async enrichAirQualityContext(
    input: {
      lat: number;
      lon: number;
      aqi: number;
      aqiLevel: string;
      narrative: string;
      metrics: AirQualityMetrics;
      weather?: WeatherSnapshot;
    },
    options?: { auraInsightEnabled?: boolean },
  ): Promise<AirInsights> {
    if (options?.auraInsightEnabled === false) {
      const fb = this.fallback(input.narrative, input.aqiLevel);
      return { ...fb, source: 'aura_off' };
    }

    const apiKey = process.env.LLM_API_KEY;
    const cacheKeyV2 = this.insightsCacheKeyV2(input.lat, input.lon);
    const liveSnap = this.metricSnapFromContext(input);

    if (this.redis.enabled()) {
      const cachedV2 = await this.redis.get(cacheKeyV2);
      if (cachedV2) {
        try {
          const blob = JSON.parse(cachedV2) as LlmCacheBlobV2;
          if (
            blob.summary &&
            Array.isArray(blob.tips) &&
            blob.snap &&
            this.snapStillValidForLlm(blob.snap, liveSnap)
          ) {
            return { summary: blob.summary, tips: blob.tips, source: 'cache' };
          }
        } catch {
          /* ignore */
        }
      }
    }

    if (!apiKey) {
      return this.fallback(input.narrative, input.aqiLevel);
    }

    const payload = {
      aqi: input.aqi,
      aqiLevel: input.aqiLevel,
      baseNarrative: input.narrative,
      pollutants: input.metrics,
      weather: input.weather
        ? {
            temperature: input.weather.temperature,
            humidity: input.weather.humidity,
            windSpeed: input.weather.windSpeed,
            windDirectionDegrees: input.weather.windDirectionDegrees,
          }
        : undefined,
      approxLocation: { lat: input.lat, lon: input.lon },
    };

    const baseUrl =
      process.env.LLM_BASE_URL?.replace(/\/$/, '') ||
      'https://api.openai.com/v1';
    const model = process.env.LLM_MODEL || 'gpt-4o-mini';

    try {
      const res = await fetch(`${baseUrl}/chat/completions`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${apiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          model,
          temperature: 0.4,
          response_format: { type: 'json_object' },
          messages: [
            {
              role: 'system',
              content:
                'You are a concise environmental health assistant for a wellness app. Output ONLY valid JSON with keys: summary (one short sentence), tips (array of 2-4 short actionable strings). No medical diagnosis; avoid alarming language. Use the provided numbers only.',
            },
            {
              role: 'user',
              content: JSON.stringify(payload),
            },
          ],
        }),
      });

      if (!res.ok) {
        const t = await res.text().catch(() => '');
        this.logger.warn(`LLM HTTP ${res.status}: ${t.slice(0, 200)}`);
        return this.fallback(input.narrative, input.aqiLevel);
      }

      const body = (await res.json()) as {
        choices?: { message?: { content?: string } }[];
      };
      const raw = body.choices?.[0]?.message?.content;
      if (!raw) {
        return this.fallback(input.narrative, input.aqiLevel);
      }

      let parsed: LlmJson;
      try {
        parsed = JSON.parse(raw) as LlmJson;
      } catch {
        return this.fallback(input.narrative, input.aqiLevel);
      }

      const summary =
        typeof parsed.summary === 'string' && parsed.summary.trim()
          ? parsed.summary.trim()
          : input.narrative;
      const tips = Array.isArray(parsed.tips)
        ? parsed.tips.filter((t) => typeof t === 'string' && t.trim()).slice(0, 6)
        : [];

      const result: AirInsights = {
        summary,
        tips:
          tips.length > 0
            ? tips
            : this.fallback(input.narrative, input.aqiLevel).tips,
        source: 'llm',
      };

      if (this.redis.enabled()) {
        const blob: LlmCacheBlobV2 = {
          summary: result.summary,
          tips: result.tips,
          snap: liveSnap,
        };
        await this.redis
          .setex(cacheKeyV2, this.cacheTtlSec, JSON.stringify(blob))
          .catch(() => undefined);
      }

      return result;
    } catch (e) {
      this.logger.warn((e as Error).message);
      return this.fallback(input.narrative, input.aqiLevel);
    }
  }

  private readonly allowedInsightIcons = new Set([
    'window',
    'directions_run',
    'masks',
    'home',
    'ac_unit',
    'water_drop',
    'wb_sunny',
    'air',
    'health_and_safety',
    'fitness_center',
    'directions_walk',
    'spa',
    'local_hospital',
  ]);

  private readonly allowedInsightTones = new Set([
    'primary',
    'secondary',
    'tertiary',
    'error',
  ]);

  private defaultSavedLocationInsightTiles(): SavedLocationInsightTile[] {
    return [
      {
        icon: 'window',
        text: 'Open windows for ventilation',
        tone: 'primary',
      },
      {
        icon: 'directions_run',
        text: 'Ideal for outdoor activities',
        tone: 'secondary',
      },
    ];
  }

  private normalizeSavedLocationTiles(
    raw: GeminiTilesJson,
  ): SavedLocationInsightTile[] | null {
    const tiles = raw.tiles;
    if (!Array.isArray(tiles) || tiles.length === 0) return null;
    const out: SavedLocationInsightTile[] = [];
    for (const t of tiles) {
      if (out.length >= 2) break;
      const icon =
        typeof t.icon === 'string' ? t.icon.trim().toLowerCase() : '';
      const text = typeof t.text === 'string' ? t.text.trim() : '';
      let tone =
        typeof t.tone === 'string' ? t.tone.trim().toLowerCase() : 'primary';
      if (!this.allowedInsightIcons.has(icon)) continue;
      if (!text || text.length > 140) continue;
      if (!this.allowedInsightTones.has(tone)) tone = 'primary';
      out.push({ icon, text: text.slice(0, 120), tone });
    }
    return out.length === 2 ? out : null;
  }

  /**
   * Gemini-generated insight tiles for saved-location detail.
   * Falls back to static copy if `GEMINI_API_KEY` is unset or the call fails.
   */
  async savedLocationInsightTiles(input: {
    userId: string;
    locationId: string;
    title: string;
    address: string;
    lat: number;
    lon: number;
    aqi: number;
    aqiLevel: string;
    pm25?: number;
    humidityPct?: number | null;
    co2Ppm?: number | null;
  }): Promise<SavedLocationInsightTile[]> {
    const apiKey = process.env.GEMINI_API_KEY?.trim();
    const cacheKey = this.tilesCacheKeyV2(input.userId, input.locationId);
    const liveTileSnap: GeminiTilesBlob['snap'] = {
      aqi: input.aqi,
      aqiLevel: input.aqiLevel,
      pm25: input.pm25 ?? null,
    };

    if (this.redis.enabled()) {
      const cached = await this.redis.get(cacheKey);
      if (cached) {
        try {
          const blob = JSON.parse(cached) as GeminiTilesBlob;
          if (
            Array.isArray(blob.tiles) &&
            blob.tiles.length === 2 &&
            blob.snap &&
            blob.tiles.every(
              (x) =>
                x &&
                typeof x.icon === 'string' &&
                typeof x.text === 'string' &&
                typeof x.tone === 'string',
            ) &&
            this.snapStillValidForGeminiTiles(blob.snap, liveTileSnap)
          ) {
            return blob.tiles;
          }
        } catch {
          /* ignore */
        }
      }
    }

    if (!apiKey) {
      return this.defaultSavedLocationInsightTiles();
    }

    const model =
      process.env.GEMINI_MODEL?.trim() || 'gemini-2.0-flash';
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;

    const payloadContext = {
      placeTitle: input.title,
      address: input.address,
      coordinates: { lat: input.lat, lon: input.lon },
      aqi: input.aqi,
      aqiLevel: input.aqiLevel,
      pm25_u_g_m3: input.pm25 ?? null,
      humidity_percent: input.humidityPct ?? null,
      co2_ppm: input.co2Ppm ?? null,
    };

    const instruction = `You suggest TWO short actionable wellness tips about air and activity for one saved place.
Return ONLY valid JSON (no markdown) with this exact shape:
{"tiles":[{"icon":"string","text":"string","tone":"string"},{"icon":"string","text":"string","tone":"string"}]}

Rules:
- Exactly 2 items in "tiles", different icons.
- "text": max 100 characters each, plain language, no medical diagnosis.
- "icon" MUST be one of: window, directions_run, masks, home, ac_unit, water_drop, wb_sunny, air, health_and_safety, fitness_center, directions_walk, spa, local_hospital
- "tone" MUST be one of: primary, secondary, tertiary, error (maps to UI: primary=green accent, secondary=blue, tertiary=slate, error=red/warning).
- Choose tips appropriate to AQI level and available metrics (null = unknown).`;

    try {
      const res = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              parts: [
                {
                  text: `${instruction}\n\nContext JSON:\n${JSON.stringify(payloadContext)}`,
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.35,
            responseMimeType: 'application/json',
          },
        }),
      });

      if (!res.ok) {
        const t = await res.text().catch(() => '');
        this.logger.warn(`Gemini tiles HTTP ${res.status}: ${t.slice(0, 200)}`);
        return this.defaultSavedLocationInsightTiles();
      }

      const body = (await res.json()) as {
        candidates?: { content?: { parts?: { text?: string }[] } }[];
      };
      const rawText = body.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!rawText?.trim()) {
        return this.defaultSavedLocationInsightTiles();
      }

      let parsedJson: GeminiTilesJson;
      try {
        parsedJson = JSON.parse(rawText) as GeminiTilesJson;
      } catch {
        return this.defaultSavedLocationInsightTiles();
      }

      const normalized = this.normalizeSavedLocationTiles(parsedJson);
      const tiles = normalized ?? this.defaultSavedLocationInsightTiles();

      if (this.redis.enabled()) {
        const blob: GeminiTilesBlob = { tiles, snap: liveTileSnap };
        await this.redis
          .setex(cacheKey, this.cacheTtlSec, JSON.stringify(blob))
          .catch(() => undefined);
      }

      return tiles;
    } catch (e) {
      this.logger.warn(`Gemini tiles: ${(e as Error).message}`);
      return this.defaultSavedLocationInsightTiles();
    }
  }
}
