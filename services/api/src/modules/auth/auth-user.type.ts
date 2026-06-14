import { User } from '../../shared/entities/user.entity';

/** Authenticated request user — JWT `jti` attached by JwtStrategy for logout revocation. */
export type AuthUser = User & { tokenJti?: string };
