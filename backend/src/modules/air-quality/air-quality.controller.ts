import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { AirQualityService } from './air-quality.service';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { CurrentUser } from '../../shared/decorators/current-user.decorator';
import { User } from '../../shared/entities/user.entity';

@Controller('air-quality')
@UseGuards(JwtAuthGuard)
export class AirQualityController {
  constructor(private readonly airQualityService: AirQualityService) {}

  @Get('home-bundle')
  async getHomeBundle(
    @CurrentUser() user: User,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('units') units?: string,
  ) {
    return this.airQualityService.getHomeBundle(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      units || 'metric',
      user.id,
    );
  }

  @Get('forecast-extras')
  async getForecastExtras(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
  ) {
    return this.airQualityService.getForecastExtras(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
    );
  }

  @Get('current')
  async getCurrent(
    @CurrentUser() user: User,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('units') units?: string,
  ) {
    return this.airQualityService.getCurrent(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      units || 'metric',
      user.id,
    );
  }

  @Get('forecast/hourly')
  async getHourlyForecast(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('hours') hours?: string,
  ) {
    return this.airQualityService.getHourlyForecast(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      hours ? parseInt(hours, 10) : 24,
    );
  }

  @Get('forecast/daily')
  async getDailyForecast(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.airQualityService.getDailyForecast(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      startDate,
      endDate,
    );
  }

  @Get('historical')
  async getHistorical(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('granularity') granularity?: string,
  ) {
    return this.airQualityService.getHistorical(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      startDate,
      endDate,
      granularity || 'day',
    );
  }

  @Get('predicted')
  async getPredicted(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.airQualityService.getPredicted(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      startDate,
      endDate,
    );
  }

  @Get('recommendations')
  async getRecommendations(
    @CurrentUser() user: User,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
  ) {
    return this.airQualityService.getRecommendations(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      user.id,
    );
  }

  @Get('regional-comparison')
  async getRegionalComparison(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('radiusKm') radiusKm?: string,
    @Query('limit') limit?: string,
  ) {
    return this.airQualityService.getRegionalComparison(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      radiusKm ? parseFloat(radiusKm) : 25,
      limit ? parseInt(limit, 10) : 3,
    );
  }

  @Get('peaks')
  async getPeaks(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
    @Query('windowDays') windowDays?: string,
  ) {
    return this.airQualityService.getPeaks(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
      windowDays ? parseInt(windowDays, 10) : 14,
    );
  }

  @Get('composition')
  async getComposition(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
  ) {
    return this.airQualityService.getComposition(
      lat ? parseFloat(lat) : undefined,
      lon ? parseFloat(lon) : undefined,
      placeId,
    );
  }
}
