import { NestFactory } from '@nestjs/core';
import { ValidationPipe } from '@nestjs/common';
import helmet from 'helmet';
import * as cookieParser from 'cookie-parser';
import { AppModule } from './app.module';
import { validateEnvironment } from './shared/config/validate-env';

async function bootstrap() {
  validateEnvironment();

  const app = await NestFactory.create(AppModule);
  const prefix = process.env.API_PREFIX || 'v1';

  app.use(cookieParser());
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.setGlobalPrefix(prefix);
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
      transformOptions: { enableImplicitConversion: true },
    }),
  );

  const isProd = process.env.NODE_ENV === 'production';
  const corsOrigins = (process.env.CORS_ORIGINS || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);

  if (isProd && corsOrigins.length === 0) {
    throw new Error('CORS_ORIGINS is required in production');
  }

  app.enableCors({
    origin: corsOrigins.length > 0 ? corsOrigins : true,
    credentials: true,
    exposedHeaders: ['X-Request-Id'],
  });

  const port = process.env.PORT || 3000;
  await app.listen(port);

  console.log(`Breathe API running at http://localhost:${port}/${prefix}`);
}
bootstrap();
