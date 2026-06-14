import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Notification } from '../../shared/entities/notification.entity';
import { FirebasePushService } from '../../shared/push/firebase-push.service';

@Injectable()
export class NotificationsService {
  constructor(
    @InjectRepository(Notification)
    private notifRepo: Repository<Notification>,
    private readonly push: FirebasePushService,
  ) {}

  async list(userId: string, limit = 20, offset = 0) {
    const items = await this.notifRepo.find({
      where: { userId },
      order: { createdAt: 'DESC' },
      take: limit,
      skip: offset,
    });
    return {
      items: items.map((n) => ({
        id: n.id,
        type: n.type,
        title: n.title,
        body: n.body,
        read: n.read,
        createdAt: n.createdAt,
      })),
      unreadCount: items.filter((n) => !n.read).length,
    };
  }

  async create(
    userId: string,
    payload: { type: string; title: string; body: string },
  ) {
    const row = this.notifRepo.create({
      userId,
      type: payload.type,
      title: payload.title,
      body: payload.body,
      read: false,
    });
    await this.notifRepo.save(row);
    await this.push.sendToUser(userId, {
      title: payload.title,
      body: payload.body,
      data: { type: payload.type },
    });
    return row;
  }

  async markRead(userId: string, id: string) {
    const row = await this.notifRepo.findOne({ where: { id, userId } });
    if (!row) return { updated: false };
    row.read = true;
    await this.notifRepo.save(row);
    return { updated: true };
  }

  async markAllRead(userId: string) {
    await this.notifRepo.update({ userId, read: false }, { read: true });
    return { message: 'All notifications marked read' };
  }
}
