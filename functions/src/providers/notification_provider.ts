export interface SmsMessage {
  to: string;
  message: string;
}

export interface EmailMessage {
  to: string;
  subject: string;
  text: string;
}

export interface SendResult {
  success: boolean;
  provider: string;
  error?: string;
}

/**
 * Provider boundary for SMS delivery.
 * Start in simulated mode (no paid API required) and swap in Semaphore
 * or Twilio via environment variables later without touching triggers.
 */
export interface SmsProvider {
  readonly name: string;
  sendSms(msg: SmsMessage): Promise<SendResult>;
}

/** Provider boundary for receipt emails. */
export interface EmailProvider {
  readonly name: string;
  sendEmail(msg: EmailMessage): Promise<SendResult>;
}

export class SimulatedSmsProvider implements SmsProvider {
  readonly name = 'simulated';

  async sendSms(msg: SmsMessage): Promise<SendResult> {
    const clean = msg.to.replace(/\s+/g, '');
    if (!/^\d{11}$/.test(clean)) {
      return {
        success: false,
        provider: this.name,
        error: 'Invalid 11-digit mobile number.',
      };
    }
    return { success: true, provider: this.name };
  }
}

export class SemaphoreSmsProvider implements SmsProvider {
  readonly name = 'semaphore';

  constructor(private readonly apiKey: string, private readonly senderName?: string) {}

  async sendSms(msg: SmsMessage): Promise<SendResult> {
    if (!this.apiKey) {
      return { success: false, provider: this.name, error: 'Missing SEMAPHORE_API_KEY.' };
    }
    try {
      const body = new URLSearchParams({
        apikey: this.apiKey,
        number: msg.to,
        message: msg.message,
        ...(this.senderName ? { sendername: this.senderName } : {}),
      });
      const res = await fetch('https://api.semaphore.co/api/v4/messages', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: body.toString(),
      });
      if (!res.ok) {
        return { success: false, provider: this.name, error: `HTTP ${res.status}` };
      }
      return { success: true, provider: this.name };
    } catch (err) {
      return { success: false, provider: this.name, error: String(err) };
    }
  }
}

export class TwilioSmsProvider implements SmsProvider {
  readonly name = 'twilio';

  constructor(
    private readonly accountSid: string,
    private readonly authToken: string,
    private readonly fromNumber: string,
  ) {}

  async sendSms(msg: SmsMessage): Promise<SendResult> {
    if (!this.accountSid || !this.authToken || !this.fromNumber) {
      return { success: false, provider: this.name, error: 'Missing Twilio credentials.' };
    }
    try {
      const auth = Buffer.from(`${this.accountSid}:${this.authToken}`).toString('base64');
      const body = new URLSearchParams({
        To: msg.to,
        From: this.fromNumber,
        Body: msg.message,
      });
      const res = await fetch(
        `https://api.twilio.com/2010-04-01/Accounts/${this.accountSid}/Messages.json`,
        {
          method: 'POST',
          headers: {
            Authorization: `Basic ${auth}`,
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: body.toString(),
        },
      );
      if (!res.ok) {
        return { success: false, provider: this.name, error: `HTTP ${res.status}` };
      }
      return { success: true, provider: this.name };
    } catch (err) {
      return { success: false, provider: this.name, error: String(err) };
    }
  }
}

export class SimulatedEmailProvider implements EmailProvider {
  readonly name = 'simulated';

  async sendEmail(msg: EmailMessage): Promise<SendResult> {
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(msg.to.trim())) {
      return {
        success: false,
        provider: this.name,
        error: 'Invalid email address.',
      };
    }
    return { success: true, provider: this.name };
  }
}

export function createSmsProvider(): SmsProvider {
  const mode = (process.env.SMS_PROVIDER ?? 'simulated').toLowerCase();
  if (mode === 'semaphore') {
    return new SemaphoreSmsProvider(
      process.env.SEMAPHORE_API_KEY ?? '',
      process.env.SEMAPHORE_SENDER_NAME,
    );
  }
  if (mode === 'twilio') {
    return new TwilioSmsProvider(
      process.env.TWILIO_ACCOUNT_SID ?? '',
      process.env.TWILIO_AUTH_TOKEN ?? '',
      process.env.TWILIO_FROM_NUMBER ?? '',
    );
  }
  return new SimulatedSmsProvider();
}

export function createEmailProvider(): EmailProvider {
  return new SimulatedEmailProvider();
}
