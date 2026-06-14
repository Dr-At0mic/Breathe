import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  Index,
} from 'typeorm';

/** Model artifact version registry (deploy / retrain audit trail). */
@Entity('ml_model_versions')
export class MlModelVersion {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Index({ unique: true })
  @Column({ type: 'varchar', length: 64 })
  version: string;

  @Column({ type: 'varchar', length: 128, nullable: true })
  artifactHash?: string;

  @Column({ type: 'boolean', default: false })
  parityOk: boolean;

  @Column({ type: 'varchar', length: 32, default: 'deployed' })
  status: string;

  @Column({ type: 'text', nullable: true })
  notes?: string;

  @CreateDateColumn()
  deployedAt: Date;
}
