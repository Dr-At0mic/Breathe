import { Type } from 'class-transformer';
import { IsString, IsOptional, IsBoolean, IsIn, IsNumber } from 'class-validator';

export class CreateTripDto {
  @IsOptional()
  @IsString()
  tripName?: string;

  @IsString()
  destination: string;

  @IsOptional()
  @IsString()
  placeId?: string;

  @IsString()
  startDate: string;

  @IsString()
  endDate: string;

  @IsOptional()
  @IsString()
  originLabel?: string;

  @IsOptional()
  @IsString()
  originPlaceId?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  originLat?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  originLon?: number;

  @IsOptional()
  @IsIn(['car', 'train', 'plane'])
  transportMode?: string;

  @IsOptional()
  @IsBoolean()
  aqiOptimizationEnabled?: boolean;
}

export class CreateDraftTripDto {
  @IsOptional()
  @IsString()
  tripName?: string;

  @IsString()
  destination: string;

  @IsOptional()
  @IsString()
  placeId?: string;

  @IsOptional()
  @IsString()
  originLabel?: string;

  @IsOptional()
  @IsString()
  originPlaceId?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  originLat?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  originLon?: number;

  @IsOptional()
  @IsString()
  startDate?: string;

  @IsOptional()
  @IsString()
  endDate?: string;

  @IsOptional()
  @IsIn(['car', 'train', 'plane'])
  transportMode?: string;

  @IsOptional()
  @IsBoolean()
  aqiOptimizationEnabled?: boolean;
}

export class UpdateTripDto {
  @IsOptional()
  @IsString()
  tripName?: string;

  @IsOptional()
  @IsString()
  destination?: string;

  @IsOptional()
  @IsString()
  startDate?: string;

  @IsOptional()
  @IsString()
  endDate?: string;

  @IsOptional()
  @IsIn(['car', 'train', 'plane', 'air', 'sea', 'rail'])
  transportMode?: string;
}
