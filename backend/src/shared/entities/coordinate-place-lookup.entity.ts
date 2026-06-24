import { Column, Entity, Index, PrimaryGeneratedColumn } from 'typeorm';

/**
 * Global reverse-geocode cache: rounded coordinates → display name.
 * Avoids repeated third-party calls when many users hit the same area.
 */
@Entity('coordinate_place_lookup')
@Index(['latKey', 'lonKey'], { unique: true })
export class CoordinatePlaceLookup {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column('double precision')
  latKey: number;

  @Column('double precision')
  lonKey: number;

  @Column({ type: 'varchar', length: 2048 })
  displayName: string;

  @Column({ type: 'varchar', length: 2048, default: '' })
  address: string;

  /** Explicit type required — `string | null` alone can reflect as Object in TypeORM + Postgres. */
  @Column({ type: 'varchar', length: 512, nullable: true })
  placeId: string | null;
}
