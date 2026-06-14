import { Global, Module } from '@nestjs/common';
import { InsightsService } from './insights.service';
import { RedisModule } from '../redis/redis.module';

@Global()
@Module({
  imports: [RedisModule],
  providers: [InsightsService],
  exports: [InsightsService],
})
export class InsightsModule {}
