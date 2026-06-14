import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { MulterModule } from '@nestjs/platform-express';
import * as multer from 'multer';
import { User } from '../../shared/entities/user.entity';
import {
  UserHealthPreferences,
  UserNotificationSettings,
} from '../../shared/entities/user-preferences.entity';
import { UserService } from './user.service';
import { UserController } from './user.controller';

@Module({
  imports: [
    MulterModule.register({
      storage: multer.memoryStorage(),
      limits: { fileSize: 5 * 1024 * 1024 }, // 5MB
    }),
    TypeOrmModule.forFeature([
      User,
      UserHealthPreferences,
      UserNotificationSettings,
    ]),
  ],
  providers: [UserService],
  controllers: [UserController],
  exports: [UserService],
})
export class UserModule {}
