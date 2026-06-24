import { Injectable, Logger, NestMiddleware } from '@nestjs/common';
import { Request, Response, NextFunction } from 'express';

/**
 * Captures optional client geo headers on every request for analytics / tracking.
 * Mobile sends: X-Client-Latitude, X-Client-Longitude, X-Client-Location-Label,
 * X-Client-Location-Accuracy, X-Client-Location-Source (gps | network | saved | unknown).
 */
@Injectable()
export class ClientContextMiddleware implements NestMiddleware {
  private readonly logger = new Logger(ClientContextMiddleware.name);

  use(req: Request, _res: Response, next: NextFunction) {
    const latRaw = req.headers['x-client-latitude'] as string | undefined;
    const lonRaw = req.headers['x-client-longitude'] as string | undefined;
    const accRaw = req.headers['x-client-location-accuracy'] as string | undefined;
    const labelRaw = req.headers['x-client-location-label'] as string | undefined;
    const sourceRaw = req.headers['x-client-location-source'] as string | undefined;

    const lat = latRaw != null && latRaw !== '' ? Number(latRaw) : undefined;
    const lon = lonRaw != null && lonRaw !== '' ? Number(lonRaw) : undefined;
    const accuracyM =
      accRaw != null && accRaw !== '' ? Number(accRaw) : undefined;
    const label =
      labelRaw != null && labelRaw !== ''
        ? decodeURIComponent(labelRaw)
        : undefined;
    const source =
      sourceRaw != null && sourceRaw !== '' ? String(sourceRaw) : undefined;

    if (
      (Number.isFinite(lat) && Number.isFinite(lon)) ||
      (label != null && label.length > 0) ||
      (source != null && source.length > 0)
    ) {
      const ctx = {
        lat: Number.isFinite(lat) ? lat : undefined,
        lon: Number.isFinite(lon) ? lon : undefined,
        accuracyM: Number.isFinite(accuracyM) ? accuracyM : undefined,
        label,
        source,
      };
      (req as Request & { clientContext?: typeof ctx }).clientContext = ctx;
      this.logger.debug(
        `${req.method} ${req.path} clientContext=${JSON.stringify(ctx)}`,
      );
    }

    next();
  }
}
