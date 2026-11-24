import { v7 as uuidv7, validate, version } from 'uuid';
import { z } from 'zod';

/** Time-ordered UUIDs index well in MySQL and can be generated offline by the app. */
export const newId = (): string => uuidv7();

export const isUuidV7 = (value: string): boolean => validate(value) && version(value) === 7;

/** Accepts a client-generated id; validates it is a real UUIDv7. */
export const IdSchema = z.string().refine(isUuidV7, { message: 'Must be a UUIDv7' });

export const IdParams = z.object({ id: IdSchema });
