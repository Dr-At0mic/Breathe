import 'reflect-metadata';
import { DataSource } from 'typeorm';
import { User } from '../shared/entities/user.entity';
import { Trip } from '../shared/entities/trip.entity';
import { SavedLocation } from '../shared/entities/saved-location.entity';
import { CoordinatePlaceLookup } from '../shared/entities/coordinate-place-lookup.entity';
import { Notification } from '../shared/entities/notification.entity';
import {
  UserHealthPreferences,
  UserNotificationSettings,
} from '../shared/entities/user-preferences.entity';
import { MlDriftSnapshot } from '../shared/entities/ml-drift-snapshot.entity';
import { MlModelVersion } from '../shared/entities/ml-model-version.entity';

export default new DataSource({
  type: 'postgres',
  url: process.env.DATABASE_URL,
  host: process.env.DB_HOST || 'localhost',
  port: parseInt(process.env.DB_PORT || '5432', 10),
  username: process.env.DB_USERNAME || 'breathe',
  password: String(process.env.DB_PASSWORD ?? 'breathe'),
  database: process.env.DB_DATABASE || 'breathe',
  ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false,
  entities: [
    User,
    Trip,
    SavedLocation,
    CoordinatePlaceLookup,
    Notification,
    UserHealthPreferences,
    UserNotificationSettings,
    MlDriftSnapshot,
    MlModelVersion,
  ],
  migrations: [__dirname + '/migrations/*.{ts,js}'],
  synchronize: false,
});
