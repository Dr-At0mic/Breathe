import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Trip, TripStatus } from '../../shared/entities/trip.entity';
import { User } from '../../shared/entities/user.entity';

@Injectable()
export class AdminOpsService {
  constructor(
    @InjectRepository(User)
    private readonly userRepo: Repository<User>,
    @InjectRepository(Trip)
    private readonly tripRepo: Repository<Trip>,
  ) {}

  async listUsers(limit = 50, offset = 0) {
    const take = Math.min(Math.max(limit, 1), 200);
    const skip = Math.max(offset, 0);
    const [items, total] = await this.userRepo.findAndCount({
      select: ['id', 'email', 'displayName', 'role', 'emailVerified', 'createdAt'],
      order: { createdAt: 'DESC' },
      take,
      skip,
    });
    return { items, total, limit: take, offset: skip };
  }

  async listTrips(limit = 50, offset = 0, status?: TripStatus) {
    const take = Math.min(Math.max(limit, 1), 200);
    const skip = Math.max(offset, 0);
    const where = status ? { status } : {};
    const [rows, total] = await this.tripRepo.findAndCount({
      where,
      relations: ['user'],
      order: { savedAt: 'DESC', id: 'DESC' },
      take,
      skip,
    });
    const items = rows.map((t) => ({
      id: t.id,
      tripName: t.tripName,
      destination: t.destination,
      status: t.status,
      transportMode: t.transportMode,
      startDate: t.startDate,
      endDate: t.endDate,
      savedAt: t.savedAt,
      completedAt: t.completedAt,
      userId: t.userId,
      userEmail: t.user?.email,
      userDisplayName: t.user?.displayName,
    }));
    return { items, total, limit: take, offset: skip };
  }
}
