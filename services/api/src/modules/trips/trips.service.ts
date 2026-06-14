import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Trip } from '../../shared/entities/trip.entity';
import { SavedLocation } from '../../shared/entities/saved-location.entity';
import { Inject } from '@nestjs/common';
import { GEOCODING, AIR_QUALITY } from '../../shared/adapters/adapters.module';
import {
  GeocodingAdapter,
  PlaceResult,
} from '../../shared/adapters/geocoding.adapter';
import { AirQualityAdapter } from '../../shared/adapters/air-quality.adapter';
import { RoutingService } from '../routing/routing.service';
import { RouteAqiScoringService } from '../routing/route-aqi-scoring.service';
import { NotificationsService } from '../notifications/notifications.service';

@Injectable()
export class TripsService {
  constructor(
    @InjectRepository(Trip)
    private tripRepo: Repository<Trip>,
    @InjectRepository(SavedLocation)
    private savedRepo: Repository<SavedLocation>,
    @Inject(GEOCODING)
    private geocoding: GeocodingAdapter,
    @Inject(AIR_QUALITY)
    private airQuality: AirQualityAdapter,
    private readonly routing: RoutingService,
    private readonly routeAqiScoring: RouteAqiScoringService,
    private readonly notifications: NotificationsService,
  ) {}

  async list(userId: string, status?: 'upcoming' | 'draft', limit = 20, offset = 0) {
    const qb = this.tripRepo
      .createQueryBuilder('t')
      .where('t.userId = :userId', { userId });
    if (status) {
      qb.andWhere('t.status = :status', { status });
    }
    qb.orderBy('t.startDate', 'ASC').take(limit).skip(offset);

    if (status === 'draft') {
      const drafts = await qb.getMany();
      const withMeta = drafts.map((t) => ({
        ...t,
        dates:
          t.startDate && t.endDate
            ? `${this.fmtDate(t.startDate)} — ${this.fmtDate(t.endDate)}`
            : 'Dates not set',
        datesFinalized: !!(t.startDate && t.endDate),
        savedAt: t.savedAt,
        savedAgo: this.ago(t.savedAt),
      }));
      return { drafts: withMeta, total: drafts.length };
    }

    const upcoming = await qb.getMany();
    const enriched = await Promise.all(
      upcoming.map(async (t) => {
        let lat: number | undefined;
        let lon: number | undefined;
        if (t.placeId) {
          const p = await this.geocoding.getPlaceDetails(t.placeId);
          if (p) {
            lat = p.lat;
            lon = p.lon;
          }
        }
        let aqi: number;
        let aqiLevel: string;
        if (lat != null && lon != null) {
          const r = await this.safeGetCurrent(lat, lon);
          aqi = r.aqi;
          aqiLevel = this.bucketAqiLevel(r.aqi, r.aqiLevel);
        } else {
          aqi = 42;
          aqiLevel = 'Good';
        }
        const temp = 24;
        return {
          id: t.id,
          tripName: t.tripName,
          destination: t.destination,
          placeId: t.placeId,
          imageUrl: t.imageUrl,
          startDate: t.startDate,
          endDate: t.endDate,
          dates:
            t.startDate && t.endDate
              ? `${this.fmtDate(t.startDate!)} - ${this.fmtDate(t.endDate!)}`
              : '',
          aqi,
          aqiLevel,
          temperature: temp,
          temperatureUnit: 'C',
          weatherCondition: 'cloud',
        };
      }),
    );
    return { upcoming: enriched };
  }

