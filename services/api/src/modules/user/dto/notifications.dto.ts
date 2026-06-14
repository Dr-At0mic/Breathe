import { IsOptional, IsBoolean, IsString, IsIn } from 'class-validator';

export class UpdateNotificationsDto {
  @IsOptional()
  @IsBoolean()
  enabled?: boolean;
}

export class RegisterPushTokenDto {
  @IsString()
  token: string;

  @IsIn(['android', 'ios'])
  platform: 'android' | 'ios';
}
