import { MigrationInterface, QueryRunner } from 'typeorm';

export class MlMonitoring1739480000000 implements MigrationInterface {
  name = 'MlMonitoring1739480000000';

  public async up(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "ml_drift_snapshots" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "modelVersion" character varying(64) NOT NULL,
        "capturedAt" TIMESTAMP NOT NULL DEFAULT now(),
        "overallR2" double precision,
        "pm25R2" double precision,
        "pm10R2" double precision,
        "no2R2" double precision,
        "overallMae" double precision,
        "status" character varying(32) NOT NULL DEFAULT 'ok',
        "payload" jsonb NOT NULL DEFAULT '{}',
        CONSTRAINT "PK_ml_drift_snapshots" PRIMARY KEY ("id")
      );
    `);
    await queryRunner.query(`
      CREATE INDEX IF NOT EXISTS "IDX_ml_drift_capturedAt"
      ON "ml_drift_snapshots" ("capturedAt" DESC);
    `);

    await queryRunner.query(`
      CREATE TABLE IF NOT EXISTS "ml_model_versions" (
        "id" uuid NOT NULL DEFAULT gen_random_uuid(),
        "version" character varying(64) NOT NULL,
        "artifactHash" character varying(128),
        "parityOk" boolean NOT NULL DEFAULT false,
        "status" character varying(32) NOT NULL DEFAULT 'deployed',
        "notes" text,
        "deployedAt" TIMESTAMP NOT NULL DEFAULT now(),
        CONSTRAINT "PK_ml_model_versions" PRIMARY KEY ("id"),
        CONSTRAINT "UQ_ml_model_versions_version" UNIQUE ("version")
      );
    `);
  }

  public async down(queryRunner: QueryRunner): Promise<void> {
    await queryRunner.query(`DROP TABLE IF EXISTS "ml_model_versions";`);
    await queryRunner.query(`DROP TABLE IF EXISTS "ml_drift_snapshots";`);
  }
}
