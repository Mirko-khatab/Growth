import request from 'supertest';
import { beforeEach, describe, expect, it } from 'vitest';
import { createApp } from '../src/app';
import { createEntitlementsService } from '../src/entitlements/entitlements.service';
import { createAuthService } from '../src/modules/auth/auth.service';
import { verifyAccessToken } from '../src/modules/auth/tokens';
import { fakeAuthRepo, plainHasher } from './fakes';

function setup() {
  const repo = fakeAuthRepo();
  const app = createApp({
    auth: createAuthService({ repo, hasher: plainHasher }),
    entitlements: createEntitlementsService(),
  });
  return { app, repo };
}

const newUser = { email: 'Me@Example.com', password: 'super-secret', displayName: 'Me', locale: 'ckb' };

describe('auth API', () => {
  let ctx: ReturnType<typeof setup>;
  beforeEach(() => {
    ctx = setup();
  });

  it('GET /health', async () => {
    const res = await request(ctx.app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ data: { status: 'ok' } });
  });

  it('returns a NOT_FOUND code for unknown routes', async () => {
    const res = await request(ctx.app).get('/v1/nope');
    expect(res.status).toBe(404);
    expect(res.body.error.code).toBe('NOT_FOUND');
  });

  it('registers, normalizes email and never returns the hash', async () => {
    const res = await request(ctx.app).post('/v1/auth/register').send(newUser);
    expect(res.status).toBe(201);
    expect(res.body.data.user.email).toBe('me@example.com');
    expect(res.body.data.user.locale).toBe('ckb');
    expect(res.body.data.user).not.toHaveProperty('passwordHash');
    expect(await verifyAccessToken(res.body.data.accessToken)).toBe(res.body.data.user.id);
  });

  it('rejects invalid bodies with field details', async () => {
    const res = await request(ctx.app).post('/v1/auth/register').send({ email: 'bad', password: '1' });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_FAILED');
    expect(res.body.error.details.map((d: { path: string }) => d.path)).toEqual(
      expect.arrayContaining(['email', 'password', 'displayName']),
    );
  });

  it('rejects duplicate emails', async () => {
    await request(ctx.app).post('/v1/auth/register').send(newUser);
    const res = await request(ctx.app).post('/v1/auth/register').send(newUser);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('EMAIL_TAKEN');
  });

  it('logs in and rejects wrong passwords', async () => {
    await request(ctx.app).post('/v1/auth/register').send(newUser);
    const good = await request(ctx.app).post('/v1/auth/login').send({ email: newUser.email, password: newUser.password });
    expect(good.status).toBe(200);
    const bad = await request(ctx.app).post('/v1/auth/login').send({ email: newUser.email, password: 'nope-nope' });
    expect(bad.status).toBe(401);
    expect(bad.body.error.code).toBe('INVALID_CREDENTIALS');
  });

  it('rotates refresh tokens and kills the family on reuse', async () => {
    const reg = await request(ctx.app).post('/v1/auth/register').send(newUser);
    const first = reg.body.data.refreshToken as string;

    const rotated = await request(ctx.app).post('/v1/auth/refresh').send({ refreshToken: first });
    expect(rotated.status).toBe(200);
    const second = rotated.body.data.refreshToken as string;
    expect(second).not.toBe(first);

    // replaying the old token = theft → whole family revoked
    const replay = await request(ctx.app).post('/v1/auth/refresh').send({ refreshToken: first });
    expect(replay.status).toBe(401);
    const afterTheft = await request(ctx.app).post('/v1/auth/refresh').send({ refreshToken: second });
    expect(afterTheft.status).toBe(401);
  });

  it('deletes the account only with the right password, and its sessions stop working', async () => {
    const reg = await request(ctx.app).post('/v1/auth/register').send(newUser);
    const { accessToken, refreshToken } = reg.body.data;
    const del = (password: string) =>
      request(ctx.app).post('/v1/auth/delete-account').set('authorization', `Bearer ${accessToken}`).send({ password });

    expect((await del('wrong-password')).status).toBe(401);
    expect(ctx.repo.users).toHaveLength(1);

    expect((await del(newUser.password)).status).toBe(204);
    expect(ctx.repo.users).toHaveLength(0);
    expect((await request(ctx.app).post('/v1/auth/refresh').send({ refreshToken })).status).toBe(401);
    // the email is free again
    expect((await request(ctx.app).post('/v1/auth/register').send(newUser)).status).toBe(201);
  });

  it('requires a bearer token for /v1/me', async () => {
    const res = await request(ctx.app).get('/v1/me');
    expect(res.status).toBe(401);
    expect(res.body.error.code).toBe('UNAUTHENTICATED');
  });
});
