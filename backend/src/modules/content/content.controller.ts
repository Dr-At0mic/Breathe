import { Controller, Get, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';

@Controller('content')
@UseGuards(JwtAuthGuard)
export class ContentController {
  @Get('help')
  getHelp() {
    return {
      faqUrl: 'https://breathe.app/faq',
      conciergeUrl: 'https://breathe.app/support',
      items: [],
    };
  }
}
