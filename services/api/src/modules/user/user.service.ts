import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { User } from '../../shared/entities/user.entity';
import {
  UserHealthPreferences,
  UserNotificationSettings,
} from '../../shared/entities/user-preferences.entity';
import { StorageService } from '../../shared/storage/storage.service';

@Injectable()
export class UserService {
  constructor(
    @InjectRepository(User)
    private userRepo: Repository<User>,
    @InjectRepository(UserHealthPreferences)
    private healthPrefsRepo: Repository<UserHealthPreferences>,
    @InjectRepository(UserNotificationSettings)
    private notifRepo: Repository<UserNotificationSettings>,
    private storage: StorageService,
  ) {}

  async getMe(userId: string) {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    if (!user) throw new NotFoundException('User not found');
    const avatarUrl = await this.resolveAvatarUrl(user.avatarUrl);
    return {
      id: user.id,
      email: user.email,
      displayName: user.displayName,
      avatarUrl,
      badges: user.badges ?? [],
      createdAt: user.createdAt,
    };
  }

  async resolveAvatarUrl(stored: string | null | undefined): Promise<string | null> {
    return this.storage.resolveAvatarUrl(stored);
  }

  async updateMe(
    userId: string,
    dto: { displayName?: string; avatarUrl?: string },
  ) {
    const user = await this.userRepo.findOne({ where: { id: userId } });
    if (!user) throw new NotFoundException('User not found');
    if (dto.displayName != null) user.displayName = dto.displayName;
    if (dto.avatarUrl != null) user.avatarUrl = dto.avatarUrl;
    await this.userRepo.save(user);
    return this.getMe(userId);
  }

  async uploadAvatar(userId: string, file: Express.Multer.File) {
    const allowed = new Set(['image/jpeg', 'image/png', 'image/webp']);
    const mime = (file.mimetype || '').toLowerCase();
    if (!allowed.has(mime)) {
      throw new BadRequestException('Avatar must be JPEG, PNG, or WebP');
    }
    let storedRef: string;
    if (this.storage.isConfigured() && file.buffer) {
      storedRef = await this.storage.uploadAvatar(
        userId,
        file.buffer,
        file.mimetype || 'image/jpeg',
      );
    } else {
      storedRef = `https://cdn.breathe.app/avatars/${userId}.${file.originalname.split('.').pop() || 'jpg'}`;
    }
    await this.updateMe(userId, { avatarUrl: storedRef });
    const avatarUrl = await this.resolveAvatarUrl(storedRef);
    return { avatarUrl };
  }

  async getHealthPreferences(userId: string) {
    let prefs = await this.healthPrefsRepo.findOne({
      where: { userId },
    });
    if (!prefs) {
      prefs = this.healthPrefsRepo.create({ userId });
      await this.healthPrefsRepo.save(prefs);
    }
    return {
      pollen: prefs.pollen,
      asthmaFriendly: prefs.asthmaFriendly,
      uv: prefs.uv,
      pm25: prefs.pm25,
      auraInsightEnabled: prefs.auraInsightEnabled,
    };
  }

  async updateHealthPreferences(
    userId: string,
    dto: Partial<{
      pollen: boolean;
      asthmaFriendly: boolean;
      uv: boolean;
      pm25: boolean;
      auraInsightEnabled: boolean;
    }>,
  ) {
    let prefs = await this.healthPrefsRepo.findOne({
      where: { userId },
    });
    if (!prefs) {
      prefs = this.healthPrefsRepo.create({ userId });
      await this.healthPrefsRepo.save(prefs);
    }
    Object.assign(prefs, dto);
    await this.healthPrefsRepo.save(prefs);
    return this.getHealthPreferences(userId);
  }

  async getNotifications(userId: string) {
    let settings = await this.notifRepo.findOne({ where: { userId } });
    if (!settings) {
      settings = this.notifRepo.create({ userId });
      await this.notifRepo.save(settings);
    }
    return {
      enabled: settings.enabled,
      criticalAqiAlerts: settings.criticalAqiAlerts,
      pushToken: settings.pushToken ?? undefined,
    };
  }

  async updateNotifications(
    userId: string,
    dto: { enabled?: boolean },
  ) {
    let settings = await this.notifRepo.findOne({ where: { userId } });
    if (!settings) {
      settings = this.notifRepo.create({ userId });
      await this.notifRepo.save(settings);
    }
    if (dto.enabled != null) settings.enabled = dto.enabled;
    await this.notifRepo.save(settings);
    return this.getNotifications(userId);
  }

  async registerPushToken(
    userId: string,
    token: string,
    platform: 'android' | 'ios',
  ) {
    let settings = await this.notifRepo.findOne({ where: { userId } });
    if (!settings) {
      settings = this.notifRepo.create({ userId });
      await this.notifRepo.save(settings);
    }
    settings.pushToken = token;
    settings.platform = platform;
    await this.notifRepo.save(settings);
    return { message: 'Push token registered' };
  }
}
