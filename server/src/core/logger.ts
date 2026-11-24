import pino from 'pino';
import { env, isProd } from '../config/env';

export const logger = pino({
  level: env.NODE_ENV === 'test' ? 'silent' : env.LOG_LEVEL,
  redact: ['req.headers.authorization', '*.password', '*.refreshToken'],
  transport: isProd ? undefined : { target: 'pino-pretty', options: { colorize: true, singleLine: true } },
});
