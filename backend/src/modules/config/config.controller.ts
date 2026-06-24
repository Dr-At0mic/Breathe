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
      },
    };
  }
}
