import { Module } from '@nestjs/common';
import { AdaptersModule } from '../../shared/adapters/adapters.module';
import { OsrmClient } from './osrm.client';
import { RoutingService } from './routing.service';
import { RoutingController } from './routing.controller';
import { RouteAqiScoringService } from './route-aqi-scoring.service';

@Module({
  imports: [AdaptersModule],
  controllers: [RoutingController],
  providers: [OsrmClient, RoutingService, RouteAqiScoringService],
  exports: [RoutingService, OsrmClient, RouteAqiScoringService],
})
export class RoutingModule {}
