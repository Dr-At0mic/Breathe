import { Injectable, UnauthorizedException } from '@nestjs/common';
import { PassportStrategy } from '@nestjs/passport';
import { ExtractJwt, Strategy } from 'passport-jwt';
import { ConfigService } from '@nestjs/config';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Request } from 'express';
import { User } from '../../../shared/entities/user.entity';
import { TokenSessionService } from '../token-session.service';
import { ACCESS_COOKIE } from '../auth-cookies';
import type { AuthUser } from '../auth-user.type';

export interface JwtPayload {
  sub: string;
  email: string;
  jti?: string;
}

@Injectable()
export class JwtStrategy extends PassportStrategy(Strategy, 'jwt') {
  constructor(
    private config: ConfigService,
    @InjectRepository(User)
    private userRepo: Repository<User>,
    private tokenSession: TokenSessionService,
  ) {
    super({
      jwtFromRequest: ExtractJwt.fromExtractors([
        (req: Request) => {
          const fromCookie = req?.cookies?.[ACCESS_COOKIE] as string | undefined;
          if (fromCookie) return fromCookie;
          const auth = req?.headers?.authorization;
          if (auth?.startsWith('Bearer ')) return auth.slice(7);
          return null;
        },
      ]),
      ignoreExpiration: false,
      secretOrKey: config.get<string>('JWT_SECRET', 'default-secret-change-me'),
    });
  }

  async validate(payload: JwtPayload): Promise<AuthUser> {
    if (payload.jti && (await this.tokenSession.isAccessDenied(payload.jti))) {
      throw new UnauthorizedException('Token revoked');
    }
    const user = await this.userRepo.findOne({ where: { id: payload.sub } });
    if (!user) {
      throw new UnauthorizedException('User not found');
    }
    return Object.assign(user, { tokenJti: payload.jti });
  }
}
