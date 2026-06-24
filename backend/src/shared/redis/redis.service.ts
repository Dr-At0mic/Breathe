import {
  Injectable,
  Logger,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import Redis from 'ioredis';

@Injectable()
export class RedisService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(RedisService.name);
  private client: Redis | null = null;

  onModuleInit() {
    const url = process.env.REDIS_URL;
    if (url) {
      this.client = new Redis(url, { maxRetriesPerRequest: 3, lazyConnect: true });
    } else {
      const host = process.env.REDIS_HOST || 'localhost';
      const port = parseInt(process.env.REDIS_PORT || '6379', 10);
      this.client = new Redis({ host, port, maxRetriesPerRequest: 3, lazyConnect: true });
    }
    this.client.on('error', (e) =>
      this.logger.warn(`Redis: ${e.message}`),
    );
  }

  async onModuleDestroy() {
    await this.client?.quit().catch(() => undefined);
  }

  enabled(): boolean {
    return this.client !== null;
  }

  private ensure(): Redis {
    if (!this.client) {
      throw new Error('Redis client not initialized');
    }
    return this.client;
  }

  async get(key: string): Promise<string | null> {
    try {
      return await this.ensure().get(key);
    } catch {
      return null;
    }
  }

  async setex(key: string, ttlSec: number, value: string): Promise<void> {
    await this.ensure().setex(key, ttlSec, value);
  }

  async del(key: string): Promise<void> {
    await this.ensure().del(key);
  }
}
