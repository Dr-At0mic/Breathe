import {
  Injectable,
  Logger,
  NotFoundException,
  ConflictException,
  BadRequestException,
  OnModuleInit,
} from '@nestjs/common';
import { Inject } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { SavedLocation } from '../../shared/entities/saved-location.entity';
import { CoordinatePlaceLookup } from '../../shared/entities/coordinate-place-lookup.entity';
import { GeocodingAdapter, PlaceResult } from '../../shared/adapters/geocoding.adapter';
import {
  AirQualityAdapter,
  AirQualityCurrent,
} from '../../shared/adapters/air-quality.adapter';
import { WeatherAdapter } from '../../shared/adapters/weather.adapter';
import { GEOCODING, AIR_QUALITY, WEATHER } from '../../shared/adapters/adapters.module';
import { coordKeys } from '../../shared/utils/coord-keys';
import { InsightsService } from '../../shared/insights/insights.service';

const SAVED_LABEL_PRETTY: Record<string, string> = {
  home: 'Home',
  work: 'Work',
  gym: 'Gym',
  family: 'Family',
  custom: '',
};

@Injectable()
export class LocationService implements OnModuleInit {
  private readonly logger = new Logger(LocationService.name);

  constructor(
    @InjectRepository(SavedLocation)
    private savedRepo: Repository<SavedLocation>,
    @InjectRepository(CoordinatePlaceLookup)
    private lookupRepo: Repository<CoordinatePlaceLookup>,
    @Inject(GEOCODING)
    private geocoding: GeocodingAdapter,
    @Inject(AIR_QUALITY)
    private airQuality: AirQualityAdapter,
    @Inject(WEATHER)
    private weather: WeatherAdapter,
    private insights: InsightsService,
  ) {}

  async onModuleInit(): Promise<void> {
    try {
      await this.savedRepo.query(`
        UPDATE saved_locations
        SET "latKey" = ROUND(CAST(lat AS numeric), 5)::float8,
            "lonKey" = ROUND(CAST(lon AS numeric), 5)::float8
        WHERE "latKey" IS NULL OR "lonKey" IS NULL
      `);
    } catch {
      // table/columns not ready yet on first boot
    }
  }

  async getCurrent(
    userId: string,
    lat?: number,
    lon?: number,
    useDeviceLocation?: boolean,
  ) {
    if (lat != null && lon != null) {
      return this.resolveDeviceLocation(userId, lat, lon);
    }
    const primary = await this.savedRepo.findOne({
      where: { userId, isPrimary: true },
    });
    if (primary) {
      const aq = await this.airQuality.getCurrent(primary.lat, primary.lon);
      return {
        label: this.savedNavLabel(primary),
        placeId: primary.placeId,
        lat: primary.lat,
        lon: primary.lon,
        address: primary.address,
      };
    }
    return {
      label: 'Unknown',
      placeId: '',
      lat: 0,
      lon: 0,
      address: '',
    };
  }

  private async resolveDeviceLocation(userId: string, lat: number, lon: number) {
    const { latKey, lonKey } = coordKeys(lat, lon);

    const saved = await this.findSavedAt(userId, latKey, lonKey);
    if (saved) {
      return {
        label: this.savedNavLabel(saved),
        placeId: saved.placeId,
        lat,
        lon,
        address: saved.address,
        source: 'saved' as const,
      };
    }

    const cached = await this.lookupRepo.findOne({
      where: { latKey, lonKey },
    });
    if (cached?.displayName && !this.isGenericCoordinateLabel(cached.displayName)) {
      return {
        label: cached.displayName,
        placeId: cached.placeId ?? `rev-${latKey}-${lonKey}`,
        lat,
        lon,
        address: cached.address ?? '',
        source: 'lookup' as const,
      };
    }

    const place = await this.geocoding.reverseGeocode(lat, lon);
    await this.ensureLookupFromPlace(latKey, lonKey, place);

    const label =
      place?.displayName && !this.isGenericCoordinateLabel(place.displayName)
        ? place.displayName
        : cached?.displayName && cached.displayName.length > 0
          ? cached.displayName
          : place?.displayName ?? `Location (${lat}, ${lon})`;

    return {
      label,
      placeId: place?.placeId ?? cached?.placeId ?? `rev-${lat}-${lon}`,
      lat,
      lon,
      address: place?.address ?? cached?.address ?? '',
      source: 'geocode' as const,
    };
  }