  async getById(
    userId: string,
    id: string,
    opts?: { compareWithPrimarySaved?: boolean },
  ) {
    const trip = await this.tripRepo.findOne({
      where: { id, userId },
    });
    if (!trip) throw new NotFoundException('Trip not found');

    if (trip.status === 'completed' && trip.completedSnapshotAqi != null) {
      return this.buildCompletedTripResponse(trip);
    }

    let lat: number | undefined;
    let lon: number | undefined;
    if (trip.placeId) {
      const p = await this.geocoding.getPlaceDetails(trip.placeId);
      if (p) {
        lat = p.lat;
        lon = p.lon;
      }
    }

    let aqi: number;
    let aqiLevel: string;
    if (lat != null && lon != null) {
      const r = await this.safeGetCurrent(lat, lon);
      aqi = r.aqi;
      aqiLevel = this.bucketAqiLevel(r.aqi, r.aqiLevel);
    } else {
      aqi = 42;
      aqiLevel = 'Good';
    }

    const forecast =
      lat != null && lon != null && trip.startDate && trip.endDate
        ? await this.safeDailyForecast(lat, lon, trip.startDate, trip.endDate)
        : { days: [] };

    const days = forecast.days;
    const peakAqi =
      days.length > 0 ? Math.max(...days.map((d) => d.aqi)) : aqi;

    const airTimeline = days.slice(0, 14).map((d) => ({
      date: d.date,
      label: d.label,
      aqi: d.aqi,
      aqiLevel: d.aqiLevel,
      isGood: d.aqi <= 50,
      progress: d.progressValue,
    }));

    let airWindowInsight: {
      bestDay: { label: string; aqi: number; aqiLevel: string };
      worstDay: { label: string; aqi: number; aqiLevel: string };
      averageAqi: number;
    } | null = null;

    if (days.length > 0) {
      const sorted = [...days].sort((x, y) => x.aqi - y.aqi);
      const best = sorted[0];
      const worst = sorted[sorted.length - 1];
      const averageAqi = Math.round(
        days.reduce((s, d) => s + d.aqi, 0) / days.length,
      );
      airWindowInsight = {
        bestDay: {
          label: best.label,
          aqi: best.aqi,
          aqiLevel: best.aqiLevel,
        },
        worstDay: {
          label: worst.label,
          aqi: worst.aqi,
          aqiLevel: worst.aqiLevel,
        },
        averageAqi,
      };
    }

    const transportGuidance = this.buildTransportGuidance(
      trip.transportMode,
      peakAqi,
      trip.aqiOptimizationEnabled !== false,
    );

    const routePlanning: {
      strategy: 'low_aqi' | 'fastest';
      summary: string;
    } = {
      strategy:
        trip.aqiOptimizationEnabled !== false ? 'low_aqi' : 'fastest',
      summary:
        trip.aqiOptimizationEnabled !== false
          ? 'Server plan: prefer legs through lower forecast AQI when reasonable alternatives exist (may trade a little time vs fastest).'
          : 'Server plan: prefer fastest typical itinerary for this mode; minimal air-quality detours.',
    };

    const originComparison = await this.maybeOriginComparison(
      userId,
      lat,
      lon,
      opts?.compareWithPrimarySaved === true,
    );

    return {
      ...trip,
      dates:
        trip.startDate && trip.endDate
          ? `${this.fmtDate(trip.startDate)} — ${this.fmtDate(trip.endDate)}, ${new Date(trip.startDate).getFullYear()}`
          : '',
      aqi,
      aqiLevel,
      mapViewport:
        lat != null && lon != null
          ? { lat, lon, areaLabel: `${trip.destination} Area` }
          : undefined,
      weather: { temperature: 24, condition: 'Mostly Sunny', humidity: 52 },
      forecastDays: days.slice(0, 7).map((d) => ({
        date: d.label,
        aqiProgress: d.progressValue,
        isGood: d.aqi <= 50,
      })),
      airTimeline,
      airWindowInsight,
      originComparison,
      transportGuidance,
      healthGuidance: transportGuidance.slice(0, 2).map((g) => ({
        icon: g.icon,
        title: g.title,
        description: g.description,
      })),
    };
  }

