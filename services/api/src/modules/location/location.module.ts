import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { SavedLocation } from '../../shared/entities/saved-location.entity';
import { CoordinatePlaceLookup } from '../../shared/entities/coordinate-place-lookup.entity';
import { AdaptersModule } from '../../shared/adapters/adapters.module';
import { LocationService } from './location.service';
import { LocationController } from './location.controller';

@Module({
  imports: [
    TypeOrmModule.forFeature([SavedLocation, CoordinatePlaceLookup]),
    AdaptersModule,
  ],
  providers: [LocationService],
  controllers: [LocationController],
  exports: [LocationService],
})
export class LocationModule {}
