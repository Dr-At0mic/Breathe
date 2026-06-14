import { Controller, Get } from '@nestjs/common';
import { Public } from '../../shared/decorators/public.decorator';

@Controller('config')
export class ConfigController {
  @Get()
  @Public()
  getConfig() {
    return {
      minAppVersion: '1.0.0',
      features: {
        tripPlanning: true,
        carbonExport: true,
        mlPredictions: true,
        pushNotifications: !!process.env.FIREBASE_SERVICE_ACCOUNT_PATH?.trim(),
      },
    };
  }

  @Get('health')
  @Public()
  health() {
    return { status: 'ok', service: 'breathe-api', ts: new Date().toISOString() };
  }
}
