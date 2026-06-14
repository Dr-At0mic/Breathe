import { MigrationInterface, QueryRunner } from 'typeorm';

/**
 * Initial production schema — mirrors TypeORM entities (June 2026).
 * Safe on empty DB; uses IF NOT EXISTS for idempotent dev reruns.
 */
export class InitialSchema1739470000000 implements MigrationInterface {
  name = 'InitialSchema1739470000000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "users" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "email" character varying NOT NULL,
        "passwordHash" character varying,
        "displayName" character varying NOT NULL,
        "avatarUrl" character varying,
        "badges" text NOT NULL DEFAULT '[]',
        "role" character varying(16) NOT NULL DEFAULT 'user',
        "emailVerified" boolean NOT NULL DEFAULT true,
        "refreshTokenHash" character varying,
        "createdAt" TIMESTAMP NOT NULL DEFAULT now(),
        CONSTRAINT "PK_users" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_users_email" UNIQUE ("email")
      );
    `);

    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "trips" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "userId" uuid NOT NULL,
        "tripName" character varying NOT NULL,
        "destination" character varying NOT NULL,
        "placeId" character varying,
        "originLabel" character varying,
        "originPlaceId" character varying,
        "originLat" double precision,
        "originLon" double precision,
        "startDate" character varying,
        "endDate" character varying,
        "status" character varying NOT NULL DEFAULT 'upcoming',
        "transportMode" character varying NOT NULL DEFAULT 'plane',
        "aqiOptimizationEnabled" boolean NOT NULL DEFAULT true,
        "imageUrl" character varying,
        "savedAt" TIMESTAMP,
        "completedAt" TIMESTAMP,
        "completedSnapshotAqi" integer,
        "completedSnapshotAqiLevel" character varying(64),
        "completedSnapshotOriginAqi" integer,
        "completedSnapshotOriginTitle" character varying(512),
        CONSTRAINT "PK_trips" PRIMARY KEY ("id"),
        CONSTRAINT "FK_trips_user" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE
      );
    `);

    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "saved_locations" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "userId" uuid NOT NULL,
        "title" character varying NOT NULL,
        "address" character varying NOT NULL,
        "label" character varying NOT NULL DEFAULT 'custom',
        "icon" character varying NOT NULL DEFAULT 'favorite',
        "placeId" character varying NOT NULL,
        "lat" real NOT NULL,
        "lon" real NOT NULL,
        "latKey" double precision,
        "lonKey" double precision,
        "isPrimary" boolean NOT NULL DEFAULT false,
        CONSTRAINT "PK_saved_locations" PRIMARY KEY ("id"),
        CONSTRAINT "FK_saved_locations_user" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE
      );
    `);
    await queryRunner.query(`
      CREATE UNIQUE INDEX IF NOT EXISTS "IDX_saved_locations_user_coord"
      ON "saved_locations" ("userId", "latKey", "lonKey");
    `);

    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "coordinate_place_lookup" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "latKey" double precision NOT NULL,
        "lonKey" double precision NOT NULL,
        "displayName" character varying(2048) NOT NULL,
        "address" character varying(2048) NOT NULL DEFAULT '',
        "placeId" character varying(512),
        CONSTRAINT "PK_coordinate_place_lookup" PRIMARY KEY ("id")
      );
    `);
    await queryRunner.query(`
      CREATE UNIQUE INDEX IF NOT EXISTS "IDX_coordinate_place_lookup_lat_lon"
      ON "coordinate_place_lookup" ("latKey", "lonKey");
    `);

    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "notifications" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "userId" uuid NOT NULL,
        "type" character varying NOT NULL,
        "title" character varying NOT NULL,
        "body" text NOT NULL,
        "read" boolean NOT NULL DEFAULT false,
        "createdAt" TIMESTAMP NOT NULL DEFAULT now(),
        CONSTRAINT "PK_notifications" PRIMARY KEY ("id"),
        CONSTRAINT "FK_notifications_user" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE
      );
    `);

    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "user_health_preferences" (
        "userId" uuid NOT NULL,
        "pollen" boolean NOT NULL DEFAULT true,
        "asthmaFriendly" boolean NOT NULL DEFAULT true,
        "uv" boolean NOT NULL DEFAULT false,
        "pm25" boolean NOT NULL DEFAULT true,
        "auraInsightEnabled" boolean NOT NULL DEFAULT true,
        CONSTRAINT "PK_user_health_preferences" PRIMARY KEY ("userId"),
        CONSTRAINT "FK_user_health_prefs_user" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE
      );
    `);

    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "user_notification_settings" (
        "userId" uuid NOT NULL,
        "enabled" boolean NOT NULL DEFAULT true,
        "criticalAqiAlerts" boolean NOT NULL DEFAULT true,
        "pushToken" character varying,
        "platform" character varying,
        CONSTRAINT "PK_user_notification_settings" PRIMARY KEY ("userId"),
        CONSTRAINT "FK_user_notif_settings_user" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE
      );
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE IF EXISTS "user_notification_settings"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "user_health_preferences"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "notifications"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "coordinate_place_lookup"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "saved_locations"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "trips"`);
    await queryRunner.query(`DROP TABLE IF EXISTS "users"`);
  }
}
