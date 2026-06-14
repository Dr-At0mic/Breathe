import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Trip } from '../../shared/entities/trip.entity';
import { User } from '../../shared/entities/user.entity';
import { StorageService } from '../../shared/storage/storage.service';
import { GeocodingAdapter } from '../../shared/adapters/geocoding.adapter';
import { GEOCODING } from '../../shared/adapters/adapters.module';
import {
  buildCarbonReportPdf,
  estimateTripDistanceKm,
  summarizeCarbon,
} from '../../shared/utils/carbon.util';

@Injectable()
export class ArchiveService {
  constructor(
    @InjectRepository(Trip)
    private tripRepo: Repository<Trip>,
    @InjectRepository(User)
    private userRepo: Repository<User>,
    private storage: StorageService,
    @Inject(GEOCODING)
    private geocoding: GeocodingAdapter,
  ) {}

  private async carbonRowsForUser(userId: string) {
    const completed = await this.tripRepo.find({
      where: { userId, status: 'completed' },
      order: { completedAt: 'DESC' },
    });
    const rows = await Promise.all(
      completed.map(async (trip) => {
        let destLat: number | undefined;
        let destLon: number | undefined;
        if (trip.placeId) {
          const p = await this.geocoding.getPlaceDetails(trip.placeId);
          if (p) {
            destLat = p.lat;
            destLon = p.lon;
          }
        }
        return {
          trip,
          distanceKm: estimateTripDistanceKm(trip, destLat, destLon),
        };
      }),
    );
    return summarizeCarbon(rows);
  }

  async getSummary(userId: string) {
    const carbon = await this.carbonRowsForUser(userId);
    const completed = await this.tripRepo.find({
      where: { userId, status: 'completed' },
    });
    const snapped = completed.filter((t) => t.completedSnapshotAqi != null);
    const avgAqi =
      snapped.length > 0
        ? Math.round(
            snapped.reduce((s, t) => s + (t.completedSnapshotAqi as number), 0) /
              snapped.length,
          )
        : completed.length > 0
          ? 45
          : 0;
    const avgAqiLabel =
      avgAqi <= 0
        ? '—'
        : avgAqi <= 50
          ? 'Excellent'
          : avgAqi <= 100
            ? 'Good'
            : avgAqi <= 150
              ? 'Moderate'
              : 'Elevated';
    const totalDistanceKm = carbon.totalDistanceKm;
    const ecoGrade =
      avgAqi <= 50 ? 'A' : avgAqi <= 100 ? 'B' : avgAqi <= 150 ? 'C' : 'D';
    return {
      totalDistanceKm,
      avgAqiExposure: avgAqi,
      avgAqiLabel,
      ecoGrade,
      ecoPercentile: completed.length >= 3 ? 'Active traveller' : '—',
      co2AvoidedKg: carbon.co2AvoidedKg,
    };
  }

  async listJourneys(userId: string, limit = 20, offset = 0) {
    const trips = await this.tripRepo.find({
      where: { userId, status: 'completed' },
      order: { endDate: 'DESC' },
      take: limit,
      skip: offset,
    });
    const journeys = trips.map((t) => {
      const aqi = t.completedSnapshotAqi ?? 45;
      const ecoScore = this.ecoScoreFromAqi(aqi);
      const aqiColor =
        aqi <= 50 ? 'primary' : aqi <= 100 ? 'tertiary' : 'error';
      return {
        id: t.id,
        tripTitle: t.tripName,
        location: t.destination,
        dates:
          t.startDate && t.endDate
            ? `${this.fmtDate(t.startDate)} — ${this.fmtDate(t.endDate)}, ${new Date(t.startDate).getFullYear()}`
            : '',
        aqi,
        ecoScore,
        imageUrl:
          t.imageUrl ??
          'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=400&q=80',
        aqiColor,
      };
    });
    return { journeys, total: journeys.length };
  }