  private isGenericCoordinateLabel(s: string): boolean {
    const t = s.trim();
    return t.startsWith('Location (') || /^Location\s*\(\s*[\d.-]+/.test(t);
  }

  private savedNavLabel(loc: SavedLocation): string {
    const tag = SAVED_LABEL_PRETTY[loc.label] ?? '';
    if (tag && loc.label !== 'custom') {
      return `${tag} · ${loc.title}`;
    }
    return loc.title;
  }

  private async findSavedAt(
    userId: string,
    latKey: number,
    lonKey: number,
  ): Promise<SavedLocation | null> {
    let hit = await this.savedRepo.findOne({
      where: { userId, latKey, lonKey },
    });
    if (hit) return hit;
    return this.savedRepo
      .createQueryBuilder('loc')
      .where('loc.userId = :userId', { userId })
      .andWhere('ROUND(loc.lat::numeric, 5) = :latK', { latK: latKey })
      .andWhere('ROUND(loc.lon::numeric, 5) = :lonK', { lonK: lonKey })
      .getOne();
  }

  /** Another saved row (not `excludeId`) already occupying these coord keys. */
  private async findOtherSavedAtCoords(
    userId: string,
    latKey: number,
    lonKey: number,
    excludeId: string,
  ): Promise<SavedLocation | null> {
    const hit = await this.findSavedAt(userId, latKey, lonKey);
    if (!hit || hit.id === excludeId) return null;
    return hit;
  }

  private async ensureLookupFromPlace(
    latKey: number,
    lonKey: number,
    place: PlaceResult | null,
  ): Promise<void> {
    const displayName = place?.displayName?.trim() ?? '';
    const address = place?.address?.trim() ?? '';
    const placeId = place?.placeId ?? null;
    if (!displayName || this.isGenericCoordinateLabel(displayName)) return;

    const existing = await this.lookupRepo.findOne({ where: { latKey, lonKey } });
    if (
      existing &&
      !this.isGenericCoordinateLabel(existing.displayName) &&
      this.isGenericCoordinateLabel(displayName)
    ) {
      return;
    }

    await this.lookupRepo.upsert(
      {
        latKey,
        lonKey,
        displayName,
        address,
        placeId,
      },
      ['latKey', 'lonKey'],
    );
  }

  async search(q: string, limit = 10, types?: string) {
    const results = await this.geocoding.search(q, limit, types);
    return { results };
  }

  async getPlaceDetails(placeId: string) {
    const place = await this.geocoding.getPlaceDetails(placeId);
    if (!place) throw new NotFoundException('Place not found');
    return place;
  }

  async listSaved(
    userId: string,
    search?: string,
    label?: string,
  ) {
    const qb = this.savedRepo
      .createQueryBuilder('loc')
      .where('loc.userId = :userId', { userId });
    if (search) {
      qb.andWhere(
        '(loc.title LIKE :search OR loc.address LIKE :search)',
        { search: `%${search}%` },
      );
    }
    if (label) {
      qb.andWhere('loc.label = :label', { label });
    }
    qb.orderBy('loc.isPrimary', 'DESC').addOrderBy('loc.title', 'ASC');
    let locations = await qb.getMany();

    if (locations.length > 0 && !locations.some((l) => l.isPrimary)) {
      locations[0].isPrimary = true;
      await this.savedRepo.save(locations[0]);
    }

    const withAqi = await Promise.all(
      locations.map(async (loc) => {
        const aq = await this.safeGetCurrentForSaved(
          loc.lat,
          loc.lon,
          'listSaved',
        );
        const aqiLevel =
          aq.aqi < 0
            ? 'Unavailable'
            : aq.aqi <= 50
              ? 'Good'
              : aq.aqi <= 100
                ? 'Moderate'
                : aq.aqi <= 150
                  ? 'Unhealthy for Sensitive'
                  : 'Unhealthy';
        const labelMap: Record<string, string> = {
          home: 'PRIMARY RESIDENCE',
          work: 'WORKPLACE',
          gym: 'GYM',
          family: 'FAMILY',
          custom: 'CUSTOM',
        };
        return {
          id: loc.id,
          title: loc.title,
          address: loc.address,
          label: labelMap[loc.label] ?? loc.label.toUpperCase(),
          icon: loc.icon,
          aqi: aq.aqi,
          aqiStatus: aqiLevel,
          isPrimary: loc.isPrimary,
        };
      }),
    );

    const withKnownAqi = withAqi.filter((row) => row.aqi >= 0);
    const cleanest =
      withKnownAqi.length > 0
        ? withKnownAqi.reduce((a, b) => (a.aqi < b.aqi ? a : b))
        : null;

    return {
      locations: withAqi,
      cleanestToday: cleanest
        ? {
            locationId: cleanest.id,
            title: cleanest.title,
            message: `Your ${cleanest.title.toLowerCase()} has the best air quality among all saved spots.`,
          }
        : undefined,
      activeZonesCount: withAqi.length,
    };
  }

  /**
   * Returns placeholder current air quality when Open-Meteo (or upstream) is unreachable
   * so list/detail endpoints still respond.
   */
  private unavailableAirQualityCurrent(): AirQualityCurrent {
    return {
      aqi: -1,
      aqiLevel: 'Unavailable',
      narrative: 'Air quality could not be refreshed. Try again in a moment.',
      metrics: {},
      updatedAt: new Date().toISOString(),
    };
  }

  private async safeGetCurrentForSaved(
    lat: number,
    lon: number,
    context: string,
  ): Promise<AirQualityCurrent> {
    try {
      return await this.airQuality.getCurrent(lat, lon);
    } catch (e) {
      this.logger.warn(
        `${context}: air quality fetch failed (${lat},${lon}): ${(e as Error).message}`,
      );
      return this.unavailableAirQualityCurrent();
    }
  }

  async addSaved(
    userId: string,
    dto: {
      address: string;
      displayName: string;
      label: string;
      placeId: string;
      lat: number;
      lon: number;
    },
  ) {
    const { latKey, lonKey } = coordKeys(dto.lat, dto.lon);
    const dup = await this.findSavedAt(userId, latKey, lonKey);
    if (dup) {
      throw new ConflictException(
        'You already have a saved location at these coordinates. Edit or remove the existing one.',
      );
    }

    const existingCount = await this.savedRepo.count({ where: { userId } });

    const iconMap: Record<string, string> = {
      home: 'home',
      work: 'work',
      gym: 'fitness_center',
      family: 'favorite',
      custom: 'favorite',
    };
    const loc = this.savedRepo.create({
      userId,
      title: dto.displayName,
      address: dto.address,
      label: dto.label as any,
      icon: (iconMap[dto.label] || 'favorite') as any,
      placeId: dto.placeId,
      lat: dto.lat,
      lon: dto.lon,
      isPrimary: existingCount === 0,
    });
    await this.savedRepo.save(loc);
    return loc;
  }

  async getSavedDetail(userId: string, id: string) {
    const loc = await this.savedRepo.findOne({
      where: { id, userId },
    });
    if (!loc) throw new NotFoundException('Location not found');
    const aq = await this.safeGetCurrentForSaved(
      loc.lat,
      loc.lon,
      'getSavedDetail',
    );
    let hourly: { slots: { label: string; aqi: number }[] } = { slots: [] };
    try {
      hourly = await this.airQuality.getHourlyForecast(loc.lat, loc.lon, 24);
    } catch (e) {
      this.logger.warn(
        `getSavedDetail: hourly forecast failed (${loc.lat},${loc.lon}): ${(e as Error).message}`,
      );
    }

    /** RH from air-quality payload (stub); Open-Meteo air has no humidity—prefer weather API. */
    let humidityPct = aq.metrics.humidity?.value;
    try {
      const wx = await this.weather.getSnapshot(loc.lat, loc.lon, 'metric');
      const h = wx.humidity?.value;
      if (h != null && !Number.isNaN(Number(h))) {
        humidityPct = h;
      }
    } catch (e) {
      this.logger.warn(
        `getSavedDetail: weather snapshot failed (${loc.lat},${loc.lon}): ${(e as Error).message}`,
      );
    }

    const pm25v = aq.metrics.pm25?.value;
    const co2v = aq.metrics.co2?.value;
    const hasPm25 = pm25v != null && !Number.isNaN(Number(pm25v));
    const hasCo2 = co2v != null && co2v > 0 && !Number.isNaN(Number(co2v));
    const hasHum = humidityPct != null && !Number.isNaN(Number(humidityPct));

    return {
      ...loc,
      aqi: aq.aqi,
      aqiStatus: aq.aqiLevel,
      airComposition: {
        pm25: {
          value: hasPm25 ? `${Number(Number(pm25v).toFixed(1))} µg/m³` : 'N/A',
          progress: this.airCompositionPm25Progress(
            hasPm25 ? Number(pm25v) : undefined,
          ),
        },
        co2: {
          value: hasCo2 ? `${Math.round(Number(co2v))} ppm` : 'N/A',
          progress: this.airCompositionCo2Progress(
            hasCo2 ? Number(co2v) : undefined,
          ),
        },
        humidity: {
          value: hasHum ? `${Math.round(Number(humidityPct))}%` : 'N/A',
          progress: hasHum
            ? Math.min(1, Math.max(0, Number(humidityPct) / 100))
            : 0,
        },
      },
      insightTiles: await this.insights.savedLocationInsightTiles({
        userId,
        locationId: id,
        title: loc.title,
        address: loc.address,
        lat: loc.lat,
        lon: loc.lon,
        aqi: aq.aqi,
        aqiLevel: aq.aqiLevel,
        pm25: hasPm25 ? Number(pm25v) : undefined,
        humidityPct: hasHum ? Number(humidityPct) : null,
        co2Ppm: hasCo2 ? Number(co2v) : null,
      }),
      forecast24h: hourly.slots.slice(0, 12).map((s) => ({
        time: s.label,
        aqi: s.aqi,
        progress: s.aqi / 100,
        isGood: s.aqi <= 50,
      })),
    };
  }

  async updateSaved(
    userId: string,
    id: string,
    dto: {
      displayName?: string;
      icon?: string;
      label?: string;
      lat?: number;
      lon?: number;
      address?: string;
      placeId?: string;
    },
  ) {
    const hasLat = dto.lat != null && !Number.isNaN(Number(dto.lat));
    const hasLon = dto.lon != null && !Number.isNaN(Number(dto.lon));
    if (hasLat !== hasLon) {
      throw new BadRequestException('lat and lon must be sent together');
    }

    const loc = await this.savedRepo.findOne({
      where: { id, userId },
    });
    if (!loc) throw new NotFoundException('Location not found');
    if (dto.displayName != null) loc.title = dto.displayName;
    if (dto.icon != null) loc.icon = dto.icon as any;
    if (dto.label != null) loc.label = dto.label as any;

    if (hasLat && hasLon) {
      const lat = Number(dto.lat);
      const lon = Number(dto.lon);
      const { latKey, lonKey } = coordKeys(lat, lon);
      const other = await this.findOtherSavedAtCoords(userId, latKey, lonKey, id);
      if (other) {
        throw new ConflictException(
          'You already have a saved location at these coordinates. Edit or remove the existing one.',
        );
      }
      loc.lat = lat;
      loc.lon = lon;
    }
    if (dto.address != null) loc.address = dto.address;
    if (dto.placeId != null) loc.placeId = dto.placeId;

    await this.savedRepo.save(loc);
    return loc;
  }

  async deleteSaved(userId: string, id: string) {
    const loc = await this.savedRepo.findOne({ where: { id, userId } });
    if (!loc) throw new NotFoundException('Location not found');
    const wasPrimary = loc.isPrimary;
    await this.savedRepo.delete({ id, userId });
    if (wasPrimary) {
      const next = await this.savedRepo.findOne({
        where: { userId },
        order: { title: 'ASC' },
      });
      if (next) {
        next.isPrimary = true;
        await this.savedRepo.save(next);
      }
    }
    return { message: 'Deleted' };
  }

  async setPrimary(userId: string, id: string) {
    await this.savedRepo.update(
      { userId },
      { isPrimary: false },
    );
    const loc = await this.savedRepo.findOne({
      where: { id, userId },
    });
    if (!loc) throw new NotFoundException('Location not found');
    loc.isPrimary = true;
    await this.savedRepo.save(loc);
    return { message: 'Primary location set' };
  }

  /** Normalize PM2.5 (µg/m³) to ~0–1 for UI bar; ~100 aligns with unhealthy range. */
  private airCompositionPm25Progress(pm25: number | undefined): number {
    if (pm25 == null || Number.isNaN(pm25)) return 0;
    return Math.min(1, Math.max(0, pm25 / 100));
  }

  /** Outdoor CO₂: baseline ~400 ppm; scale toward elevated indoor-like levels for bar only. */
  private airCompositionCo2Progress(co2: number | undefined): number {
    if (co2 == null || co2 <= 0 || Number.isNaN(co2)) return 0;
    return Math.min(1, Math.max(0, (co2 - 380) / 250));
  }
}