  async complete(userId: string, id: string) {
    const trip = await this.tripRepo.findOne({ where: { id, userId } });
    if (!trip) throw new NotFoundException('Trip not found');
    if (trip.status !== 'upcoming') {
      throw new BadRequestException('Only upcoming trips can be marked complete');
    }

    let lat: number | undefined;
    let lon: number | undefined;
    if (trip.placeId) {
      const p = await this.geocoding.getPlaceDetails(trip.placeId);
      if (p) {
        lat = p.lat;
        lon = p.lon;
      }
    }

    let destAqi = 42;
    let destLevel = 'Good';
    if (lat != null && lon != null) {
      const dest = await this.safeGetCurrent(lat, lon);
      if (dest.aqi >= 0) {
        destAqi = dest.aqi;
        destLevel = dest.aqiLevel;
      }
    }

    let originAqi: number | null = null;
    let originTitle: string | null = null;

    const primary = await this.savedRepo.findOne({
      where: { userId, isPrimary: true },
    });
    if (primary) {
      const o = await this.safeGetCurrent(primary.lat, primary.lon);
      if (o.aqi >= 0) {
        originAqi = o.aqi;
        originTitle = primary.title;
      }
    }

    trip.status = 'completed';
    trip.completedAt = new Date();
    trip.completedSnapshotAqi = destAqi;
    trip.completedSnapshotAqiLevel = destLevel;
    trip.completedSnapshotOriginAqi = originAqi ?? undefined;
    trip.completedSnapshotOriginTitle = originTitle ?? undefined;
    await this.tripRepo.save(trip);

    await this.notifications.create(userId, {
      type: 'trip_completed',
      title: 'Trip archived',
      body: `${trip.tripName} to ${trip.destination}: destination AQI ${destAqi} (${destLevel}).`,
    });

    return {
      id: trip.id,
      status: trip.status,
      completedAt: trip.completedAt?.toISOString(),
      snapshot: {
        destinationAqi: destAqi,
        destinationAqiLevel: destLevel,
        originAqi,
        originTitle,
      },
    };
  }

  async create(
    userId: string,
    dto: {
      tripName?: string;
      destination: string;
      placeId?: string;
      originLabel?: string;
      originPlaceId?: string;
      originLat?: number;
      originLon?: number;
      startDate: string;
      endDate: string;
      transportMode?: string;
      aqiOptimizationEnabled?: boolean;
    },
  ) {
    const name =
      dto.tripName?.trim() ||
      dto.destination?.trim() ||
      'Trip';
    const trip = this.tripRepo.create({
      userId,
      tripName: name,
      destination: dto.destination,
      placeId: dto.placeId,
      originLabel: dto.originLabel,
      originPlaceId: dto.originPlaceId,
      originLat: dto.originLat,
      originLon: dto.originLon,
      startDate: dto.startDate,
      endDate: dto.endDate,
      status: 'upcoming',
      transportMode: (dto.transportMode as any) ?? 'plane',
      aqiOptimizationEnabled: dto.aqiOptimizationEnabled ?? true,
    });
    await this.tripRepo.save(trip);
    return this.getById(userId, trip.id);
  }

  async createDraft(
    userId: string,
    dto: {
      tripName?: string;
      destination: string;
      placeId?: string;
      originLabel?: string;
      originPlaceId?: string;
      originLat?: number;
      originLon?: number;
      startDate?: string;
      endDate?: string;
      transportMode?: string;
      aqiOptimizationEnabled?: boolean;
    },
  ) {
    const name =
      dto.tripName?.trim() ||
      dto.destination?.trim() ||
      'Draft trip';
    const trip = this.tripRepo.create({
      userId,
      tripName: name,
      destination: dto.destination,
      placeId: dto.placeId,
      originLabel: dto.originLabel,
      originPlaceId: dto.originPlaceId,
      originLat: dto.originLat,
      originLon: dto.originLon,
      startDate: dto.startDate,
      endDate: dto.endDate,
      status: 'draft',
      transportMode: (dto.transportMode as any) ?? 'plane',
      aqiOptimizationEnabled: dto.aqiOptimizationEnabled ?? true,
      savedAt: new Date(),
    });
    await this.tripRepo.save(trip);
    return trip;
  }

