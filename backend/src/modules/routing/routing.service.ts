import { BadRequestException, Injectable } from '@nestjs/common';
import { OsrmClient, type OsrmLonLat } from './osrm.client';
import type { OsrmRouteResponse } from './osrm.types';

@Injectable()
export class RoutingService {
  constructor(private readonly osrm: OsrmClient) {}

  osrmEnabled(): boolean {
    return this.osrm.enabled();
  }

  async drivingBetween(
    from: OsrmLonLat,
    to: OsrmLonLat,
    opts?: { alternatives?: boolean },
  ): Promise<OsrmRouteResponse> {
    this.assertCoord(from, 'from');
    this.assertCoord(to, 'to');
    return this.osrm.getRoute({
      profile: 'driving',
      coordinates: [from, to],
      alternatives: opts?.alternatives === true,
    });
  }

  private assertCoord(c: OsrmLonLat, label: string) {
    if (
      !Number.isFinite(c.lon) ||
      !Number.isFinite(c.lat) ||
      c.lon < -180 ||
      c.lon > 180 ||
      c.lat < -90 ||
      c.lat > 90
    ) {
      throw new BadRequestException(`Invalid ${label} coordinates.`);
    }
  }
}
