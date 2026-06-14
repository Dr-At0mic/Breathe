import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  ManyToOne,
  JoinColumn,
  Index,
  BeforeInsert,
  BeforeUpdate,
} from 'typeorm';
import { User } from './user.entity';
import { coordKeys } from '../utils/coord-keys';

export type LocationLabel = 'home' | 'work' | 'gym' | 'family' | 'custom';
export type LocationIcon = 'home' | 'work' | 'fitness_center' | 'favorite';

@Entity('saved_locations')
@Index('IDX_saved_locations_user_coord', ['userId', 'latKey', 'lonKey'], {
  unique: true,
})
export class SavedLocation {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column('uuid')
  userId: string;

  @Column()
  title: string;

  @Column()
  address: string;

  @Column({ default: 'custom' })
  label: LocationLabel;

  @Column({ default: 'favorite' })
  icon: LocationIcon;

  @Column()
  placeId: string;

  /** Keep `real` (float4) to match existing DB — TypeORM otherwise DROP+ADDs `lat`/`lon` and loses data. */
  @Column('real')
  lat: number;

  @Column('real')
  lon: number;

  /** Rounded latitude for uniqueness + joins (see coord-keys). */
  @Column('double precision', { nullable: true })
  latKey: number | null;

  /** Rounded longitude for uniqueness + joins. */
  @Column('double precision', { nullable: true })
  lonKey: number | null;

  @Column({ default: false })
  isPrimary: boolean;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'userId' })
  user: User;

  @BeforeInsert()
  @BeforeUpdate()
  syncCoordKeys(): void {
    const k = coordKeys(this.lat, this.lon);
    this.latKey = k.latKey;
    this.lonKey = k.lonKey;
  }
}
