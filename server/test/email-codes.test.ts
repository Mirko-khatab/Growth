import request from 'supertest';
import { beforeEach, describe, expect, it } from 'vitest';
import { createApp } from '../src/app';
import { createEntitlementsService } from '../src/entitlements/entitlements.service';
import { AppError, ErrorCode } from '../src/core/errors';
import type { Mail, Mailer } from '../src/core/mailer';
import {
  createAuthService,
  EMAIL_CODE_COOLDOWN_MS,
  EMAIL_CODE_MAX_ATTEMPTS,
  EMAIL_CODE_TTL_MS,
} from '../src/modules/auth/auth.service';
import { fakeAuthRepo, plainHasher } from './fakes';

let clock = new Date('2026-12-01T10:00:00Z');
const advance = (ms: number) => (clock = new Date(clock.getTime() + ms));

function setup() {
  const repo = fakeAuthRepo({ now: () => clock });
  const sent: Mail[] = [];
  const mailer: Mailer = { send: async (m) => void sent.push(m) };
  let n = 0;
  const auth = createAuthService({
    repo,
    mailer,
    hasher: plainHasher,
    now: () => clock,
    generateCode: () => String(100000 + ++n),
  });
  const lastCode = () => sent.at(-1)!.text.match(/\d{6}/)![0];
  const register = () =>
    auth.register({ email: 'a@example.com', password: 'password1', displayName: 'A', locale: 'en', timezone: 'UTC' }, null);
  return { auth, repo, sent, lastCode, register };
}

async function expectInvalid(p: Promise<unknown>) {
  const err = await p.then(
    () => null,
    (e: unknown) => e,
  );
  expect(err).toBeInstanceOf(AppError);
  expect((err as AppError).code).toBe(ErrorCode.INVALID_CODE);
}

beforeEach(() => {
  clock = new Date('2026-12-01T10:00:00Z');
});

describe('email verification', () => {
  it('sends a code on register and verifies with it', async () => {
    const { auth, sent, lastCode, register } = setup();
    const { user } = await register();
    expect(user.emailVerifiedAt).toBeNull();
    expect(sent).toHaveLength(1);
    expect(sent[0]!.to).toBe('a@example.com');

    const verified = await auth.verifyEmail(user.id, lastCode());
    expect(verified.emailVerifiedAt).not.toBeNull();
  });

  it('locks the code after too many wrong guesses', async () => {
    const { auth, lastCode, register } = setup();
    const { user } = await register();
    const good = lastCode();
    for (let i = 0; i < EMAIL_CODE_MAX_ATTEMPTS; i++) await expectInvalid(auth.verifyEmail(user.id, '000000'));
    await expectInvalid(auth.verifyEmail(user.id, good));
  });

  it('enforces the resend cooldown, replaces old codes and expires them', async () => {
    const { auth, sent, lastCode, register } = setup();
    const { user } = await register();
    const first = lastCode();

    expect(await auth.sendVerification(user.id)).toEqual({ sent: false });
    advance(EMAIL_CODE_COOLDOWN_MS);
    expect(await auth.sendVerification(user.id)).toEqual({ sent: true });
    expect(sent).toHaveLength(2);
    await expectInvalid(auth.verifyEmail(user.id, first));

    advance(EMAIL_CODE_TTL_MS);
    await expectInvalid(auth.verifyEmail(user.id, lastCode()));
  });

  it('registration still succeeds when the mail service is down', async () => {
    const repo = fakeAuthRepo();
    const auth = createAuthService({
      repo,
      hasher: plainHasher,
      mailer: { send: async () => Promise.reject(new Error('down')) },
    });
    const { user } = await auth.register(
      { email: 'b@example.com', password: 'password1', displayName: 'B', locale: 'ar', timezone: 'UTC' },
      null,
    );
    expect(user.email).toBe('b@example.com');
  });
});

describe('password reset', () => {
  it('is silent for unknown emails', async () => {
    const { auth, sent } = setup();
    await auth.requestPasswordReset('nobody@example.com');
    expect(sent).toHaveLength(0);
  });

  it('sets the password, signs out other sessions and verifies the email', async () => {
    const { auth, repo, lastCode, register } = setup();
    const { user } = await register();
    await auth.requestPasswordReset('a@example.com');

    const res = await auth.resetPassword({ email: 'a@example.com', code: lastCode(), password: 'newpass12' }, null);
    expect(res.tokens.accessToken).toBeTruthy();
    expect(res.user.emailVerifiedAt).not.toBeNull();
    expect(repo.users[0]!.passwordHash).toBe('plain:newpass12');
    expect(repo.tokens.filter((t) => t.userId === user.id && !t.revokedAt)).toHaveLength(1);
    await auth.login({ email: 'a@example.com', password: 'newpass12' }, null);
  });

  it('does not accept a verification code as a reset code', async () => {
    const { auth, lastCode, register } = setup();
    await register();
    await expectInvalid(auth.resetPassword({ email: 'a@example.com', code: lastCode(), password: 'newpass12' }, null));
  });
});

describe('HTTP', () => {
  it('register → verify over the API; user carries emailVerified', async () => {
    const { auth, lastCode } = setup();
    const app = createApp({ auth, entitlements: createEntitlementsService() });
    const reg = await request(app)
      .post('/v1/auth/register')
      .send({ email: 'c@example.com', password: 'password1', displayName: 'C' });
    expect(reg.status).toBe(201);
    expect(reg.body.data.user.emailVerified).toBe(false);
    const bearer = `Bearer ${reg.body.data.accessToken}`;

    const bad = await request(app).post('/v1/auth/verify-email').set('authorization', bearer).send({ code: '12' });
    expect(bad.status).toBe(400);

    const good = await request(app).post('/v1/auth/verify-email').set('authorization', bearer).send({ code: lastCode() });
    expect(good.status).toBe(200);
    expect(good.body.data.user.emailVerified).toBe(true);

    const forgot = await request(app).post('/v1/auth/password/forgot').send({ email: 'unknown@example.com' });
    expect(forgot.status).toBe(204);
  });
});
