import { Global, Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { UserNotificationSettings } from '../entities/user-preferences.entity';
import { FirebasePushService } from './firebase-push.service';

@Global()
@Module({
  imports: [TypeOrmModule.forFeature([UserNotificationSettings])],
  providers: [FirebasePushService],
  exports: [FirebasePushService],
})
export class PushModule {}
