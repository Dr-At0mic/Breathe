import { IsOptional, IsBoolean } from 'class-validator';

export class UpdateHealthPreferencesDto {
  @IsOptional()
  @IsBoolean()
  pollen?: boolean;

  @IsOptional()
  @IsBoolean()
  asthmaFriendly?: boolean;

  @IsOptional()
  @IsBoolean()
  uv?: boolean;

  @IsOptional()
  @IsBoolean()
  pm25?: boolean;

  @IsOptional()
  @IsBoolean()
  auraInsightEnabled?: boolean;
}
