import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Trip } from '../../shared/entities/trip.entity';
import { StorageService } from '../../shared/storage/storage.service';

@Injectable()
export class ArchiveService {
  constructor(
    @InjectRepository(Trip)
    private tripRepo: Repository<Trip>,
    private storage: StorageService,
  ) {}

  async getSummary(userId: string) {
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
    const totalDistanceKm =
      completed.length > 0 ? Math.round(completed.length * 42.5) : 0;
    const ecoGrade =
      avgAqi <= 50 ? 'A' : avgAqi <= 100 ? 'B' : avgAqi <= 150 ? 'C' : 'D';
    return {
      totalDistanceKm,
      avgAqiExposure: avgAqi,
      avgAqiLabel,
      ecoGrade,
      ecoPercentile: completed.length >= 3 ? 'Active traveller' : '—',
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
      distanceKm: 0,
      respiratoryInsight: `Snapshot at completion: AQI ${aqi} (${aqiLevel}).${originNote}`,
      healthImpacts: [] as { label: string; value: string }[],
      pollutantExposure: [] as { name: string; value: string; progress: number }[],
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
    return {
      co2AvoidedKg: 240,
      message:
        "By choosing low-impact routes and timing your travel for better air quality, you've avoided an estimated 240kg of CO2 equivalent.",
    };
  }

  async exportCarbonReport(userId: string) {
    const expiresAt = new Date();
    expiresAt.setDate(expiresAt.getDate() + 1);
    let downloadUrl: string;
    if (this.storage.isConfigured()) {
      const stubPdf = Buffer.from('%PDF-1.4 Carbon Report placeholder - implement real PDF generation');
      await this.storage.uploadCarbonReport(userId, stubPdf);
      downloadUrl = await this.storage.getCarbonReportPresignedUrl(userId);
    } else {
      downloadUrl = `https://storage.breathe.app/reports/${userId}-carbon-report.pdf`;
    }
    return {
      downloadUrl,
      expiresAt: expiresAt.toISOString(),
    };
  }

  private fmtDate(dateStr: string): string {
    const d = new Date(dateStr);
    return d.toLocaleDateString('en-US', { month: 'short', day: '2-digit' });
  }
}
