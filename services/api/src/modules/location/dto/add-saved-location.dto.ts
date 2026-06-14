import { IsNumber, IsString, IsIn, IsOptional, ValidateIf } from 'class-validator';
import { Type } from 'class-transformer';

export class AddSavedLocationDto {
  @IsString()
  address: string;

  @IsString()
  displayName: string;

  @IsIn(['home', 'work', 'gym', 'family', 'custom'])
  label: string;

  @IsString()
  placeId: string;

  @IsNumber()
  lat: number;

  @IsNumber()
  lon: number;
}

export class UpdateSavedLocationDto {
  @IsOptional()
  @IsString()
  displayName?: string;

  @IsOptional()
  @IsString()
  icon?: string;

  @IsOptional()
  @IsString()
  label?: string;

  @IsOptional()
  @ValidateIf((_, v) => v != null)
  @Type(() => Number)
  @IsNumber()
  lat?: number;

  @IsOptional()
  @ValidateIf((_, v) => v != null)
  @Type(() => Number)
  @IsNumber()
  lon?: number;

  @IsOptional()
  @IsString()
  address?: string;

  @IsOptional()
  @IsString()
  placeId?: string;
}
