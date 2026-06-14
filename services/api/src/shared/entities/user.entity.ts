import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  OneToMany,
} from 'typeorm';
import { Exclude } from 'class-transformer';
import { SavedLocation } from './saved-location.entity';
import { Trip } from './trip.entity';
import type { UserRole } from '../constants/user-role';

@Entity('users')
export class User {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ unique: true })
  email: string;

  @Column({ nullable: true })
  @Exclude()
  passwordHash?: string;

  @Column()
  displayName: string;

  @Column({ nullable: true })
  avatarUrl?: string;

  @Column('simple-json', { default: '[]' })
  badges: string[];

  @Column({ type: 'varchar', length: 16, default: 'user' })
  role: UserRole;

  @Column({ default: true })
  emailVerified: boolean;

  @Column({ nullable: true })
  refreshTokenHash?: string;

  @CreateDateColumn()
  createdAt: Date;

  @OneToMany(() => SavedLocation, (loc) => loc.user)
  savedLocations: SavedLocation[];

  @OneToMany(() => Trip, (t) => t.user)
  trips: Trip[];
}
