import { MiddlewareConsumer, Module, NestModule } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { ScheduleModule } from '@nestjs/schedule';
import { APP_GUARD } from '@nestjs/core';

import { AuthModule } from './modules/auth/auth.module';
import { UserModule } from './modules/user/user.module';
import { LocationModule } from './modules/location/location.module';
import { AirQualityModule } from './modules/air-quality/air-quality.module';
import { TripsModule } from './modules/trips/trips.module';
import { RoutingModule } from './modules/routing/routing.module';
import { ArchiveModule } from './modules/archive/archive.module';
import { ContentModule } from './modules/content/content.module';
import { ConfigModule as AppConfigModule } from './modules/config/config.module';
import { NotificationsModule } from './modules/notifications/notifications.module';
import { AdminModule } from './modules/admin/admin.module';
import { JwtAuthGuard } from './shared/guards/jwt-auth.guard';
import { StorageModule } from './shared/storage/storage.module';
import { RedisModule } from './shared/redis/redis.module';
import { MailModule } from './shared/mail/mail.module';
import { InsightsModule } from './shared/insights/insights.module';
import { ClientContextMiddleware } from './shared/middleware/client-context.middleware';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    ScheduleModule.forRoot(),
    ThrottlerModule.forRoot([
      { name: 'default', ttl: 60_000, limit: 120 },
      { name: 'auth', ttl: 60_000, limit: 20 },
    ]),
    StorageModule,
    RedisModule,
    MailModule,
    InsightsModule,
    TypeOrmModule.forRoot(
      process.env.DATABASE_URL
        ? {
            type: 'postgres',
            url: process.env.DATABASE_URL,
            autoLoadEntities: true,
            synchronize: process.env.NODE_ENV !== 'production',
            migrations: [__dirname + '/database/migrations/*.{ts,js}'],
            migrationsRun: process.env.MIGRATIONS_RUN === 'true',
            logging: process.env.TYPEORM_LOGGING === 'true',
          }
        : {
            type: 'postgres',
            host: process.env.DB_HOST || 'localhost',
            port: parseInt(process.env.DB_PORT || '5432', 10),
            username: process.env.DB_USERNAME || 'breathe',
            password: String(process.env.DB_PASSWORD ?? 'breathe'),
            database: process.env.DB_DATABASE || 'breathe',
            autoLoadEntities: true,
            synchronize: process.env.NODE_ENV !== 'production',
            migrations: [__dirname + '/database/migrations/*.{ts,js}'],
            migrationsRun: process.env.MIGRATIONS_RUN === 'true',
            logging: process.env.TYPEORM_LOGGING === 'true',
            ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false,
          },
    ),
    AuthModule,
    UserModule,
    LocationModule,
    AirQualityModule,
    TripsModule,
    RoutingModule,
    ArchiveModule,
    ContentModule,
    AppConfigModule,
    NotificationsModule,
    AdminModule,
  ],
  providers: [
    ClientContextMiddleware,
    { provide: APP_GUARD, useClass: JwtAuthGuard },
    { provide: APP_GUARD, useClass: ThrottlerGuard },
  ],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer) {
    consumer.apply(ClientContextMiddleware).forRoutes('*');
  }
}
