import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  ManyToOne,
  JoinColumn,
} from 'typeorm';
import { User } from './user.entity';

export type TripStatus = 'upcoming' | 'draft' | 'completed';
export type TransportMode = 'car' | 'train' | 'plane' | 'air' | 'sea' | 'rail';

@Entity('trips')
export class Trip {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column('uuid')
  userId: string;

  @Column()
  tripName: string;

  @Column()
  destination: string;

  @Column({ nullable: true })
  placeId?: string;

  /** User-selected starting point label (search or map). */
  @Column({ nullable: true })
  originLabel?: string;

  @Column({ nullable: true })
  originPlaceId?: string;

  @Column({ type: 'double precision', nullable: true })
  originLat?: number;

  @Column({ type: 'double precision', nullable: true })
  originLon?: number;

  @Column({ nullable: true })
  startDate?: string;

  @Column({ nullable: true })
  endDate?: string;

  @Column({ default: 'upcoming' })
  status: TripStatus;

  @Column({ default: 'plane' })
  transportMode: TransportMode;

  @Column({ default: true })
  aqiOptimizationEnabled: boolean;

  @Column({ nullable: true })
  imageUrl?: string;

  @Column({ type: 'timestamp', nullable: true })
  savedAt?: Date;

  /** When the user marked the trip completed (journey archive). */
  @Column({ type: 'timestamp', nullable: true })
  completedAt?: Date;

  /** Destination AQI snapshot at completion (Open-Meteo at trip coordinates). */
  @Column({ type: 'int', nullable: true })
  completedSnapshotAqi?: number;

  /** Explicit varchar: `string | null` unions are reflected as Object and break Postgres. */
  @Column({ type: 'varchar', length: 64, nullable: true })
  completedSnapshotAqiLevel?: string;

  /** Primary saved location AQI at completion, if available. */
  @Column({ type: 'int', nullable: true })
  completedSnapshotOriginAqi?: number;

  @Column({ type: 'varchar', length: 512, nullable: true })
  completedSnapshotOriginTitle?: string;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'userId' })
  user: User;
}
