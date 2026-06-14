import { Body, Controller, Get, Post, Query, Req, Res, UseGuards, BadRequestException } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { Request, Response } from 'express';
import { AuthService } from './auth.service';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';
import { RegisterVerifyDto } from './dto/register-verify.dto';
import { RefreshTokenDto } from './dto/refresh-token.dto';
import { PasswordResetRequestDto, PasswordResetVerifyDto } from './dto/password-reset-request.dto';
import {
  clearAuthCookies,
  readRefreshToken,
  setAuthCookies,
  stripTokensForCookieClient,
  wantsCookieAuth,
} from './auth-cookies';
import { Public } from '../../shared/decorators/public.decorator';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { CurrentUser } from '../../shared/decorators/current-user.decorator';
import type { AuthUser } from './auth-user.type';

@Controller('auth')
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Public()
  @Throttle({ auth: { limit: 10, ttl: 60_000 } })
  @Post('login')
  async login(
    @Body() dto: LoginDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const result = await this.authService.login(dto);
    if (wantsCookieAuth(req)) {
      setAuthCookies(res, result.accessToken, result.refreshToken, result.expiresIn);
    }
    return stripTokensForCookieClient(result, req);
  }

  @Public()
  @Throttle({ auth: { limit: 5, ttl: 60_000 } })
  @Post('register/request-otp')
  async registerRequestOtp(@Body() dto: RegisterDto) {
    return this.authService.registerRequestOtp(dto);
  }

  @Public()
  @Throttle({ auth: { limit: 10, ttl: 60_000 } })
  @Post('register/verify')
  async registerVerify(
    @Body() dto: RegisterVerifyDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const result = await this.authService.registerVerify(dto);
    if (wantsCookieAuth(req)) {
      setAuthCookies(res, result.accessToken, result.refreshToken, result.expiresIn);
    }
    return stripTokensForCookieClient(result, req);
  }

  @Public()
  @Throttle({ auth: { limit: 15, ttl: 60_000 } })
  @Post('refresh')
  async refresh(
    @Body() dto: RefreshTokenDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const token = readRefreshToken(req, dto.refreshToken);
    if (!token) {
      throw new BadRequestException('Refresh token required');
    }
    const result = await this.authService.refresh(token);
    if (wantsCookieAuth(req)) {
      setAuthCookies(res, result.accessToken, result.refreshToken, result.expiresIn);
    }
    return stripTokensForCookieClient(result, req);
  }

  @Public()
  @Throttle({ auth: { limit: 5, ttl: 60_000 } })
  @Post('password-reset/request-otp')
  async passwordResetRequest(@Body() dto: PasswordResetRequestDto) {
    return this.authService.passwordResetRequestOtp(dto);
  }

  @Public()
  @Throttle({ auth: { limit: 10, ttl: 60_000 } })
  @Post('password-reset/verify')
  async passwordResetVerify(@Body() dto: PasswordResetVerifyDto) {
    return this.authService.passwordResetVerify(dto);
  }

  @UseGuards(JwtAuthGuard)
  @Post('logout')
  async logout(
    @CurrentUser() user: AuthUser,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ) {
    const result = await this.authService.logout(user);
    if (wantsCookieAuth(req)) {
      clearAuthCookies(res);
    }
    return result;
  }
}