  async getJourneyDetail(userId: string, id: string) {
    const trip = await this.tripRepo.findOne({
      where: { id, userId, status: 'completed' },
    });
    if (!trip) throw new NotFoundException('Journey not found');
    const aqi = trip.completedSnapshotAqi ?? 40;
    const aqiLevel = trip.completedSnapshotAqiLevel ?? 'Good';
    const ecoScore = this.ecoScoreFromAqi(aqi);
    const originNote =
      trip.completedSnapshotOriginAqi != null &&
      trip.completedSnapshotOriginTitle
        ? ` Compared with ${trip.completedSnapshotOriginTitle} (AQI ${trip.completedSnapshotOriginAqi}) when you marked this trip complete.`
        : '';
    let destLat: number | undefined;
    let destLon: number | undefined;
    if (trip.placeId) {
      const p = await this.geocoding.getPlaceDetails(trip.placeId);
      if (p) {
        destLat = p.lat;
        destLon = p.lon;
      }
    }
    const distanceKm = estimateTripDistanceKm(trip, destLat, destLon);
    const healthImpacts = [
      {
        label: 'Respiratory load',
        value: aqi <= 50 ? 'Low' : aqi <= 100 ? 'Moderate' : 'Elevated',
      },
      {
        label: 'Completion snapshot',
        value: `AQI ${aqi} (${aqiLevel})`,
      },
      ...(trip.completedSnapshotOriginAqi != null
        ? [{
            label: 'Origin comparison',
            value: `${trip.completedSnapshotOriginTitle ?? 'Home'} AQI ${trip.completedSnapshotOriginAqi}`,
          }]
        : []),
    ];
    const pmEst = Math.max(5, Math.round(aqi * 0.35));
    const pollutantExposure = [
      { name: 'PM2.5 (est.)', value: `${pmEst} µg/m³`, progress: Math.min(1, pmEst / 150) },
      { name: 'Overall AQI', value: String(aqi), progress: Math.min(1, aqi / 300) },
    ];
    return {
      id: trip.id,
      tripTitle: trip.tripName,
      location: trip.destination,
      dates:
        trip.startDate && trip.endDate
          ? `${this.fmtDate(trip.startDate)} — ${this.fmtDate(trip.endDate)}, ${new Date(trip.startDate).getFullYear()}`
          : '',
      aqi,
      ecoScore,
      imageUrl:
        trip.imageUrl ??
        'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=800&q=80',
      distanceKm: Math.round(distanceKm * 10) / 10,
      respiratoryInsight: `Snapshot at completion: AQI ${aqi} (${aqiLevel}).${originNote}`,
      healthImpacts,
      pollutantExposure,
      keyLocations: [
        {
          title: trip.destination,
          subtitle:
            trip.completedAt != null
              ? `Completed ${trip.completedAt.toISOString().slice(0, 10)}`
              : 'Completed journey',
          aqi,
          imageUrl:
            trip.imageUrl ??
            'https://images.unsplash.com/photo-1523482580670-f9221ab0eb61?w=400&q=80',
        },
      ],
    };
  }

  private ecoScoreFromAqi(aqi: number): number {
    return Math.max(55, Math.min(99, Math.round(100 - aqi * 0.35)));
  }

  async getPreservation(userId: string) {
    const carbon = await this.carbonRowsForUser(userId);
    const kg = carbon.co2AvoidedKg;
    const message =
      kg > 0
        ? `By choosing lower-impact transport and timing travel for better air quality, you've avoided an estimated ${kg} kg of CO₂ equivalent across ${carbon.tripCount} completed trip${carbon.tripCount === 1 ? '' : 's'}.`
        : 'Complete trips with eco-friendly transport modes to track your carbon preservation impact.';
    return {
      co2AvoidedKg: kg,
      totalDistanceKm: carbon.totalDistanceKm,
      tripCount: carbon.tripCount,
      message,
    };
  }

  async exportCarbonReport(userId: string) {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    const carbon = await this.carbonRowsForUser(userId);
    const generatedAt = new Date().toISOString().slice(0, 16).replace('T', ' ');
    const pdf = buildCarbonReportPdf({
      userLabel: user?.displayName || user?.email || userId,
      generatedAt,
      summary: carbon,
    });

    const expiresAt = new Date();
    expiresAt.setDate(expiresAt.getDate() + 1);
    let downloadUrl: string;
    if (this.storage.isConfigured()) {
      await this.storage.uploadCarbonReport(userId, pdf);
      downloadUrl = await this.storage.getCarbonReportPresignedUrl(userId);
    } else {
      downloadUrl = `data:application/pdf;base64,${pdf.toString('base64')}`;
    }
    return {
      downloadUrl,
      expiresAt: expiresAt.toISOString(),
      co2AvoidedKg: carbon.co2AvoidedKg,
      tripCount: carbon.tripCount,
    };
  }

  private fmtDate(dateStr: string): string {
    const d = new Date(dateStr);
    return d.toLocaleDateString('en-US', { month: 'short', day: '2-digit' });
  }
}
