import { Controller, Get, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../../shared/guards/jwt-auth.guard';

@Controller('content')
@UseGuards(JwtAuthGuard)
export class ContentController {
  @Get('help')
  getHelp() {
    return {
      faqUrl: 'https://breathe.app/faq',
      conciergeUrl: 'mailto:support@breathe.app',
      items: [
        {
          id: 'predictions',
          title: 'How are air quality predictions made?',
          body:
            'Breathe uses a GCN-TransGRU student model trained on 29 Indian cities. Forecasts are served via ONNX Runtime and fall back to historical averages when the ML service is unavailable.',
        },
        {
          id: 'trips',
          title: 'Planning trips & drafts',
          body:
            'Save a draft, edit destination and dates, then confirm to move it to Upcoming. Mark a trip complete to archive it with a destination AQI snapshot.',
        },
        {
          id: 'aqi',
          title: 'Understanding AQI',
          body:
            'AQI 0–50 is Good, 51–100 Moderate, 101–150 Unhealthy for sensitive groups. Use Health Preferences to tailor alerts for asthma, pollen, UV, and PM2.5.',
        },
        {
          id: 'carbon',
          title: 'Carbon preservation',
          body:
            'CO₂ avoided is estimated from your completed trips: distance × transport emission factor vs a private-car baseline. Export a PDF report from your archive.',
        },
        {
          id: 'locations',
          title: 'Saved locations',
          body:
            'Add home, work, or favourite places. Set a primary location for trip origin comparisons and faster home-screen forecasts.',
        },
        {
          id: 'privacy',
          title: 'Location & privacy',
          body:
            'Optional X-Client-Latitude/Longitude headers help personalize forecasts when GPS is enabled. You can revoke sessions anytime via Logout.',
        },
      ],
    };
  }
}
