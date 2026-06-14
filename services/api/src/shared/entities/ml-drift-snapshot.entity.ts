import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  Index,
} from 'typeorm';

/** Persisted live 2h accuracy evaluation (Phase 3 drift monitoring). */
@Entity('ml_drift_snapshots')
export class MlDriftSnapshot {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 64 })
  modelVersion: string;

  @Index()
  @CreateDateColumn()
  capturedAt: Date;

  @Column({ type: 'float', nullable: true })
  overallR2?: number;

  @Column({ type: 'float', nullable: true })
  pm25R2?: number;

  @Column({ type: 'float', nullable: true })
  pm10R2?: number;

  @Column({ type: 'float', nullable: true })
  no2R2?: number;

  @Column({ type: 'float', nullable: true })
  overallMae?: number;

  @Column({ type: 'varchar', length: 32, default: 'ok' })
  status: string;

  @Column({ type: 'jsonb', default: '{}' })
  payload: Record<string, unknown>;
}
