import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { TripsService } from './trips.service';
import {
  CreateTripDto,
  CreateDraftTripDto,
  UpdateTripDto,
} from './dto/create-trip.dto';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { CurrentUser } from '../../shared/decorators/current-user.decorator';
import { User } from '../../shared/entities/user.entity';

@Controller('trips')
@UseGuards(JwtAuthGuard)
export class TripsController {
  constructor(private readonly tripsService: TripsService) {}

  @Get()
  async list(
    @CurrentUser() user: User,
    @Query('status') status?: 'upcoming' | 'draft',
    @Query('limit') limit?: string,
    @Query('offset') offset?: string,
  ) {
    return this.tripsService.list(
      user.id,
      status,
      limit ? parseInt(limit, 10) : 20,
      offset ? parseInt(offset, 10) : 0,
    );
  }

  @Get(':id/driving-route')
  async drivingRoute(
    @CurrentUser() user: User,
    @Param('id') id: string,
  ) {
    return this.tripsService.getDrivingRoute(user.id, id);
  }

  @Get(':id')
  async getById(
    @CurrentUser() user: User,
    @Param('id') id: string,
    @Query('compareWithPrimarySaved') compare?: string,
  ) {
    const compareWithPrimarySaved =
      compare === '1' ||
      compare === 'true' ||
      compare === 'yes';
    return this.tripsService.getById(user.id, id, { compareWithPrimarySaved });
  }

  @Post('drafts')
  async createDraft(@CurrentUser() user: User, @Body() dto: CreateDraftTripDto) {
    return this.tripsService.createDraft(user.id, dto);
  }

  @Post()
  async create(@CurrentUser() user: User, @Body() dto: CreateTripDto) {
    return this.tripsService.create(user.id, dto);
  }

  @Patch(':id')
  async update(
    @CurrentUser() user: User,
    @Param('id') id: string,
    @Body() dto: UpdateTripDto,
  ) {
    return this.tripsService.update(user.id, id, dto);
  }

  @Post(':id/confirm')
  async confirm(@CurrentUser() user: User, @Param('id') id: string) {
    return this.tripsService.confirm(user.id, id);
  }

  @Post(':id/complete')
  async completeTrip(@CurrentUser() user: User, @Param('id') id: string) {
    return this.tripsService.complete(user.id, id);
  }

  @Delete(':id')
  async delete(@CurrentUser() user: User, @Param('id') id: string) {
    return this.tripsService.delete(user.id, id);
  }
}
