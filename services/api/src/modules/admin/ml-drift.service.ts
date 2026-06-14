import { Injectable, Logger } from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { MlDriftSnapshot } from '../../shared/entities/ml-drift-snapshot.entity';
import { MlModelVersion } from '../../shared/entities/ml-model-version.entity';
import { MlForecastClient } from '../air-quality/prediction/ml-forecast.client';
import { RedisService } from '../../shared/redis/redis.service';

const DRIFT_LATEST_KEY = 'breathe:ml:drift:latest';
const DRIFT_LATEST_TTL = 86_400;

type LiveAccuracyPayload = {
  model_version?: string;
  vs_current?: Record<string, { r2?: number; mae?: number; rmse?: number }>;
  window_end?: string;
  note?: string;
};

@Injectable()
export class MlDriftService {
  private readonly logger = new Logger(MlDriftService.name);

  constructor(
    private readonly ml: MlForecastClient,
    private readonly redis: RedisService,
    @InjectRepository(MlDriftSnapshot)
    private readonly driftRepo: Repository<MlDriftSnapshot>,
    @InjectRepository(MlModelVersion)
    private readonly versionRepo: Repository<MlModelVersion>,
  ) {}

  /** Capture live 2h eval from ml-serving and persist to Postgres + Redis. */
  async captureAndPersist(): Promise<MlDriftSnapshot> {
    if (!this.ml.enabled()) {
      throw new Error('ML service not configured');
    }

    let raw: LiveAccuracyPayload = {};
    let modelVersion = 'unknown';
    let status = 'ok';

    try {
      raw = (await this.ml.getLiveAccuracy()) as LiveAccuracyPayload;
      const health = (await this.ml.getHealth()) as { model_version?: string };
      modelVersion = raw.model_version || health.model_version || 'unknown';
    } catch (e) {
      status = 'error';
      raw = { note: (e as Error).message };
      try {
        const health = (await this.ml.getHealth()) as { model_version?: string };
        modelVersion = health.model_version || 'unknown';
      } catch { /* ignore */ }
    }

    const vs = raw.vs_current || {};
    const pm25 = vs['PM2.5'] || vs.pm25;
    const pm10 = vs['PM10'] || vs.pm10;
    const no2 = vs['NO2'] || vs.no2;

    const r2vals = [pm25?.r2, pm10?.r2, no2?.r2].filter(
      (v): v is number => typeof v === 'number' && Number.isFinite(v),
    );
    const overallR2 =
      r2vals.length > 0
        ? r2vals.reduce((a, b) => a + b, 0) / r2vals.length
        : undefined;

    const maes = [pm25?.mae, pm10?.mae, no2?.mae].filter(
      (v): v is number => typeof v === 'number' && Number.isFinite(v),
    );
    const overallMae =
      maes.length > 0 ? maes.reduce((a, b) => a + b, 0) / maes.length : undefined;

    const row = this.driftRepo.create({
      modelVersion,
      overallR2,
      pm25R2: pm25?.r2,
      pm10R2: pm10?.r2,
      no2R2: no2?.r2,
      overallMae,
      status,
      payload: raw as Record<string, unknown>,
    });
    const saved = await this.driftRepo.save(row);

    await this.redis.setex(
      DRIFT_LATEST_KEY,
      DRIFT_LATEST_TTL,
      JSON.stringify(saved),
    );

    await this.ensureModelVersion(modelVersion);

    this.logger.log(
      `Drift snapshot saved model=${modelVersion} overallR2=${overallR2?.toFixed(3) ?? 'n/a'}`,
    );
    return saved;
  }

  async getLatest(): Promise<MlDriftSnapshot | null> {
    const cached = await this.redis.get(DRIFT_LATEST_KEY);
    if (cached) {
      try {
        return JSON.parse(cached) as MlDriftSnapshot;
      } catch {
        /* fall through */
      }
    }
    return this.driftRepo.findOne({
      order: { capturedAt: 'DESC' },
    });
  }

  async getHistory(limit = 50): Promise<MlDriftSnapshot[]> {
    const cap = Math.min(Math.max(limit, 1), 200);
    return this.driftRepo.find({
      order: { capturedAt: 'DESC' },
      take: cap,
    });
  }

  async listModelVersions(): Promise<MlModelVersion[]> {
    return this.versionRepo.find({ order: { deployedAt: 'DESC' }, take: 50 });
  }

  async registerModelVersion(
    version: string,
    opts: { artifactHash?: string; parityOk?: boolean; notes?: string } = {},
  ): Promise<MlModelVersion> {
    let row = await this.versionRepo.findOne({ where: { version } });
    if (row) {
      Object.assign(row, opts);
      return this.versionRepo.save(row);
    }
    row = this.versionRepo.create({
      version,
      artifactHash: opts.artifactHash,
      parityOk: opts.parityOk ?? false,
      notes: opts.notes,
      status: 'deployed',
    });
    return this.versionRepo.save(row);
  }

  private async ensureModelVersion(version: string) {
    const exists = await this.versionRepo.findOne({ where: { version } });
    if (!exists) {
      await this.versionRepo.save(
        this.versionRepo.create({ version, parityOk: true, status: 'active' }),
      );
    }
  }
}

@Injectable()
export class MlDriftScheduler {
  private readonly logger = new Logger(MlDriftScheduler.name);

  constructor(private readonly drift: MlDriftService) {}

  /** Every 6 hours — persist live accuracy for drift tracking. */
  @Cron(CronExpression.EVERY_6_HOURS)
  async scheduledCapture() {
    if (process.env.ML_DRIFT_SCHEDULER_ENABLED === 'false') return;
    if (!process.env.ML_SERVICE_URL) return;
    try {
      await this.drift.captureAndPersist();
    } catch (e) {
      this.logger.warn(`Scheduled drift capture failed: ${(e as Error).message}`);
    }
  }
}
