import { Injectable, Logger } from '@nestjs/common';
import {
  S3Client,
  PutObjectCommand,
  GetObjectCommand,
  CreateBucketCommand,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';

export interface StorageUploadOptions {
  bucket: string;
  key: string;
  body: Buffer;
  contentType?: string;
  metadata?: Record<string, string>;
}

@Injectable()
export class StorageService {
  private readonly logger = new Logger(StorageService.name);
  /** S3 API as reachable from this Nest process (Docker hostname / localhost). */
  private client: S3Client | null = null;
  /**
   * Used only for `getSignedUrl`. Must match the **Host** clients use (LAN IP + port),
   * because SigV4 binds the signature to `host`. If you only rewrite localhost→LAN in
   * the URL string without re-signing, downloads return 403. When [PUBLIC_MEDIA_BASE_URL]
   * is set, it becomes this client’s endpoint; otherwise same as [client].
   */
  private presignClient: S3Client | null = null;
  private bucket: string = 'breathe';
  private publicBaseUrl?: string;

  constructor() {
    const endpoint = process.env.GARAGE_ENDPOINT || 'http://garage:3900';
    const region = process.env.GARAGE_REGION || 'eu-west-2';
    const accessKey = process.env.GARAGE_ACCESS_KEY;
    const secretKey = process.env.GARAGE_SECRET_KEY;

    if (accessKey && secretKey) {
      const credentials = { accessKeyId: accessKey, secretAccessKey: secretKey };
      const clientConfig = {
        region,
        credentials,
        forcePathStyle: true as const,
      };
      this.client = new S3Client({
        ...clientConfig,
        endpoint,
      });
      this.bucket = process.env.GARAGE_BUCKET || 'breathe';
      this.publicBaseUrl = process.env.GARAGE_PUBLIC_URL;

      const publicPresignBase = process.env.PUBLIC_MEDIA_BASE_URL?.trim().replace(/\/$/, '');
      if (publicPresignBase && publicPresignBase.length > 0) {
        this.presignClient = new S3Client({
          ...clientConfig,
          endpoint: publicPresignBase,
        });
        this.logger.log(
          `Presigned URLs use PUBLIC_MEDIA_BASE_URL (${publicPresignBase}) so mobile Host matches SigV4.`,
        );
      } else {
        this.presignClient = this.client;
      }
    } else {
      this.logger.warn(
        'Garage storage not configured (missing GARAGE_ACCESS_KEY or GARAGE_SECRET_KEY). Avatars and reports will use fallback URLs.',
      );
    }
  }

  isConfigured(): boolean {
    return this.client !== null;
  }

  async upload(options: StorageUploadOptions): Promise<string> {
    if (!this.client) {
      throw new Error('Garage storage not configured');
    }
    const { bucket, key, body, contentType, metadata } = options;
    await this.client.send(
      new PutObjectCommand({
        Bucket: bucket,
        Key: key,
        Body: body,
        ContentType: contentType ?? 'application/octet-stream',
        Metadata: metadata,
      }),
    );
    if (this.publicBaseUrl) {
      return `${this.publicBaseUrl.replace(/\/$/, '')}/${bucket}/${key}`;
    }
    return `garage:${bucket}/${key}`;
  }

  async getPresignedDownloadUrl(
    bucket: string,
    key: string,
    expiresIn = 3600,
  ): Promise<string> {
    const signer = this.presignClient ?? this.client;
    if (!signer) {
      throw new Error('Garage storage not configured');
    }
    const command = new GetObjectCommand({ Bucket: bucket, Key: key });
    return getSignedUrl(signer, command, { expiresIn });
  }

  async uploadAvatar(userId: string, buffer: Buffer, contentType: string): Promise<string> {
    const ext = contentType.split('/')[1] || 'jpg';
    const key = `avatars/${userId}.${ext}`;
    await this.upload({
      bucket: this.bucket,
      key,
      body: buffer,
      contentType,
      metadata: { userId },
    });
    return `garage:${this.bucket}/${key}`;
  }

  async getAvatarPresignedUrl(storedRef: string): Promise<string | null> {
    if (!this.client) {
      this.logger.warn(`[AvatarUrl] getAvatarPresignedUrl: storage not configured, ref="${storedRef}"`);
      return null;
    }
    const m = storedRef?.match(/^(?:garage|s3):([^/]+)\/(.+)$/);
    if (!m) {
      this.logger.warn(`[AvatarUrl] getAvatarPresignedUrl: not a garage/s3 ref: "${storedRef}"`);
      return null;
    }
    const [, bucket, key] = m;
    try {
      const signed = await this.getPresignedDownloadUrl(bucket, key, 3600);
      try {
        const u = new URL(signed);
        this.logger.log(
          `[AvatarUrl] presign GetObject bucket="${bucket}" key="${key}" expiresIn=3600s → ` +
            `host=${u.host} path=${u.pathname} queryParamCount=${u.searchParams.size}`,
        );
        this.logger.log(`[AvatarUrl] presign full URL: ${signed}`);
      } catch {
        this.logger.warn(`[AvatarUrl] presigned string is not a valid URL: ${signed.slice(0, 200)}…`);
      }
      return signed;
    } catch (e) {
      this.logger.error(`[AvatarUrl] getAvatarPresignedUrl failed bucket=${bucket} key=${key}`, e as Error);
      return null;
    }
  }

  isGarageRef(url: string): boolean {
    return typeof url === 'string' && (url.startsWith('garage:') || url.startsWith('s3://'));
  }

  /**
   * Rewrites `http://localhost:PORT/...` (or 127.0.0.1) to `PUBLIC_MEDIA_BASE_URL` + path
   * for **non-presigned** URLs only. Presigned GET URLs must not be host-swapped after
   * signing; use [getPresignedDownloadUrl] with `presignClient` (PUBLIC_MEDIA_BASE_URL)
   * so the signature already matches the LAN host.
   */
  rewritePublicUrlForClients(url: string): string {
    const base = process.env.PUBLIC_MEDIA_BASE_URL?.trim().replace(/\/$/, '');
    if (!base) return url;
    try {
      const u = new URL(url);
      if (u.hostname !== 'localhost' && u.hostname !== '127.0.0.1') return url;
      return `${base}${u.pathname}${u.search}${u.hash}`;
    } catch {
      return url;
    }
  }

  /**
   * Public URL for clients (mobile/web). Never return `garage:` / `s3:` refs — they are
   * not loadable by Image.network; return null so the UI shows a placeholder until
   * presigning works or storage is configured.
   */
  async resolveAvatarUrl(stored: string | null | undefined): Promise<string | null> {
    if (!stored) {
      this.logger.log('[AvatarUrl] resolveAvatarUrl: stored is null/empty → null');
      return null;
    }

    const trimmed = stored.trim();
    const garage = this.isGarageRef(trimmed);

    this.logger.log(
      `[AvatarUrl] resolveAvatarUrl: rawStored="${trimmed}" (${trimmed.length} chars) ` +
        `isGarageRef=${garage} internalBucket=${this.bucket} ` +
        `GARAGE_ENDPOINT=${process.env.GARAGE_ENDPOINT ?? '(unset)'} ` +
        `PUBLIC_MEDIA_BASE_URL=${process.env.PUBLIC_MEDIA_BASE_URL ?? '(unset)'}`,
    );

    let url: string | null;
    if (garage) {
      url = await this.getAvatarPresignedUrl(trimmed);
      url = url ?? null;
      if (!url) {
        this.logger.warn(`[AvatarUrl] resolveAvatarUrl: presign returned null for "${trimmed}"`);
        return null;
      }
    } else {
      url = trimmed;
      this.logger.log(
        `[AvatarUrl] resolveAvatarUrl: using stored URL as-is (not garage:): ${url.slice(0, 240)}${url.length > 240 ? '…' : ''}`,
      );
    }

    const out = this.rewritePublicUrlForClients(url);
    if (out !== url) {
      this.logger.log(`[AvatarUrl] rewritePublicUrlForClients: len ${url.length} → ${out.length}`);
    }
    this.logger.log(`[AvatarUrl] resolveAvatarUrl → client URL: ${out}`);
    return out;
  }

  async uploadCarbonReport(userId: string, buffer: Buffer): Promise<string> {
    const key = `reports/${userId}-carbon-report.pdf`;
    const url = await this.upload({
      bucket: this.bucket,
      key,
      body: buffer,
      contentType: 'application/pdf',
      metadata: { userId },
    });
    return url;
  }

  async getCarbonReportPresignedUrl(userId: string): Promise<string> {
    const key = `reports/${userId}-carbon-report.pdf`;
    return this.getPresignedDownloadUrl(this.bucket, key, 3600);
  }

  async ensureBucket(): Promise<void> {
    if (!this.client) return;
    try {
      await this.client.send(new CreateBucketCommand({ Bucket: this.bucket }));
      this.logger.log(`Created bucket: ${this.bucket}`);
    } catch (e: unknown) {
      const err = e as { name?: string };
      if (err?.name === 'BucketAlreadyExists' || err?.name === 'BucketAlreadyOwnedByYou') {
        return;
      }
      throw e;
    }
  }
}
