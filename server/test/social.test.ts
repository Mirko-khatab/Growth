import request from 'supertest';
import { describe, expect, it } from 'vitest';
import { createApp } from '../src/app';
import { createEntitlementsService } from '../src/entitlements/entitlements.service';
import { createAuthService } from '../src/modules/auth/auth.service';
import type { SocialIdentity, SocialVerifier } from '../src/modules/auth/social';
import { fakeAuthRepo, plainHasher } from './fakes';

/** Tokens are "provider:subject:email" so tests can describe who signs in. */
const fakeVerifier: SocialVerifier = {
  async verify(provider, idToken): Promise<SocialIdentity> {
    const [, subject, email] = idToken.trim().split(':');
    return { provider, subject: subject!, email: email || null, name: 'Social Name' };
  },
};

function setup() {
  const repo = fakeAuthRepo();
  const app = createApp({
    auth: createAuthService({ repo, hasher: plainHasher, social: fakeVerifier }),
    entitlements: createEntitlementsService(),
  });
  const social = (idToken: string, extra: object = {}) =>
    request(app).post('/v1/auth/social').send({ provider: 'google', idToken: idToken.padEnd(24, ' '), ...extra });
  return { app, repo, social };
}

describe('Google / Apple sign-in', () => {
  it('creates an account on first sign-in and finds it again by the provider id', async () => {
    const { repo, social } = setup();
    const first = await social('google:sub-1:new@gmail.com', { locale: 'ckb' });
    expect(first.status).toBe(201);
    expect(first.body.data.user).toMatchObject({ email: 'new@gmail.com', displayName: 'Social Name', locale: 'ckb', hasPassword: false });

    const again = await social('google:sub-1:new@gmail.com');
    expect(again.status).toBe(200);
    expect(again.body.data.user.id).toBe(first.body.data.user.id);
    expect(repo.users).toHaveLength(1);
  });

  it('links to an existing verified email/password account when the provider verified the same email', async () => {
    const { app, repo, social } = setup();
    const reg = await request(app)
      .post('/v1/auth/register')
      .send({ email: 'me@gmail.com', password: 'super-secret', displayName: 'Me' });
    repo.users[0]!.emailVerifiedAt = new Date();
    const res = await social('google:sub-2:me@gmail.com');
    expect(res.status).toBe(200);
    expect(res.body.data.user).toMatchObject({ id: reg.body.data.user.id, displayName: 'Me', hasPassword: true });
    expect(repo.identities).toHaveLength(1);
  });

  it('drops the password of an unverified account it links to (someone else may have registered that email)', async () => {
    const { app, repo, social } = setup();
    const reg = await request(app)
      .post('/v1/auth/register')
      .send({ email: 'victim@gmail.com', password: 'attacker-pw', displayName: 'X' });
    const res = await social('google:sub-5:victim@gmail.com');
    expect(res.status).toBe(200);
    expect(res.body.data.user).toMatchObject({ id: reg.body.data.user.id, hasPassword: false, emailVerified: true });
    // the squatter's session is gone and their password no longer works
    expect(repo.tokens.filter((t) => t.userId === reg.body.data.user.id && !t.revokedAt)).toHaveLength(1);
    const login = await request(app).post('/v1/auth/login').send({ email: 'victim@gmail.com', password: 'attacker-pw' });
    expect(login.status).toBe(401);
  });

  it('refuses a first sign-in without a verified email', async () => {
    const { social } = setup();
    expect((await social('google:sub-3:')).status).toBe(400);
  });

  it('a password-less account can be deleted from its signed-in session', async () => {
    const { app, repo, social } = setup();
    const { accessToken } = (await social('google:sub-4:x@gmail.com')).body.data;
    const del = await request(app).post('/v1/auth/delete-account').set('authorization', `Bearer ${accessToken}`).send({});
    expect(del.status).toBe(204);
    expect(repo.users).toHaveLength(0);
  });

  it('password login is refused for Google / Apple-only accounts', async () => {
    const { app, social } = setup();
    await social('google:sub-5:only@gmail.com');
    const res = await request(app).post('/v1/auth/login').send({ email: 'only@gmail.com', password: 'anything' });
    expect(res.status).toBe(401);
  });

  it('lists no providers until client ids are configured', async () => {
    const { app } = setup();
    const res = await request(app).get('/v1/auth/providers');
    expect(res.body.data).toEqual([]);
  });
});
