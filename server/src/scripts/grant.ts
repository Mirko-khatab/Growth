/**
 * Owner tool: give an account admin rights and/or lifetime Pro.
 *
 *   npm run user:grant -- --email you@example.com --admin --lifetime
 *   npm run user:grant -- --email someone@example.com --revoke-admin
 */
import { PrismaClient } from '@prisma/client';

const args = process.argv.slice(2);
const flag = (name: string) => args.includes(`--${name}`);
const email = args[args.indexOf('--email') + 1]?.toLowerCase();

async function main() {
  if (!email || !args.includes('--email')) {
    console.error('Usage: npm run user:grant -- --email <email> [--admin] [--lifetime] [--revoke-admin] [--revoke-lifetime]');
    process.exit(1);
  }
  const prisma = new PrismaClient();
  try {
    const user = await prisma.user.findUnique({ where: { email } });
    if (!user) throw new Error(`No account with email ${email}`);
    const updated = await prisma.user.update({
      where: { id: user.id },
      data: {
        ...(flag('admin') && { role: 'admin' }),
        ...(flag('revoke-admin') && { role: 'user' }),
        ...(flag('lifetime') && { isLifetime: true }),
        ...(flag('revoke-lifetime') && { isLifetime: false }),
      },
    });
    console.log(`${updated.email}: role=${updated.role}, lifetime Pro=${updated.isLifetime}`);
  } finally {
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : err);
  process.exit(1);
});
