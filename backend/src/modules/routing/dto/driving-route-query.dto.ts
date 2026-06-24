import { Type } from 'class-transformer';
import { IsIn, IsNumber, IsOptional } from 'class-validator';

export class DrivingRouteQueryDto {
  @Type(() => Number)
  @IsNumber()
  fromLon!: number;

  @Type(() => Number)
  @IsNumber()
  fromLat!: number;

  @Type(() => Number)
  @IsNumber()
  toLon!: number;

  @Type(() => Number)
  @IsNumber()
  toLat!: number;

  /** Request alternative driving geometries (useful when scoring AQI across variants). */
  @IsOptional()
  @IsIn(['true', 'false', '1', '0', 'yes', 'no'])
  alternatives?: string;
}
