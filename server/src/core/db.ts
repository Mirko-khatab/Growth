import { PrismaClient } from '@prisma/client';
import { env } from '../config/env';

// Prisma connects lazily on the first query, so importing this is cheap.
export const db = new PrismaClient({
  log: env.NODE_ENV === 'development' ? ['warn', 'error'] : ['error'],
});

export type Db = typeof db;
