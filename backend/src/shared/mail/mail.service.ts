import { Injectable, Logger } from '@nestjs/common';
import * as nodemailer from 'nodemailer';
import type { Transporter } from 'nodemailer';

import {
  buildOtpEmailHtml,
  buildOtpEmailPlainText,
} from './otp-email.template';

@Injectable()
export class MailService {
  private readonly logger = new Logger(MailService.name);
  private transporter: Transporter | null = null;

  constructor() {
    const host = process.env.SMTP_HOST;
    const port = process.env.SMTP_PORT
      ? parseInt(process.env.SMTP_PORT, 10)
      : 587;
    const user = process.env.SMTP_USER;
    const pass = process.env.SMTP_PASS;
    if (host && user && pass) {
      this.transporter = nodemailer.createTransport({
        host,
        port,
        secure: process.env.SMTP_SECURE === 'true',
        auth: { user, pass },
      });
    }
  }

  configured(): boolean {
    return this.transporter !== null;
  }

  async sendOtpEmail(to: string, otp: string, purpose: 'register' | 'password_reset') {
    const subject =
      purpose === 'register'
        ? 'Verify your Breathe account'
        : 'Reset your Breathe password';
    const text = buildOtpEmailPlainText(otp, purpose);
    const html = buildOtpEmailHtml(otp, purpose);

    if (this.transporter) {
      await this.transporter.sendMail({
        from: process.env.SMTP_FROM || process.env.SMTP_USER,
        to,
        subject,
        text,
        html,
      });
      return;
    }

    if (process.env.NODE_ENV !== 'production') {
      this.logger.warn(
        `[DEV] SMTP not configured — OTP for ${to} (${purpose}): ${otp}`,
      );
      return;
    }

    throw new Error('SMTP is not configured');
  }
}