  async update(
    userId: string,
    id: string,
    dto: Partial<{
      tripName: string;
      destination: string;
      startDate: string;
      endDate: string;
      transportMode: string;
    }>,
  ) {
    const trip = await this.tripRepo.findOne({
      where: { id, userId },
    });
    if (!trip) throw new NotFoundException('Trip not found');
    Object.assign(trip, dto);
    await this.tripRepo.save(trip);
    return this.getById(userId, id);
  }

  async confirm(userId: string, id: string) {
    const trip = await this.tripRepo.findOne({
      where: { id, userId },
    });
    if (!trip) throw new NotFoundException('Trip not found');
    if (trip.status !== 'draft') {
      return this.getById(userId, id);
    }
    trip.status = 'upcoming';
    await this.tripRepo.save(trip);
    await this.notifications.create(userId, {
      type: 'trip_confirmed',
      title: 'Trip confirmed',
      body: `${trip.tripName} to ${trip.destination} is now upcoming.`,
    });
    return this.getById(userId, id);
  }

  async delete(userId: string, id: string) {
    const result = await this.tripRepo.delete({ id, userId });
    if (result.affected === 0) throw new NotFoundException('Trip not found');
    return { message: 'Deleted' };
  }

  /**
   * Driving route trip start → destination via self-hosted OSRM (OSRM_BASE_URL).
   * Origin: trip originLat/originLon if set, else primary saved location.
   * When `aqiOptimizationEnabled` is true, asks OSRM for alternative routes (for future AQI scoring).
   */
  async getDrivingRoute(userId: string, tripId: string) {
    const trip = await this.tripRepo.findOne({ where: { id: tripId, userId } });
    if (!trip) throw new NotFoundException('Trip not found');

    let oLon: number;
    let oLat: number;
    let originLabel: string;

    if (trip.originLat != null && trip.originLon != null) {
      oLat = trip.originLat;
      oLon = trip.originLon;
      originLabel = trip.originLabel?.trim() || 'Trip start';
    } else {
      const primary = await this.savedRepo.findOne({
        where: { userId, isPrimary: true },
      });
      if (!primary) {
        throw new BadRequestException(
          'Set a starting place on this trip (or choose a primary saved location) to compute a driving route.',
        );
      }
      oLat = primary.lat;
      oLon = primary.lon;
      originLabel = primary.title;
    }

    const destText = trip.destination?.trim() ?? '';
    if (!trip.placeId?.trim() && !destText) {
      throw new BadRequestException(
        'Trip needs a destination (place ID or address text) for road routing.',
      );
    }

    let destPlace: PlaceResult | null = null;
    if (trip.placeId?.trim()) {
      destPlace = await this.geocoding.getPlaceDetails(trip.placeId.trim());
    }
    if (!destPlace && destText) {
      const hits = await this.geocoding.search(destText, 3);
      destPlace = hits[0] ?? null;
    }
    if (!destPlace) {
      throw new BadRequestException(
        'Could not resolve destination coordinates. If you used map pick, save again; ' +
          'otherwise check network (Nominatim) or set GOOGLE_PLACES_API_KEY for Google place IDs.',
      );
    }

    const wantAlternatives = trip.aqiOptimizationEnabled !== false;
    const osrm = await this.routing.drivingBetween(
      { lon: oLon, lat: oLat },
      { lon: destPlace.lon, lat: destPlace.lat },
      { alternatives: wantAlternatives },
    );

    const strategy = wantAlternatives ? 'low_aqi' : 'fastest';
    const routesScored = await this.routeAqiScoring.scoreOsrmRoutes(
      osrm.routes,
      strategy,
    );

    return {
      provider: 'osrm',
      tripId: trip.id,
      aqiOptimizationEnabled: wantAlternatives,
      routeSelectionStrategy: strategy,
      origin: { label: originLabel, lat: oLat, lon: oLon },
      destination: {
        label: trip.destination,
        lat: destPlace.lat,
        lon: destPlace.lon,
      },
      routes: routesScored,
      attribution:
        'Routing © OpenStreetMap contributors — OSRM. Map data © OpenStreetMap. AQI samples via Open-Meteo.',
    };
  }

