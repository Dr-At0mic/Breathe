import { Body, Controller, Get, Post, Query, UseGuards } from '@nestjs/common';
import { Roles } from '../../shared/decorators/roles.decorator';
import { RolesGuard } from '../../shared/guards/roles.guard';
import { TripStatus } from '../../shared/entities/trip.entity';
import { AirQualityService } from '../air-quality/air-quality.service';
import { MlForecastClient } from '../air-quality/prediction/ml-forecast.client';
import { AdminOpsService } from './admin-ops.service';
import { MlDriftService } from './ml-drift.service';

@Controller('admin')
@UseGuards(RolesGuard)
@Roles('admin')
export class AdminController {
  constructor(
    private readonly ml: MlForecastClient,
    private readonly airQuality: AirQualityService,
    private readonly drift: MlDriftService,
    private readonly ops: AdminOpsService,
  ) {}

  @Get('ml/graph')
  getGraph() {
    return this.ml.getGraph();
  }

  @Get('ml/forecast')
  getForecast() {
    return this.ml.getForecast();
  }

  @Get('ml/live-accuracy')
  getLiveAccuracy() {
    return this.ml.getLiveAccuracy();
  }

  @Get('ml/health')
  getMlHealth() {
    return this.ml.getHealth();
  }

  @Get('ml/drift')
  async getMlDrift() {
    let latest = await this.drift.getLatest();
    if (!latest) {
      latest = await this.drift.captureAndPersist();
    }
    return latest;
  }

  @Post('ml/drift/capture')
  captureDrift() {
    return this.drift.captureAndPersist();
  }

  @Get('ml/drift/history')
  driftHistory(@Query('limit') limit?: string) {
    const n = limit != null ? parseInt(limit, 10) : 50;
    return this.drift.getHistory(Number.isFinite(n) ? n : 50);
  }

  @Get('ml/versions')
  modelVersions() {
    return this.drift.listModelVersions();
  }

  @Post('ml/versions/register')
  registerVersion(
    @Body() body: { version: string; artifactHash?: string; parityOk?: boolean; notes?: string },
  ) {
    return this.drift.registerModelVersion(body.version, body);
  }

  @Get('air-quality/composition')
  getComposition(
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('placeId') placeId?: string,
  ) {
    const latN = lat != null ? parseFloat(lat) : undefined;
    const lonN = lon != null ? parseFloat(lon) : undefined;
    return this.airQuality.getComposition(latN, lonN, placeId);
  }

  @Get('users')
  listUsers(
    @Query('limit') limit?: string,
    @Query('offset') offset?: string,
  ) {
    const n = limit != null ? parseInt(limit, 10) : 50;
    const o = offset != null ? parseInt(offset, 10) : 0;
    return this.ops.listUsers(Number.isFinite(n) ? n : 50, Number.isFinite(o) ? o : 0);
  }

  @Get('trips')
  listTrips(
    @Query('limit') limit?: string,
    @Query('offset') offset?: string,
    @Query('status') status?: TripStatus,
  ) {
    const n = limit != null ? parseInt(limit, 10) : 50;
    const o = offset != null ? parseInt(offset, 10) : 0;
    const allowed: TripStatus[] = ['upcoming', 'draft', 'completed'];
    const st = status && allowed.includes(status) ? status : undefined;
    return this.ops.listTrips(Number.isFinite(n) ? n : 50, Number.isFinite(o) ? o : 0, st);
  }
}
