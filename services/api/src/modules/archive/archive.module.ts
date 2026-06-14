import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Trip } from '../../shared/entities/trip.entity';
import { User } from '../../shared/entities/user.entity';
import { AdaptersModule } from '../../shared/adapters/adapters.module';
import { ArchiveService } from './archive.service';
import { ArchiveController } from './archive.controller';

@Module({
  imports: [
    TypeOrmModule.forFeature([Trip, User]),
    AdaptersModule,
  ],
  providers: [ArchiveService],
  controllers: [ArchiveController],
  exports: [ArchiveService],
})
export class ArchiveModule {}
