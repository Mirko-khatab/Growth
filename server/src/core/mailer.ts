import { env, isProd } from '../config/env';
import type { Locale } from './locale';
import { logger } from './logger';

export interface Mail {
  to: string;
  subject: string;
  text: string;
  html: string;
}

export interface Mailer {
  send(mail: Mail): Promise<void>;
}

/**
 * Resend (https://resend.com) over its HTTP API — no SDK needed.
 * Without RESEND_API_KEY, mail is only logged, so development works offline.
 */
export function createMailer(): Mailer {
  const apiKey = env.RESEND_API_KEY;
  if (!apiKey) {
    if (isProd) logger.warn('RESEND_API_KEY is not set — verification emails are NOT being sent');
    return {
      async send(mail) {
        logger.info({ to: mail.to, subject: mail.subject, text: mail.text }, 'mail (not sent: no RESEND_API_KEY)');
      },
    };
  }

  return {
    async send(mail) {
      const res = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ from: env.MAIL_FROM, to: [mail.to], subject: mail.subject, text: mail.text, html: mail.html }),
        signal: AbortSignal.timeout(10_000),
      });
      if (!res.ok) {
        const body = await res.text().catch(() => '');
        throw new Error(`Resend responded ${res.status}: ${body.slice(0, 300)}`);
      }
    },
  };
}

export type CodePurpose = 'verify' | 'reset';

const COPY: Record<Locale, Record<CodePurpose, { subject: string; intro: string }> & { expires: string; ignore: string }> = {
  en: {
    verify: { subject: 'Your Growth verification code', intro: 'Use this code to confirm your email address:' },
    reset: { subject: 'Reset your Growth password', intro: 'Use this code to reset your password:' },
    expires: 'The code expires in 15 minutes.',
    ignore: "If you didn't request this, you can ignore this email.",
  },
  ar: {
    verify: { subject: 'رمز التحقق الخاص بك في Growth', intro: 'استخدم هذا الرمز لتأكيد بريدك الإلكتروني:' },
    reset: { subject: 'إعادة تعيين كلمة مرور Growth', intro: 'استخدم هذا الرمز لإعادة تعيين كلمة المرور:' },
    expires: 'تنتهي صلاحية الرمز خلال 15 دقيقة.',
    ignore: 'إذا لم تطلب ذلك، يمكنك تجاهل هذه الرسالة.',
  },
  ckb: {
    verify: { subject: 'کۆدی پشتڕاستکردنەوەی Growth', intro: 'ئەم کۆدە بەکاربهێنە بۆ پشتڕاستکردنەوەی ئیمەیڵەکەت:' },
    reset: { subject: 'گۆڕینی وشەی نهێنی Growth', intro: 'ئەم کۆدە بەکاربهێنە بۆ گۆڕینی وشەی نهێنی:' },
    expires: 'کۆدەکە دوای 15 خولەک بەسەردەچێت.',
    ignore: 'ئەگەر تۆ داوات نەکردووە، دەتوانیت ئەم ئیمەیڵە پشتگوێ بخەیت.',
  },
};

/** A short, localized email carrying a one-time code. */
export function codeMail(to: string, code: string, purpose: CodePurpose, locale: string): Mail {
  const c = COPY[(locale in COPY ? locale : 'en') as Locale];
  const dir = locale === 'en' ? 'ltr' : 'rtl';
  return {
    to,
    subject: c[purpose].subject,
    text: `${c[purpose].intro}\n\n${code}\n\n${c.expires}\n${c.ignore}`,
    html: `<div dir="${dir}" style="font-family:system-ui,sans-serif;max-width:480px;margin:auto;padding:24px;color:#172530">
<p style="font-size:16px">${c[purpose].intro}</p>
<p style="font-size:34px;font-weight:700;letter-spacing:8px;margin:24px 0;direction:ltr;text-align:center">${code}</p>
<p style="font-size:14px;color:#5b6b75">${c.expires}<br>${c.ignore}</p>
</div>`,
  };
}
