import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Trip } from '../../shared/entities/trip.entity';
import { User } from '../../shared/entities/user.entity';
import { MlDriftSnapshot } from '../../shared/entities/ml-drift-snapshot.entity';
import { MlModelVersion } from '../../shared/entities/ml-model-version.entity';
import { RolesGuard } from '../../shared/guards/roles.guard';
import { AirQualityModule } from '../air-quality/air-quality.module';
import { AdminBootstrapService } from './admin-bootstrap.service';
import { AdminController } from './admin.controller';
import { AdminOpsService } from './admin-ops.service';
import { MlDriftScheduler, MlDriftService } from './ml-drift.service';

@Module({
  imports: [
    TypeOrmModule.forFeature([User, Trip, MlDriftSnapshot, MlModelVersion]),
    AirQualityModule,
  ],
  controllers: [AdminController],
  providers: [RolesGuard, AdminBootstrapService, MlDriftService, MlDriftScheduler, AdminOpsService],
  exports: [MlDriftService],
})
export class AdminModule {}
