import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Trip } from '../../shared/entities/trip.entity';
import { SavedLocation } from '../../shared/entities/saved-location.entity';
import { AdaptersModule } from '../../shared/adapters/adapters.module';
import { RoutingModule } from '../routing/routing.module';
import { NotificationsModule } from '../notifications/notifications.module';
import { TripsService } from './trips.service';
import { TripsController } from './trips.controller';

@Module({
  imports: [
    TypeOrmModule.forFeature([Trip, SavedLocation]),
    AdaptersModule,
    RoutingModule,
    NotificationsModule,
  ],
  providers: [TripsService],
  controllers: [TripsController],
  exports: [TripsService],
})
export class TripsModule {}