  private buildCompletedTripResponse(trip: Trip) {
    const aqi = trip.completedSnapshotAqi ?? 42;
    const aqiLevel =
      trip.completedSnapshotAqiLevel ??
      this.bucketAqiLevel(aqi, 'Good');

    let originComparison: {
      originLabel: string;
      originAqi: number;
      originAqiLevel: string;
      destinationAqi: number;
      destinationAqiLevel: string;
      deltaAqi: number;
      summary: string;
    } | undefined;

    if (
      trip.completedSnapshotOriginAqi != null &&
      trip.completedSnapshotOriginTitle
    ) {
      const destAqi = trip.completedSnapshotAqi ?? aqi;
      const destLevel = trip.completedSnapshotAqiLevel ?? aqiLevel;
      const origAqi = trip.completedSnapshotOriginAqi;
      originComparison = {
        originLabel: trip.completedSnapshotOriginTitle,
        originAqi: origAqi,
        originAqiLevel: this.bucketAqiLevel(origAqi, 'Good'),
        destinationAqi: destAqi,
        destinationAqiLevel: destLevel,
        deltaAqi: destAqi - origAqi,
        summary:
          destAqi <= origAqi
            ? `Destination air was similar or better than ${trip.completedSnapshotOriginTitle} when you completed this trip.`
            : `Destination was ${destAqi - origAqi} AQI points higher than ${trip.completedSnapshotOriginTitle}.`,
      };
    }

    return {
      ...trip,
      dates:
        trip.startDate && trip.endDate
          ? `${this.fmtDate(trip.startDate)} — ${this.fmtDate(trip.endDate)}, ${new Date(trip.startDate).getFullYear()}`
          : '',
      aqi,
      aqiLevel,
      airTimeline: [] as unknown[],
      airWindowInsight: null,
      forecastDays: [] as unknown[],
      originComparison,
      transportGuidance: [] as unknown[],
      healthGuidance: [] as unknown[],
      weather: { temperature: 24, condition: 'Trip completed', humidity: 52 },
    };
  }

  private async maybeOriginComparison(
    userId: string,
    lat: number | undefined,
    lon: number | undefined,
    enabled: boolean,
  ) {
    if (!enabled || lat == null || lon == null) return undefined;

    const primary = await this.savedRepo.findOne({
      where: { userId, isPrimary: true },
    });
    if (!primary) return undefined;

    const dest = await this.safeGetCurrent(lat, lon);
    const orig = await this.safeGetCurrent(primary.lat, primary.lon);
    if (dest.aqi < 0 || orig.aqi < 0) return undefined;

    const delta = dest.aqi - orig.aqi;
    return {
      originLabel: primary.title,
      originAqi: orig.aqi,
      originAqiLevel: orig.aqiLevel,
      destinationAqi: dest.aqi,
      destinationAqiLevel: dest.aqiLevel,
      deltaAqi: delta,
      summary:
        dest.aqi <= orig.aqi
          ? `Destination air looks similar or better than ${primary.title} right now.`
          : `Destination is about ${delta} AQI points higher than ${primary.title} — allow more caution outdoors.`,
    };
  }

