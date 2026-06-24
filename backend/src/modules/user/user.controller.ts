import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Patch,
  Post,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { UserService } from './user.service';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UpdateHealthPreferencesDto } from './dto/health-preferences.dto';
import {
  UpdateNotificationsDto,
  RegisterPushTokenDto,
} from './dto/notifications.dto';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';
import { CurrentUser } from '../../shared/decorators/current-user.decorator';
import { User } from '../../shared/entities/user.entity';

@Controller('users')
@UseGuards(JwtAuthGuard)
export class UserController {
  constructor(private readonly userService: UserService) {}

  @Get('me')
  async getMe(@CurrentUser() user: User) {
    return this.userService.getMe(user.id);
  }

  @Patch('me')
  async updateMe(
    @CurrentUser() user: User,
    @Body() dto: UpdateProfileDto,
  ) {
    return this.userService.updateMe(user.id, dto);
  }

  @Post('me/avatar')
  @UseInterceptors(FileInterceptor('file'))
  async uploadAvatar(
    @CurrentUser() user: User,
    @UploadedFile() file: Express.Multer.File,
  ) {
    if (!file) {
      throw new BadRequestException('No file uploaded');
    }
    return this.userService.uploadAvatar(user.id, file);
  }

  @Get('me/health-preferences')
  async getHealthPreferences(@CurrentUser() user: User) {
    return this.userService.getHealthPreferences(user.id);
  }

  @Patch('me/health-preferences')
  async updateHealthPreferences(
    @CurrentUser() user: User,
    @Body() dto: UpdateHealthPreferencesDto,
  ) {
    return this.userService.updateHealthPreferences(user.id, dto);
  }

  @Get('me/notifications')
  async getNotifications(@CurrentUser() user: User) {
    return this.userService.getNotifications(user.id);
  }

  @Patch('me/notifications')
  async updateNotifications(
    @CurrentUser() user: User,
    @Body() dto: UpdateNotificationsDto,
  ) {
    return this.userService.updateNotifications(user.id, dto);
  }

  @Post('me/push-token')
  async registerPushToken(
    @CurrentUser() user: User,
    @Body() dto: RegisterPushTokenDto,
  ) {
    return this.userService.registerPushToken(
      user.id,
      dto.token,
      dto.platform,
    );
  }
}
