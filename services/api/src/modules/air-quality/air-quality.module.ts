import { Module } from '@nestjs/common';
import { AdaptersModule } from '../../shared/adapters/adapters.module';
import { UserModule } from '../user/user.module';
import { AirQualityService } from './air-quality.service';
import { AirQualityController } from './air-quality.controller';
import { MlForecastClient } from './prediction/ml-forecast.client';
import { PredictionService } from './prediction/prediction.service';

@Module({
  imports: [AdaptersModule, UserModule],
  providers: [AirQualityService, MlForecastClient, PredictionService],
  controllers: [AirQualityController],
  exports: [AirQualityService, PredictionService, MlForecastClient],
})
export class AirQualityModule {}
