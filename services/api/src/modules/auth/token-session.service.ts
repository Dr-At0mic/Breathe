import { Injectable } from '@nestjs/common';
import { RedisService } from '../../shared/redis/redis.service';

const DENY_ACCESS = (jti: string) => `breathe:deny:access:${jti}`;
const REFRESH_JTI = (userId: string) => `breathe:refresh:jti:${userId}`;

@Injectable()
export class TokenSessionService {
  constructor(private readonly redis: RedisService) {}

  private accessTtlSec(): number {
    const n = parseInt(process.env.JWT_EXPIRES_IN || '3600', 10);
    return Number.isFinite(n) && n > 0 ? n : 3600;
  }

  private refreshTtlSec(): number {
    const n = parseInt(process.env.JWT_REFRESH_EXPIRES_IN || '604800', 10);
    return Number.isFinite(n) && n > 0 ? n : 604800;
  }

  async isAccessDenied(jti: string): Promise<boolean> {
    if (!jti) return false;
    const hit = await this.redis.get(DENY_ACCESS(jti));
    return hit === '1';
  }

  async revokeAccessJti(jti: string): Promise<void> {
    if (!jti) return;
    await this.redis.setex(DENY_ACCESS(jti), this.accessTtlSec(), '1');
  }

  async setRefreshJti(userId: string, jti: string): Promise<void> {
    await this.redis.setex(REFRESH_JTI(userId), this.refreshTtlSec(), jti);
  }

  async getRefreshJti(userId: string): Promise<string | null> {
    return this.redis.get(REFRESH_JTI(userId));
  }

  async clearRefreshJti(userId: string): Promise<void> {
    await this.redis.del(REFRESH_JTI(userId));
  }
}
