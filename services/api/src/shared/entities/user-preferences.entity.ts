import { Entity, PrimaryColumn, Column } from 'typeorm';

@Entity('user_health_preferences')
export class UserHealthPreferences {
  @PrimaryColumn('uuid')
  userId: string;

  @Column({ default: true })
  pollen: boolean;

  @Column({ default: true })
  asthmaFriendly: boolean;

  @Column({ default: false })
  uv: boolean;

  @Column({ default: true })
  pm25: boolean;

  @Column({ default: true })
  auraInsightEnabled: boolean;
}

@Entity('user_notification_settings')
export class UserNotificationSettings {
  @PrimaryColumn('uuid')
  userId: string;

  @Column({ default: true })
  enabled: boolean;

  @Column({ default: true })
  criticalAqiAlerts: boolean;

  @Column({ nullable: true })
  pushToken?: string;

  @Column({ nullable: true })
  platform?: string;
}
