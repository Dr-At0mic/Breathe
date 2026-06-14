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
import { LocationService } from './location.service';
import { AddSavedLocationDto, UpdateSavedLocationDto } from './dto/add-saved-location.dto';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { CurrentUser } from '../../shared/decorators/current-user.decorator';
import { User } from '../../shared/entities/user.entity';

@Controller('locations')
@UseGuards(JwtAuthGuard)
export class LocationController {
  constructor(private readonly locationService: LocationService) {}

  @Get('current')
  async getCurrent(
    @CurrentUser() user: User,
    @Query('lat') lat?: string,
    @Query('lon') lon?: string,
    @Query('useDeviceLocation') useDeviceLocation?: string,
  ) {
    const latNum = lat ? parseFloat(lat) : undefined;
    const lonNum = lon ? parseFloat(lon) : undefined;
    return this.locationService.getCurrent(
      user.id,
      latNum,
      lonNum,
      useDeviceLocation === 'true',
    );
  }

  @Get('search')
  async search(
    @Query('q') q: string,
    @Query('limit') limit?: string,
    @Query('types') types?: string,
  ) {
    return this.locationService.search(
      q || '',
      limit ? parseInt(limit, 10) : 10,
      types,
    );
  }

  @Get('places/:placeId')
  async getPlaceDetails(@Param('placeId') placeId: string) {
    return this.locationService.getPlaceDetails(placeId);
  }

  @Get('saved')
  async listSaved(
    @CurrentUser() user: User,
    @Query('search') search?: string,
    @Query('label') label?: string,
  ) {
    return this.locationService.listSaved(user.id, search, label);
  }

  @Post('saved')
  async addSaved(
    @CurrentUser() user: User,
    @Body() dto: AddSavedLocationDto,
  ) {
    return this.locationService.addSaved(user.id, dto);
  }

  @Get('saved/:id')
  async getSavedDetail(
    @CurrentUser() user: User,
    @Param('id') id: string,
  ) {
    return this.locationService.getSavedDetail(user.id, id);
  }

  @Patch('saved/:id')
  async updateSaved(
    @CurrentUser() user: User,
    @Param('id') id: string,
    @Body() dto: UpdateSavedLocationDto,
  ) {
    return this.locationService.updateSaved(user.id, id, dto);
  }

  @Delete('saved/:id')
  async deleteSaved(
    @CurrentUser() user: User,
    @Param('id') id: string,
  ) {
    return this.locationService.deleteSaved(user.id, id);
  }

  @Post('saved/:id/set-primary')
  async setPrimary(
    @CurrentUser() user: User,
    @Param('id') id: string,
  ) {
    return this.locationService.setPrimary(user.id, id);
  }
}
