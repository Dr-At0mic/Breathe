import { IsEmail, IsString, Matches } from 'class-validator';

export class RegisterVerifyDto {
  @IsEmail()
  email: string;

  @IsString()
  @Matches(/^\d{6}$/, { message: 'otp must be 6 digits' })
  otp: string;
}
