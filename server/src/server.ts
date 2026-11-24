import { createApp } from './app';
import { env } from './config/env';
import { db } from './core/db';
import { logger } from './core/logger';

const server = createApp().listen(env.PORT, () => {
  logger.info(`Growth API listening on http://localhost:${env.PORT}`);
});

async function shutdown(signal: string) {
  logger.info(`${signal} received, shutting down`);
  server.close(async () => {
    await db.$disconnect();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref();
}

process.on('SIGINT', () => void shutdown('SIGINT'));
process.on('SIGTERM', () => void shutdown('SIGTERM'));
