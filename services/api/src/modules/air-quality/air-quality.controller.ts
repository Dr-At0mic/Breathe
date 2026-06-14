import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { AirQualityService } from './air-quality.service';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { CurrentUser } from '../../shared/decorators/current-user.decorator';
import { User } from '../../shared/entities/user.entity';
import {
  ClientGeo,
  ClientGeoContext,
} from '../../shared/decorators/client-geo.decorator';

function mergeCoords(
  lat?: string,
  lon?: string,
  geo?: ClientGeoContext,
): { lat?: number; lon?: number } {
  const qLat = lat != null && lat !== '' ? parseFloat(lat) : undefined;
  const qLon = lon != null && lon !== '' ? parseFloat(lon) : undefined;
  if (Number.isFinite(qLat) && Number.isFinite(qLon)) {
    return { lat: qLat, lon: qLon };
  }
  if (geo?.lat != null && geo?.lon != null) {
    return { lat: geo.lat, lon: geo.lon };
  }
  return {
    lat: Number.isFinite(qLat) ? qLat : undefined,
    lon: Number.isFinite(qLon) ? qLon : undefined,
  };
}

@Controller('air-quality')
@UseGuards(JwtAuthGuard)
export class AirQualityController {
  constructor(private readonly airQualityService: AirQualityService) {}

  @Get('home-bundle')
  async getHomeBundle(
    @CurrentUser() user: User,
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('units') units?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getHomeBundle(
      c.lat,
      c.lon,
      placeId,
      units || 'metric',
      user.id,
    );
  }

  @Get('forecast-extras')
  async getForecastExtras(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getForecastExtras(c.lat, c.lon, placeId);
  }

  @Get('current')
  async getCurrent(
    @CurrentUser() user: User,
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('units') units?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getCurrent(
      c.lat,
      c.lon,
      placeId,
      units || 'metric',
      user.id,
    );
  }

  @Get('forecast/hourly')
  async getHourlyForecast(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('hours') hours?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getHourlyForecast(
      c.lat,
      c.lon,
      placeId,
      hours ? parseInt(hours, 10) : 24,
    );
  }

  @Get('forecast/daily')
  async getDailyForecast(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getDailyForecast(
      c.lat,
      c.lon,
      placeId,
      startDate,
      endDate,
    );
  }

  @Get('historical')
  async getHistorical(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('granularity') granularity?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getHistorical(
      c.lat,
      c.lon,
      placeId,
      startDate,
      endDate,
      granularity || 'day',
    );
  }

  @Get('predicted')
  async getPredicted(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getPredicted(
      c.lat,
      c.lon,
      placeId,
      startDate,
      endDate,
    );
  }

  @Get('recommendations')
  async getRecommendations(
    @CurrentUser() user: User,
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getRecommendations(
      c.lat,
      c.lon,
      placeId,
      user.id,
    );
  }

  @Get('regional-comparison')
  async getRegionalComparison(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('radiusKm') radiusKm?: string,
    @Query('limit') limit?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getRegionalComparison(
      c.lat,
      c.lon,
      placeId,
      radiusKm ? parseFloat(radiusKm) : 25,
      limit ? parseInt(limit, 10) : 3,
    );
  }

  @Get('peaks')
  async getPeaks(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('windowDays') windowDays?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getPeaks(
      c.lat,
      c.lon,
      placeId,
      windowDays ? parseInt(windowDays, 10) : 14,
    );
  }

  @Get('composition')
  async getComposition(
    @ClientGeo() geo: ClientGeoContext | undefined,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
  ) {
    const c = mergeCoords(lat, lon, geo);
    return this.airQualityService.getComposition(c.lat, c.lon, placeId);
  }
}
