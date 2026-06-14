import {
  Injectable,
  UnauthorizedException,
  ConflictException,
  BadRequestException,
  HttpException,
  HttpStatus,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import * as bcrypt from 'bcrypt';
import { randomInt } from 'crypto';
import { v4 as uuid } from 'uuid';

import { User } from '../../shared/entities/user.entity';
import { StorageService } from '../../shared/storage/storage.service';
import { RedisService } from '../../shared/redis/redis.service';
import { MailService } from '../../shared/mail/mail.service';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';
import { RegisterVerifyDto } from './dto/register-verify.dto';
import { PasswordResetRequestDto, PasswordResetVerifyDto } from './dto/password-reset-request.dto';
import { TokenSessionService } from './token-session.service';
import type { AuthUser } from './auth-user.type';

const REG_KEY = (email: string) =>
  `breathe:register:${email.trim().toLowerCase()}`;
const PW_RESET_KEY = (email: string) =>
  `breathe:pwreset:${email.trim().toLowerCase()}`;
const REG_TTL_SEC = 600;
const PW_RESET_TTL_SEC = 600;

type PendingRegistration = {
  otpHash: string;
  passwordHash: string;
  displayName: string;
};

@Injectable()
export class AuthService {
  constructor(
    @InjectRepository(User)
    private userRepo: Repository<User>,
    private jwt: JwtService,
    private storage: StorageService,
    private redis: RedisService,
    private mail: MailService,
    private tokenSession: TokenSessionService,
  ) {}

  async login(dto: LoginDto) {
    const email = dto.email.trim().toLowerCase();
    const user = await this.userRepo.findOne({ where: { email } });
    if (!user?.passwordHash) {
      throw new UnauthorizedException('Invalid email or password');
    }
    if (user.emailVerified === false) {
      throw new UnauthorizedException('Email not verified');
    }
    const ok = await bcrypt.compare(dto.password, user.passwordHash);
    if (!ok) {
      throw new UnauthorizedException('Invalid email or password');
    }
    return this.tokensWithUser(user);
  }

  /** Step 1: send OTP to email; user completes with registerVerify */
  async registerRequestOtp(dto: RegisterDto) {
    const email = dto.email.trim().toLowerCase();
    const existing = await this.userRepo.findOne({ where: { email } });
    if (existing) {
      throw new ConflictException('Email already registered');
    }
    const otp = String(randomInt(100000, 1000000));
    const otpHash = await bcrypt.hash(otp, 8);
    const passwordHash = await bcrypt.hash(dto.password, 10);
    const pending: PendingRegistration = {
      otpHash,
      passwordHash,
      displayName: dto.displayName.trim(),
    };
    await this.redis.setex(REG_KEY(email), REG_TTL_SEC, JSON.stringify(pending));
    await this.mail.sendOtpEmail(email, otp, 'register');
    return {
      message: 'Verification code sent to your email.',
      expiresInSeconds: REG_TTL_SEC,
    };
  }

  /** Step 2: verify OTP and create account */
  async registerVerify(dto: RegisterVerifyDto) {
    const email = dto.email.trim().toLowerCase();
    const raw = await this.redis.get(REG_KEY(email));
    if (!raw) {
      throw new BadRequestException('Invalid or expired verification code');
    }
    let pending: PendingRegistration;
    try {
      pending = JSON.parse(raw) as PendingRegistration;
    } catch {
      throw new BadRequestException('Invalid or expired verification code');
    }
    const otpOk = await bcrypt.compare(dto.otp, pending.otpHash);
    if (!otpOk) {
      throw new BadRequestException('Invalid verification code');
    }
    const existing = await this.userRepo.findOne({ where: { email } });
    if (existing) {
      await this.redis.del(REG_KEY(email));
      throw new ConflictException('Email already registered');
    }
    const user = this.userRepo.create({
      email,
      passwordHash: pending.passwordHash,
      displayName: pending.displayName,
      badges: [],
      role: 'user',
      emailVerified: true,
    });
    await this.userRepo.save(user);
    await this.redis.del(REG_KEY(email));
    return this.tokensWithUser(user);
  }

  async refresh(refreshToken: string) {
    const secret = process.env.JWT_SECRET || 'default-secret';
    const refreshSecret = process.env.JWT_REFRESH_SECRET || secret;
    let payload: { sub: string; jti?: string };
    try {
      payload = await this.jwt.verifyAsync<{ sub: string; jti?: string }>(refreshToken, {
        secret: refreshSecret,
      });
    } catch {
      throw new HttpException(
        {
          message: 'Refresh token expired or invalid',
          error: 'REFRESH_EXPIRED',
        },
        HttpStatus.UNAUTHORIZED,
      );
    }
    const user = await this.userRepo.findOne({ where: { id: payload.sub } });
    if (!user) {
      throw new HttpException(
        {
          message: 'Invalid refresh token',
          error: 'REFRESH_EXPIRED',
        },
        HttpStatus.UNAUTHORIZED,
      );
    }
    if (!user.refreshTokenHash) {
      throw new HttpException(
        {
          message: 'Session revoked — sign in again',
          error: 'REFRESH_EXPIRED',
        },
        HttpStatus.UNAUTHORIZED,
      );
    }

    const currentJti = await this.tokenSession.getRefreshJti(user.id);
    if (!payload.jti || !currentJti || payload.jti !== currentJti) {
      await this.revokeAllSessions(user.id);
      throw new HttpException(
        {
          message: 'Refresh token reuse detected — sign in again',
          error: 'REFRESH_REUSE',
        },
        HttpStatus.UNAUTHORIZED,
      );
    }

    const tokenValid = await bcrypt.compare(
      refreshToken,
      user.refreshTokenHash,
    );
    if (!tokenValid) {
      await this.revokeAllSessions(user.id);
      throw new HttpException(
        {
          message: 'Invalid refresh token',
          error: 'REFRESH_EXPIRED',
        },
        HttpStatus.UNAUTHORIZED,
      );
    }
    return this.tokensWithUser(user);
  }

  async logout(user: AuthUser) {
    if (user.tokenJti) {
      await this.tokenSession.revokeAccessJti(user.tokenJti);
    }
    await this.revokeAllSessions(user.id);
    return { message: 'Logged out successfully' };
  }

  private async revokeAllSessions(userId: string) {
    await this.tokenSession.clearRefreshJti(userId);
    await this.userRepo
      .createQueryBuilder()
      .update(User)
      .set({ refreshTokenHash: () => 'NULL' })
      .where('id = :id', { id: userId })
      .execute();
  }

  /** Step 1: send OTP for password reset. */
  async passwordResetRequestOtp(dto: PasswordResetRequestDto) {
    const email = dto.email.trim().toLowerCase();
    const user = await this.userRepo.findOne({ where: { email } });
    if (!user?.passwordHash) {
      return {
        message: 'If that email is registered, a reset code was sent.',
        expiresInSeconds: PW_RESET_TTL_SEC,
      };
    }
    const otp = String(randomInt(100000, 1000000));
    const otpHash = await bcrypt.hash(otp, 8);
    await this.redis.setex(
      PW_RESET_KEY(email),
      PW_RESET_TTL_SEC,
      JSON.stringify({ otpHash, userId: user.id }),
    );
    await this.mail.sendOtpEmail(email, otp, 'password_reset');
    return {
      message: 'If that email is registered, a reset code was sent.',
      expiresInSeconds: PW_RESET_TTL_SEC,
    };
  }

  /** Step 2: verify OTP and set new password. */
  async passwordResetVerify(dto: PasswordResetVerifyDto) {
    const email = dto.email.trim().toLowerCase();
    const raw = await this.redis.get(PW_RESET_KEY(email));
    if (!raw) {
      throw new BadRequestException('Invalid or expired reset code');
    }
    let pending: { otpHash: string; userId: string };
    try {
      pending = JSON.parse(raw) as { otpHash: string; userId: string };
    } catch {
      throw new BadRequestException('Invalid or expired reset code');
    }
    const otpOk = await bcrypt.compare(dto.otp, pending.otpHash);
    if (!otpOk) {
      throw new BadRequestException('Invalid reset code');
    }
    const passwordHash = await bcrypt.hash(dto.newPassword, 10);
    await this.userRepo.update(pending.userId, { passwordHash });
    await this.userRepo
      .createQueryBuilder()
      .update(User)
      .set({ refreshTokenHash: () => 'NULL' })
      .where('id = :id', { id: pending.userId })
      .execute();
    await this.tokenSession.clearRefreshJti(pending.userId);
    await this.redis.del(PW_RESET_KEY(email));
    return { message: 'Password updated. Please sign in.' };
  }

  private async tokensWithUser(user: User) {
    const payload = { sub: user.id, email: user.email };
    const secret = process.env.JWT_SECRET || 'default-secret';
    const expiresIn = process.env.JWT_EXPIRES_IN || '3600';
    const refreshSecret = process.env.JWT_REFRESH_SECRET || secret;
    /** Default 604800s = 7 days. Set JWT_REFRESH_EXPIRES_IN in .env (seconds). */
    const refreshExpires = process.env.JWT_REFRESH_EXPIRES_IN || '604800';

    const accessJti = uuid();
    const refreshJti = uuid();

    const accessToken = this.jwt.sign(
      { ...payload, jti: accessJti },
      { secret, expiresIn: `${expiresIn}s` },
    );
    const refreshToken = this.jwt.sign(
      { ...payload, jti: refreshJti },
      { secret: refreshSecret, expiresIn: `${refreshExpires}s` },
    );
    const refreshTokenHash = await bcrypt.hash(refreshToken, 10);
    await this.userRepo.update(user.id, { refreshTokenHash });
    await this.tokenSession.setRefreshJti(user.id, refreshJti);

    const avatarUrl = await this.storage.resolveAvatarUrl(user.avatarUrl);

    return {
      accessToken,
      refreshToken,
      expiresIn: parseInt(expiresIn, 10),
      user: {
        id: user.id,
        email: user.email,
        displayName: user.displayName,
        avatarUrl,
        badges: user.badges ?? [],
        role: user.role ?? 'user',
      },
    };
  }
}
