import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { readFileSync, existsSync } from 'fs';
import { resolve } from 'path';
import { Repository } from 'typeorm';
import { cert, getApps, initializeApp, type ServiceAccount } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { UserNotificationSettings } from '../entities/user-preferences.entity';

@Injectable()
export class FirebasePushService implements OnModuleInit {
  private readonly logger = new Logger(FirebasePushService.name);
  private ready = false;

  constructor(
    @InjectRepository(UserNotificationSettings)
    private readonly settingsRepo: Repository<UserNotificationSettings>,
  ) {}

  onModuleInit() {
    this.init();
  }

  enabled(): boolean {
    return this.ready;
  }

  private init() {
    const path = process.env.FIREBASE_SERVICE_ACCOUNT_PATH?.trim();
    if (!path) {
      this.logger.log('FIREBASE_SERVICE_ACCOUNT_PATH unset — push delivery disabled');
      return;
    }
    const abs = resolve(path);
    if (!existsSync(abs)) {
      this.logger.warn(`Firebase service account not found: ${abs}`);
      return;
    }
    try {
      const json = JSON.parse(readFileSync(abs, 'utf8')) as ServiceAccount;
      if (!getApps().length) {
        initializeApp({ credential: cert(json) });
      }
      this.ready = true;
      this.logger.log('Firebase push ready');
    } catch (e) {
      this.logger.warn(`Firebase init failed: ${(e as Error).message}`);
    }
  }

  /** Send FCM notification if user has push enabled + token registered. */
  async sendToUser(
    userId: string,
    payload: { title: string; body: string; data?: Record<string, string> },
  ): Promise<boolean> {
    if (!this.ready) return false;

    const settings = await this.settingsRepo.findOne({ where: { userId } });
    if (!settings?.enabled || !settings.pushToken) return false;

    try {
      await getMessaging().send({
        token: settings.pushToken,
        notification: { title: payload.title, body: payload.body },
        data: payload.data,
        android: { priority: 'high' },
      });
      return true;
    } catch (e) {
      this.logger.warn(`FCM send failed for ${userId}: ${(e as Error).message}`);
      return false;
    }
  }
}