  private buildTransportGuidance(
    mode: string,
    peakAqi: number,
    preferLowAqiRoute: boolean,
  ) {
    const m = (mode || 'plane').toLowerCase();
    const sens = peakAqi > 100;
    const heavy = peakAqi > 150;

    const rows: Array<{ icon: string; title: string; description: string }> = [];

    if (preferLowAqiRoute) {
      rows.push({
        icon: 'air',
        title: 'Route strategy: lower AQI',
        description:
          'When this option is on, guidance assumes you will choose connections and ground legs that bias toward lower forecast air quality where practical—allow extra buffer versus the absolute fastest door-to-door path.',
      });
    } else {
      rows.push({
        icon: 'train',
        title: 'Route strategy: fastest',
        description:
          'When this option is off, guidance assumes a typical fastest itinerary for your mode; air-quality-based detours are not prioritized.',
      });
    }

    if (m === 'plane') {
      rows.push({
        icon: 'air',
        title: 'Airports & cabin',
        description: heavy
          ? 'AQI is elevated at your destination—limit time on the apron, keep medication handy, and consider a mask during bus/boarding.'
          : sens
            ? 'Peak exposure is often at the terminal and jet bridge; cabin air is filtered once aloft.'
            : 'Brief terminal exposure is usually fine; cabin air is filtered during cruise.',
      });
    } else if (m === 'car') {
      rows.push({
        icon: 'masks',
        title: 'Driving',
        description: heavy
          ? 'Use recirculated air in slow traffic or tunnels; take breaks in cleaner air when safe.'
          : 'Mix fresh/recirc air by traffic—recirc helps in congestion, fresh air on open road.',
      });
    } else {
      rows.push({
        icon: 'train',
        title: 'Rail',
        description: sens
          ? 'Diesel platforms can spike briefly—stand upwind or inside when possible.'
          : 'Platform exposure is usually short; cabins are acceptable for most travellers.',
      });
    }

    rows.push({
      icon: 'masks',
      title: 'Sensitive groups',
      description:
        peakAqi > 150
          ? 'Reduce prolonged outdoor exertion; check official air alerts at your destination.'
          : 'Routine outdoor activity is reasonable if you feel well.',
    });

    rows.push({
      icon: 'fitness_center',
      title: 'Outdoor windows',
      description:
        peakAqi > 100
          ? 'Plan strenuous outdoor blocks for your best forecast day in the trip window.'
          : 'Good window for typical sightseeing and light exercise outdoors.',
    });

    return rows;
  }

  private async safeGetCurrent(
    lat: number,
    lon: number,
  ): Promise<{ aqi: number; aqiLevel: string }> {
    if (Number.isNaN(lat) || Number.isNaN(lon)) {
      return { aqi: -1, aqiLevel: 'Unavailable' };
    }
    try {
      const aq = await this.airQuality.getCurrent(lat, lon);
      return { aqi: aq.aqi, aqiLevel: aq.aqiLevel };
    } catch {
      return { aqi: -1, aqiLevel: 'Unavailable' };
    }
  }

  private async safeDailyForecast(
    lat: number,
    lon: number,
    startDate: string,
    endDate: string,
  ) {
    try {
      return await this.airQuality.getDailyForecast(lat, lon, startDate, endDate);
    } catch {
      return { days: [] };
    }
  }

  private bucketAqiLevel(aqi: number, fallback: string): string {
    if (aqi < 0) return 'Unavailable';
    if (aqi <= 50) return 'Good';
    if (aqi <= 100) return 'Moderate';
    if (aqi <= 150) return 'Unhealthy for Sensitive';
    return 'Unhealthy';
  }

  private fmtDate(dateStr: string): string {
    const d = new Date(dateStr);
    return d.toLocaleDateString('en-US', { month: 'short', day: '2-digit' });
  }

  private ago(d?: Date | null): string {
    if (!d) return '';
    const diff = Date.now() - d.getTime();
    const days = Math.floor(diff / (24 * 60 * 60 * 1000));
    if (days === 0) return 'Today';
    if (days === 1) return '1 day ago';
    return `${days} days ago`;
  }
}
