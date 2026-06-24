import {
  Controller,
  Get,
  Param,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ArchiveService } from './archive.service';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { CurrentUser } from '../../shared/decorators/current-user.decorator';
import { User } from '../../shared/entities/user.entity';

@Controller('archive')
@UseGuards(JwtAuthGuard)
export class ArchiveController {
  constructor(private readonly archiveService: ArchiveService) {}

  @Get('summary')
  async getSummary(@CurrentUser() user: User) {
    return this.archiveService.getSummary(user.id);
  }

  @Get('journeys')
  async listJourneys(
    @CurrentUser() user: User,
    @Query('limit') limit?: string,
    @Query('offset') offset?: string,
  ) {
    return this.archiveService.listJourneys(
      user.id,
      limit ? parseInt(limit, 10) : 20,
      offset ? parseInt(offset, 10) : 0,
    );
  }

  @Get('journeys/:id')
  async getJourneyDetail(
    @CurrentUser() user: User,
    @Param('id') id: string,
  ) {
    return this.archiveService.getJourneyDetail(user.id, id);
  }

  @Get('preservation')
  async getPreservation(@CurrentUser() user: User) {
    return this.archiveService.getPreservation(user.id);
  }

  @Post('export-carbon-report')
  async exportCarbonReport(@CurrentUser() user: User) {
    return this.archiveService.exportCarbonReport(user.id);
  }
}
