import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { RoutingService } from './routing.service';
import { DrivingRouteQueryDto } from './dto/driving-route-query.dto';

@Controller('routing')
@UseGuards(JwtAuthGuard)
export class RoutingController {
  constructor(private readonly routing: RoutingService) {}

  /** Point-to-point driving route via self-hosted OSRM (see OSRM_BASE_URL). */
  @Get('driving')
  async drivingRoute(@Query() q: DrivingRouteQueryDto) {
    const alt =
      q.alternatives === 'true' ||
      q.alternatives === '1' ||
      q.alternatives === 'yes';
    const res = await this.routing.drivingBetween(
      { lon: q.fromLon, lat: q.fromLat },
      { lon: q.toLon, lat: q.toLat },
      { alternatives: alt },
    );
    return {
      provider: 'osrm',
      routes: res.routes.map((r) => ({
        distanceMeters: r.distance,
        durationSeconds: r.duration,
        geometry: r.geometry,
      })),
      attribution:
        'Routing © OpenStreetMap contributors — OSRM. Map data © OpenStreetMap.',
    };
  }
}
