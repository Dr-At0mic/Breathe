import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { User } from '../../shared/entities/user.entity';

/** Promotes ADMIN_EMAIL to admin role on startup (dev / first deploy). */
@Injectable()
export class AdminBootstrapService implements OnModuleInit {
  private readonly logger = new Logger(AdminBootstrapService.name);

  constructor(
    @InjectRepository(User)
    private readonly userRepo: Repository<User>,
  ) {}

  async onModuleInit() {
    const email = process.env.ADMIN_EMAIL?.trim().toLowerCase();
    if (!email) return;

    const user = await this.userRepo.findOne({ where: { email } });
    if (!user) {
      this.logger.warn(
        `ADMIN_EMAIL=${email} — no user found; register first, then restart API`,
      );
      return;
    }
    if (user.role === 'admin') return;

    await this.userRepo.update(user.id, { role: 'admin' });
    this.logger.log(`Promoted ${email} to admin`);
  }
}
